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
    let manifest:ReleaseManifest
    let local:URL?
    var version:String{manifest.version}
    var build:Int{manifest.build}
}
@MainActor final class Updates:ObservableObject {
    @Published private(set) var pending:UpdateOffer?
    @Published private(set) var status="Проверка обновлений"
    @Published private(set) var busy=false
    private var timer:Timer?
    private var currentVersion:String{Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""}
    private var currentBuild:Int{Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? -1}
    private func key()throws->Data{try ReleasePolicy.pinnedKey(Bundle.main.infoDictionary?["JarvisUpdatePublicKey"] as? String)}
    init(){
        check()
        timer=Timer.scheduledTimer(withTimeInterval:900,repeats:true){[weak self] _ in Task{@MainActor in self?.check()}}
    }
    func show(_ message:String){
        let a=NSAlert();a.messageText=message;NSApp.activate(ignoringOtherApps:true);a.runModal()
    }
    func bytes(_ file:String,cap:Int,local:URL?) async throws->Data{
        if let local{return try BinaryChannel.boundedRead(local.appendingPathComponent(file),cap:cap)}
        return try await BinaryChannel.remote(file,cap:cap)
    }
    func check(report:Bool=false){
        guard !busy else{return};busy=true;status="Проверяю обновления…"
        Task{
            defer{busy=false}
            do{
                let trusted=try key()
                // For private owner builds the publisher mirrors the identical signed binary here.
                // For distribution, the configured public binary-only feed requires no credentials.
                let local=BinaryChannel.publicEnabled ? nil : try BinaryChannel.localFolder()
                if local==nil && !BinaryChannel.publicEnabled {
                    pending=nil;status="В канале пока нет новых сборок."
                }else{
                    let data=try await bytes(BinaryPolicy.manifest,cap:16384,local:local)
                    let sig=try await bytes(BinaryPolicy.signature,cap:64,local:local)
                    let m=try BinaryPolicy.verifyMetadata(data,sig,key:trusted)
                    if try ReleaseVersion(m.version)>=ReleaseVersion(currentVersion),m.build>currentBuild {
                        pending=UpdateOffer(manifest:m,local:local);status="Доступно обновление (сборка "+String(m.build)+")"
                    }else{pending=nil;status="Установлена актуальная версия"}
                }
            }catch{pending=nil;status=(error as? ReleaseError)?.localizedDescription ?? "Не удалось проверить обновления."}
            if report{show(status)}
        }
    }
    func install(_ offer:UpdateOffer){
        guard !busy,let current=pending,current.manifest.sha256==offer.manifest.sha256 else{return}
        let a=NSAlert();NSApp.activate(ignoringOtherApps:true);a.messageText="Установить сборку "+String(offer.build)+"?"
        a.informativeText="Jarvis обновится на месте. Настройки и резервная копия сохранятся."
        a.addButton(withTitle:"Обновить");a.addButton(withTitle:"Отмена")
        guard a.runModal() == .alertFirstButtonReturn else{return}
        busy=true;status="Получаю подписанное обновление…"
        Task{
            defer{busy=false}
            do{
                let trusted=try key()
                let data=try await bytes(BinaryPolicy.package,cap:BinaryPolicy.cap,local:offer.local)
                let patch=try BinaryPolicy.verifyPackage(data,offer.manifest,key:trusted)
                guard try ReleaseVersion(patch.version)>=ReleaseVersion(currentVersion),patch.build>currentBuild else{throw ReleaseError.invalid("Обновление устарело.")}
                try await installBinary(patch)
                pending=nil;status="Обновление установлено";NSApp.terminate(nil)
            }catch{status=(error as? ReleaseError)?.localizedDescription ?? "Установка не завершена. Старая сборка сохранена.";show(status)}
        }
    }
    private func run(_ exe:String,_ args:[String]) async throws {
        let p=Process();p.executableURL=URL(fileURLWithPath:exe);p.arguments=args
        p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
        let status:Int32=try await withCheckedThrowingContinuation{continuation in
            p.terminationHandler={continuation.resume(returning:$0.terminationStatus)}
            do{try p.run()}catch{continuation.resume(throwing:error)}
        }
        guard status==0 else{throw ReleaseError.invalid("Проверка новой сборки не прошла.")}
    }
    private func installBinary(_ patch:BinaryPatch) async throws{
        let fm=FileManager.default
        let destination=Bundle.main.bundleURL
        guard destination.lastPathComponent=="Jarvis.app",destination.pathExtension=="app",
              try destination.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {
            throw ReleaseError.invalid("Для обновления помести приложение Jarvis.app в папку «Программы».")
        }
        let stage=destination.deletingLastPathComponent().appendingPathComponent(".Jarvis-stage-"+UUID().uuidString,isDirectory:true)
        let backupRoot=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/JarvisBackups.noindex",isDirectory:true)
        let backup=backupRoot.appendingPathComponent("previous-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let app=stage.appendingPathComponent("Jarvis.app",isDirectory:true)
        let contents=app.appendingPathComponent("Contents",isDirectory:true),mac=contents.appendingPathComponent("MacOS",isDirectory:true),res=contents.appendingPathComponent("Resources",isDirectory:true)
        try fm.createDirectory(at:mac,withIntermediateDirectories:true)
        try fm.createDirectory(at:res,withIntermediateDirectories:false)
        try patch.files["Info.plist"]!.write(to:contents.appendingPathComponent("Info.plist"),options:.withoutOverwriting)
        let exe=mac.appendingPathComponent("Jarvis")
        try patch.files["Jarvis"]!.write(to:exe,options:.withoutOverwriting)
        try fm.setAttributes([.posixPermissions:0o755],ofItemAtPath:exe.path)
        try patch.files["Jarvis.icns"]!.write(to:res.appendingPathComponent("Jarvis.icns"),options:.withoutOverwriting)
        status="Проверяю новую сборку…"
        try await run("/usr/bin/codesign",["--force","--sign","-",app.path])
        try await run("/usr/bin/codesign",["--verify","--strict",app.path])
        try await run(exe.path,["--test"])
        try fm.createDirectory(at:backup,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let old=backup.appendingPathComponent("Jarvis.app.backup",isDirectory:true)
        try fm.moveItem(at:destination,to:old)
        do{try fm.moveItem(at:app,to:destination)}catch{try? fm.moveItem(at:old,to:destination);throw error}
        do{try await run("/usr/bin/open",["-n",destination.path])}catch{
            try? fm.moveItem(at:destination,to:backup.appendingPathComponent("Failed.app.backup"))
            try? fm.moveItem(at:old,to:destination);throw error
        }
        try? fm.removeItem(at:stage) // empty, newly created staging folder only
    }
}
