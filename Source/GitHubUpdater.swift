import Foundation
import Security

enum UpdateCredential {
    private static let service = "local.silverford.jarvis.github-updates"
    private static let account = "kb509281-creator/JARVIS_MAC"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func save(_ token: String) throws {
        guard token.hasPrefix("github_pat_"), token.utf8.count < 256,
              token.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                                       (97...122).contains($0) || $0 == 95 }) else {
            throw ReleaseError.invalid("Нужен fine-grained GitHub token с правами чтения Contents.")
        }
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        let result = SecItemAdd(q as CFDictionary, nil)
        let status = result == errSecDuplicateItem
          ? SecItemUpdate(query as CFDictionary, [kSecValueData as String: Data(token.utf8)] as CFDictionary)
          : result
        guard status == errSecSuccess else {
            throw ReleaseError.invalid("Не удалось сохранить токен в Связке ключей.")
        }
    }
    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ReleaseError.invalid("Не удалось удалить токен из Связки ключей.")
        }
    }
}

// GitHub responds with a temporary HTTPS signed CDN URL for private assets.
// The initial request is always built from the fixed repository path and numeric ID.
final class GitHubRedirect: NSObject, URLSessionTaskDelegate {
    private let allowAssets: Bool
    init(allowAssets: Bool) { self.allowAssets = allowAssets }
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard allowAssets, let url = request.url, url.scheme == "https",
              url.user == nil, url.password == nil, url.port == nil,
              let host = url.host?.lowercased(),
              ["release-assets.githubusercontent.com", "objects.githubusercontent.com",
               "github-releases.githubusercontent.com"].contains(host) else {
            completionHandler(nil); return
        }
        // Build new request from scratch rather than trusting copied headers.
        var sanitized = URLRequest(url: url)
        sanitized.httpMethod = "GET"
        sanitized.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        completionHandler(sanitized)
    }
}

struct GitHubAsset: Decodable {
    let id: Int
    let name: String
    let size: Int
}
struct GitHubRelease: Decodable {
    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let assets: [GitHubAsset]
    func asset(_ name: String, cap: Int) throws -> GitHubAsset {
        let match = assets.filter { $0.name == name }
        guard match.count == 1, let a = match.first, a.id > 0, a.size > 0, a.size <= cap else {
            throw ReleaseError.invalid("В релизе отсутствует корректный файл " + name)
        }
        return a
    }
}

struct GitHubUpdater {
    private let base = "https://api.github.com/repos/kb509281-creator/JARVIS_MAC/releases"
    let token: String
    func latest() async throws -> GitHubRelease? {
        let data = try await request(path: "/latest", cap: 1_000_000, allowAssets: false,
                                     missingIsNormal: true)
        guard let data else { return nil }
        let r = try JSONDecoder().decode(GitHubRelease.self, from: data)
        guard !r.draft, !r.prerelease else { return nil }
        return r
    }
    func download(_ asset: GitHubAsset, cap: Int) async throws -> Data {
        guard asset.id > 0, asset.size > 0, asset.size <= cap,
              let bytes = try await request(path: "/assets/\(asset.id)", cap: cap,
                                            allowAssets: true, missingIsNormal: false),
              bytes.count == asset.size else {
            throw ReleaseError.invalid("Некорректный размер загруженного файла.")
        }
        return bytes
    }
    private func request(path: String, cap: Int, allowAssets: Bool,
                         missingIsNormal: Bool) async throws -> Data? {
        guard let url = URL(string: base + path), url.host == "api.github.com" else {
            throw ReleaseError.invalid("Недопустимый адрес обновления.")
        }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        let session = URLSession(configuration: config, delegate: GitHubRedirect(allowAssets: allowAssets),
                                 delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue(allowAssets ? "application/octet-stream" : "application/vnd.github+json",
                         forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("Jarvis-Mac-Updater", forHTTPHeaderField: "User-Agent")
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch { throw ReleaseError.invalid("Не удалось связаться с GitHub.") }
        guard let http = response as? HTTPURLResponse else {
            throw ReleaseError.invalid("Ответ GitHub не распознан.")
        }
        // GitHub returns 404 both for an empty repo and for missing permissions.
        if missingIsNormal && http.statusCode == 404 {
            throw ReleaseError.invalid("Релиз не найден или у токена нет доступа к JARVIS_MAC.")
        }
        guard http.statusCode == 200,
              http.expectedContentLength < 0 || http.expectedContentLength <= Int64(cap) else {
            throw ReleaseError.invalid("GitHub вернул ошибку HTTP \(http.statusCode) или слишком большой файл.")
        }
        var result = Data()
        do {
            for try await byte in bytes {
                guard result.count < cap else { throw ReleaseError.invalid("Превышен допустимый размер файла.") }
                result.append(byte)
            }
        } catch let error as ReleaseError { throw error }
        catch { throw ReleaseError.invalid("Загрузка прервана.") }
        return result
    }
}
