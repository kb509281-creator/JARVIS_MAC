import Foundation
import CryptoKit

enum ReleaseError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case let .invalid(message) = self { return message }; return nil }
}

struct ReleaseVersion: Comparable {
    let parts: [Int]
    init(_ value: String) throws {
        let chunks = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(chunks.count), chunks.allSatisfy({
            !$0.isEmpty && $0.count <= 6 && $0.utf8.allSatisfy { (48...57).contains($0) } &&
            ($0.count == 1 || $0.first != "0")
        }) else { throw ReleaseError.invalid("Некорректная версия релиза.") }
        parts = chunks.compactMap { Int($0) } + (chunks.count == 2 ? [0] : [])
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}

struct ReleaseManifest: Codable {
    let format: Int
    let version: String
    let build: Int
    let package: String
    let bytes: Int
    let sha256: String
    let files: [String]
}

struct Patch: Codable {
    let version: String
    let build: Int
    let files: [String: Data]
}

enum ReleasePolicy {
    static let packageName = "Jarvis-Update.jarvisupdate"
    static let manifestName = "Jarvis-Update.manifest.json"
    static let signatureName = "Jarvis-Update.manifest.sig"
    static let maxPackage = 4_000_000
    static let maxManifest = 16_384
    static let maxSignature = 128
    static let required: Set<String> = ["Info.plist", "Install.command", "Jarvis.swift",
                                        "Components.swift", "Extras.swift", "Updates.swift",
                                        "ReleasePolicy.swift", "GitHubUpdater.swift", "Icon.swift", "Learning.swift"]
    static func allowed(_ name: String) -> Bool {
        // Only direct, non-hidden Swift filenames in Source and two exact root files.
        // The signed manifest names the exact set for each release.
        name == "Info.plist" || name == "Install.command" ||
        name.range(of: #"\A[A-Za-z][A-Za-z0-9_]{0,40}\.swift\z"#, options: .regularExpression) != nil
    }
    static func tagVersion(_ tag: String) throws -> (ReleaseVersion, Int?) {
        guard tag.hasPrefix("v") else { throw ReleaseError.invalid("Некорректный тег релиза.") }
        let parts = String(tag.dropFirst()).components(separatedBy: "-b")
        guard parts.count <= 2 else { throw ReleaseError.invalid("Некорректный тег релиза.") }
        let version = try ReleaseVersion(parts[0])
        if parts.count == 1 { return (version,nil) }
        guard let build = Int(parts[1]), build > 0, String(build) == parts[1] else {
            throw ReleaseError.invalid("Некорректный номер сборки.")
        }
        return (version,build)
    }
    static func pinnedKey(_ string: String?) throws -> Data {
        guard let string, let key = Data(base64Encoded: string), key.count == 32 else {
            throw ReleaseError.invalid("Обновления отключены: в приложении нет доверенного ключа релизов.")
        }
        return key
    }
    static func verifyManifest(_ raw: Data, signature: Data, key: Data, tag: String?,
                               currentVersion: String, currentBuild: Int) throws -> ReleaseManifest {
        guard !raw.isEmpty, raw.count <= maxManifest, signature.count == 64,
              let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
              verifier.isValidSignature(signature, for: raw) else {
            throw ReleaseError.invalid("Подпись релиза недействительна.")
        }
        let m = try JSONDecoder().decode(ReleaseManifest.self, from: raw)
        let version = try ReleaseVersion(m.version), current = try ReleaseVersion(currentVersion)
        guard m.format == 1, m.package == packageName, m.build > 0,
              m.bytes > 0, m.bytes <= maxPackage, m.files.count <= 32,
              Set(m.files).count == m.files.count, required.isSubset(of: Set(m.files)),
              m.files.allSatisfy(allowed), m.sha256.utf8.count == 64,
              m.sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              tag == nil || tag == "v" + m.version || tag == "v" + m.version + "-b" + String(m.build) else {
            throw ReleaseError.invalid("Некорректный манифест релиза.")
        }
        guard version >= current, m.build > currentBuild else {
            throw ReleaseError.invalid("Релиз не новее установленной версии.")
        }
        return m
    }
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func verifyPackage(_ raw: Data, manifest m: ReleaseManifest, key: Data) throws -> Patch {
        guard raw.count == m.bytes, raw.count <= maxPackage, digest(raw) == m.sha256 else {
            throw ReleaseError.invalid("Размер или SHA-256 пакета не совпадает с подписанным манифестом.")
        }
        let p = try JSONDecoder().decode(Patch.self, from: raw)
        guard p.version == m.version, p.build == m.build, Set(p.files.keys) == Set(m.files),
              p.files.values.allSatisfy({ !$0.isEmpty && $0.count <= 1_000_000 }),
              let data = p.files["Info.plist"],
              let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == "local.silverford.jarvis",
              plist["CFBundleExecutable"] as? String == "Jarvis",
              plist["CFBundleShortVersionString"] as? String == m.version,
              plist["CFBundleVersion"] as? String == String(m.build),
              let pinned = plist["JarvisUpdatePublicKey"] as? String,
              try pinnedKey(pinned) == key else {
            throw ReleaseError.invalid("Содержимое или идентификатор пакета не соответствует релизу.")
        }
        return p
    }
}

// Called by the existing --test entry point on macOS, with a disposable in-memory key.
func testReleasePolicy() {
    do {
        let trusted = Curve25519.Signing.PrivateKey()
        let key = trusted.publicKey.rawRepresentation
        let info: [String: Any] = ["CFBundleIdentifier": "local.silverford.jarvis",
            "CFBundleExecutable": "Jarvis", "CFBundleShortVersionString": "1.3",
            "CFBundleVersion": "4", "JarvisUpdatePublicKey": key.base64EncodedString()]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        var files = Dictionary(uniqueKeysWithValues: ReleasePolicy.required.map { ($0, Data("fixture".utf8)) })
        files["Info.plist"] = plist
        let encoder = JSONEncoder()
        let raw = try encoder.encode(Patch(version: "1.3", build: 4, files: files))
        let manifest = ReleaseManifest(format: 1, version: "1.3", build: 4,
            package: ReleasePolicy.packageName, bytes: raw.count, sha256: ReleasePolicy.digest(raw),
            files: files.keys.sorted())
        let manifestRaw = try encoder.encode(manifest)
        let signature = try trusted.signature(for: manifestRaw)
        let verified = try ReleasePolicy.verifyManifest(manifestRaw, signature: signature, key: key,
            tag: "v1.3", currentVersion: "1.2", currentBuild: 3)
        _ = try ReleasePolicy.verifyPackage(raw, manifest: verified, key: key)
        _ = try ReleasePolicy.verifyManifest(manifestRaw, signature: signature, key: key,
            tag: "v1.3-b4", currentVersion: "1.3", currentBuild: 3)
        let sameTag = try ReleasePolicy.tagVersion("v1.4-b6")
        precondition(sameTag.0 == (try! ReleaseVersion("1.4")) && sameTag.1 == 6)
        print("PASS same-version build update")
        func rejected(_ label: String, _ block: () throws -> Void) {
            do { try block(); fatalError("Updater accepted invalid " + label) }
            catch { print("PASS updater rejected " + label) }
        }
        rejected("wrong signing key") {
            _ = try ReleasePolicy.verifyManifest(manifestRaw, signature: signature,
                key: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation,
                tag: "v1.3", currentVersion: "1.2", currentBuild: 3)
        }
        rejected("modified manifest") {
            _ = try ReleasePolicy.verifyManifest(manifestRaw + Data([32]), signature: signature, key: key,
                tag: "v1.3", currentVersion: "1.2", currentBuild: 3)
        }
        rejected("tag mismatch") {
            _ = try ReleasePolicy.verifyManifest(manifestRaw, signature: signature, key: key,
                tag: "v1.4", currentVersion: "1.2", currentBuild: 3)
        }
        rejected("rollback") {
            _ = try ReleasePolicy.verifyManifest(manifestRaw, signature: signature, key: key,
                tag: "v1.3", currentVersion: "1.3", currentBuild: 4)
        }
        rejected("build rollback") {
            _ = try ReleasePolicy.verifyManifest(manifestRaw, signature: signature, key: key,
                tag: "v1.3", currentVersion: "1.2", currentBuild: 4)
        }
        rejected("package tampering") {
            var tampered = raw; tampered[0] ^= 1
            _ = try ReleasePolicy.verifyPackage(tampered, manifest: verified, key: key)
        }
        rejected("path traversal") {
            let unsafe = ReleaseManifest(format: 1, version: "1.3", build: 4,
                package: ReleasePolicy.packageName, bytes: raw.count, sha256: ReleasePolicy.digest(raw),
                files: manifest.files + ["../Danger.swift"])
            let bytes = try encoder.encode(unsafe)
            _ = try ReleasePolicy.verifyManifest(bytes, signature: trusted.signature(for: bytes), key: key,
                tag: "v1.3", currentVersion: "1.2", currentBuild: 3)
        }
        rejected("missing public key") { _ = try ReleasePolicy.pinnedKey(nil) }
        rejected("noncanonical version") { _ = try ReleaseVersion("1.03") }
        rejected("package key rotation") {
            var changed = info
            changed["JarvisUpdatePublicKey"] = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
            var alteredFiles = files
            alteredFiles["Info.plist"] = try PropertyListSerialization.data(fromPropertyList: changed, format: .xml, options: 0)
            let altered = try encoder.encode(Patch(version: "1.3", build: 4, files: alteredFiles))
            let m = ReleaseManifest(format: 1, version: "1.3", build: 4, package: ReleasePolicy.packageName,
                bytes: altered.count, sha256: ReleasePolicy.digest(altered), files: manifest.files)
            _ = try ReleasePolicy.verifyPackage(altered, manifest: m, key: key)
        }
        print("PASS signed updater policy")
    } catch { fatalError("Updater valid test fixture failed: \(error)") }
}
