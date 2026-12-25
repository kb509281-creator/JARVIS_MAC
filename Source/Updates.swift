import AppKit
import SwiftUI
import CryptoKit

@MainActor func chooseCity(){
 let a=NSAlert(),field=NSTextField(frame:NSRect(x:0,y:0,width:250,height:26))
 field.stringValue=UserDefaults.standard.string(forKey:"city") ?? "Хожув"
 a.messageText="Город для Open-Meteo";a.accessoryView=field
 a.addButton(withTitle:"Сохранить");a.addButton(withTitle:"Отмена")
 if a.runModal() == .alertFirstButtonReturn && !field.stringValue.isEmpty {UserDefaults.standard.set(field.stringValue,forKey:"city")}
}

struct UpdateOffer {
    let manifest: ReleaseManifest
    let asset: GitHubAsset
    var version: String { manifest.version }
    var build: Int { manifest.build }
}
@MainActor final class Updates: ObservableObject {
    @Published private(set) var pending: UpdateOffer?
    @Published private(set) var status = "Обновления GitHub"
    @Published private(set) var busy = false
    private var timer: Timer?
    private var generation = UUID()
    private var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    private var currentBuild: Int { Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? -1 }
    private func key() throws -> Data {
        try ReleasePolicy.pinnedKey(Bundle.main.infoDictionary?["JarvisUpdatePublicKey"] as? String)
    }
    init() {
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
    }
    func choose() {
        do { _ = try key() } catch { show(error.localizedDescription); return }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert(), field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
        a.messageText = "Доступ к приватным обновлениям Jarvis"
        a.informativeText = "Создай fine-grained GitHub token только для JARVIS_MAC: Contents — Read-only. Вставь его здесь один раз. Он сохраняется в Связке ключей Mac, не в исходниках."
        a.accessoryView = field
        a.addButton(withTitle: "Сохранить")
        a.addButton(withTitle: "Отмена")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let token = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        field.stringValue = ""
        do {
            try UpdateCredential.save(token)
            generation = UUID()
            busy = false
            pending = nil
            check(report: true)
        } catch { show(error.localizedDescription) }
    }
    func disableGitHub() {
        do {
            try UpdateCredential.remove()
            generation = UUID()
            busy = false
            pending = nil
            status = "GitHub отключён"
        } catch { show(error.localizedDescription) }
    }
    func show(_ message: String) {
        let a = NSAlert()
        a.messageText = message
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
    func check(report: Bool = false) {
        guard !busy else { return }
        guard let token = UpdateCredential.read() else {
            pending = nil
            status = "Настрой доступ к GitHub"
            if report { choose() }
            return
        }
        let trustedKey: Data
        do {
            trustedKey = try key()
            guard currentBuild > 0 else { throw ReleaseError.invalid("Не удалось определить установленную сборку.") }
        } catch {
            pending = nil
            status = error.localizedDescription
            if report { show(status) }
            return
        }
        busy = true
        status = "Проверка обновлений…"
        let checkID = generation
        Task {
            defer { if generation == checkID { busy = false } }
            do {
                let client = GitHubUpdater(token: token)
                guard let r = try await client.latest() else {
                    if generation == checkID { pending = nil; status = "Новых релизов нет" }
                    return
                }
                // Validate the release tag before comparing. Older/current tags are not offers.
                let (offeredVersion, offeredBuild) = try ReleasePolicy.tagVersion(r.tag_name)
                let installedVersion = try ReleaseVersion(currentVersion)
                if offeredVersion < installedVersion || (offeredVersion == installedVersion && (offeredBuild ?? currentBuild) <= currentBuild) {
                    if generation == checkID { pending = nil; status = "Установлена актуальная версия" }
                } else {
                    let ma = try r.asset(ReleasePolicy.manifestName, cap: ReleasePolicy.maxManifest)
                    let sa = try r.asset(ReleasePolicy.signatureName, cap: ReleasePolicy.maxSignature)
                    let pa = try r.asset(ReleasePolicy.packageName, cap: ReleasePolicy.maxPackage)
                    let manifest = try await client.download(ma, cap: ReleasePolicy.maxManifest)
                    let signature = try await client.download(sa, cap: ReleasePolicy.maxSignature)
                    let checked = try ReleasePolicy.verifyManifest(manifest, signature: signature,
                        key: trustedKey, tag: r.tag_name, currentVersion: currentVersion,
                        currentBuild: currentBuild)
                    guard pa.size == checked.bytes else {
                        throw ReleaseError.invalid("Размер пакета в GitHub не совпадает с манифестом.")
                    }
                    guard generation == checkID else { return }
                    pending = UpdateOffer(manifest: checked, asset: pa)
                    status = "Доступна сборка " + String(checked.build)
                }
            } catch {
                guard generation == checkID else { return }
                pending = nil
                // Only trusted, controlled errors may be displayed; no URL/token or JSON dump.
                status = (error as? ReleaseError)?.localizedDescription ?? "Не удалось проверить релиз."
            }
            if report && generation == checkID { show(status) }
        }
    }
    func install(_ offer: UpdateOffer) {
        guard !busy, let current = pending, current.build == offer.build,
              current.manifest.sha256 == offer.manifest.sha256, let token = UpdateCredential.read() else { return }
        let a = NSAlert()
        NSApp.activate(ignoringOtherApps: true)
        a.messageText = "Обновить Jarvis до сборки " + String(offer.build) + "?"
        a.informativeText = "Скачивается подписанный пакет из приватного репозитория. Программа обновится на месте, резервная копия и настройки сохранятся. Для сборки нужны инструменты Apple."
        a.addButton(withTitle: "Установить")
        a.addButton(withTitle: "Отмена")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        busy = true
        status = "Загрузка обновления…"
        let installID = generation
        Task {
            defer { if generation == installID { busy = false } }
            do {
                let trustedKey = try key()
                let raw = try await GitHubUpdater(token: token).download(offer.asset, cap: ReleasePolicy.maxPackage)
                let patch = try ReleasePolicy.verifyPackage(raw, manifest: offer.manifest, key: trustedKey)
                guard generation == installID else { return }
                guard try ReleaseVersion(patch.version) >= ReleaseVersion(currentVersion), patch.build > currentBuild else {
                    throw ReleaseError.invalid("Эта версия уже установлена.")
                }
                // Private, unpredictable staging directory; never extract arbitrary archive paths or follow symlinks.
                let staging = fm.temporaryDirectory.appendingPathComponent("Jarvis-update-" + UUID().uuidString)
                try fm.createDirectory(at: staging, withIntermediateDirectories: false,
                                       attributes: [.posixPermissions: 0o700])
                do {
                    let src = staging.appendingPathComponent("Source")
                    try fm.createDirectory(at: src, withIntermediateDirectories: false,
                                           attributes: [.posixPermissions: 0o700])
                    for (name, value) in patch.files {
                        let dest = (name.hasSuffix(".swift") ? src : staging).appendingPathComponent(name)
                        try value.write(to: dest, options: [.withoutOverwriting])
                    }
                    let script = staging.appendingPathComponent("Install.command")
                    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
                    // Start only the authenticated release installer, without shell interpolation.
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/bin/bash")
                    process.arguments = [script.path]
                    process.currentDirectoryURL = staging
                    let log = staging.appendingPathComponent("install.log")
                    _ = fm.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600])
                    let handle = try FileHandle(forWritingTo: log)
                    process.standardOutput = handle
                    process.standardError = handle
                    status = "Сборка версии " + offer.version + "…"
                    let exitCode: Int32 = try await withCheckedThrowingContinuation { continuation in
                        process.terminationHandler = { finished in
                            try? handle.close()
                            continuation.resume(returning: finished.terminationStatus)
                        }
                        do { try process.run() }
                        catch {
                            try? handle.close()
                            continuation.resume(throwing: ReleaseError.invalid("Не удалось запустить установщик."))
                        }
                    }
                    guard exitCode == 0 else {
                        throw ReleaseError.invalid("Сборка не завершена. Старая версия сохранена. Журнал: " + log.path)
                    }
                    try? fm.removeItem(at: staging)
                    pending = nil
                    status = "Обновление установлено"
                    NSApp.terminate(nil)
                } catch {
                    // Preserve failure log for debugging, never remove installed app or user data.
                    throw error
                }
            } catch {
                if generation == installID {
                    status = (error as? ReleaseError)?.localizedDescription ?? "Не удалось установить обновление."
                    show(status)
                }
            }
        }
    }
}
