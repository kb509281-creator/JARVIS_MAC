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

struct Patch:Decodable {
 let version:String,build:Int,files:[String:Data]
}
@MainActor final class Updates:ObservableObject {
 @Published var pending:Patch?
 private var digest=""
 private var timer:Timer?
 init(){
 check()
 timer=Timer.scheduledTimer(withTimeInterval:60,repeats:true){[weak self] _ in Task{@MainActor in self?.check()}}
 }
 func choose(){
 NSApp.activate(ignoringOtherApps:true)
 let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false;p.canCreateDirectories=true
 p.message="Папка для файлов .jarvisupdate"
 if p.runModal() == .OK,let u=p.url{UserDefaults.standard.set(u.path,forKey:"patchFolder");check(report:true)}
 }
 func show(_ s:String){let a=NSAlert();a.messageText=s;NSApp.activate(ignoringOtherApps:true);a.runModal()}
 func check(report:Bool=false){
 pending=nil
 guard let path=UserDefaults.standard.string(forKey:"patchFolder") else{if report{choose()};return}
 guard let files=try? fm.contentsOfDirectory(at:URL(fileURLWithPath:path),includingPropertiesForKeys:nil,options:.skipsHiddenFiles) else{if report{show("Папка недоступна.")};return}
 let current=Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "3") ?? 3
 for file in files where file.pathExtension=="jarvisupdate" {
 guard let info=try? file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),info.isRegularFile==true,info.isSymbolicLink != true,(info.fileSize ?? 0)<4000000,
 let data=try? Data(contentsOf:file),let p=try? JSONDecoder().decode(Patch.self,from:data),
 p.build>(pending?.build ?? current),p.version.range(of:#"^[0-9]+(\.[0-9]+){1,2}$"#,options:.regularExpression) != nil,
 p.files["Info.plist"] != nil,p.files["Install.command"] != nil,
 p.files.keys.allSatisfy({$0=="Info.plist" || $0=="Install.command" || $0.range(of:#"^[a-zA-Z0-9_]+\.swift$"#,options:.regularExpression) != nil}) else{continue}
 pending=p;digest=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
 }
 if report{show(pending.map{"Доступна версия "+$0.version} ?? "Новых пакетов в папке нет.")}
 }
 func install(_ p:Patch){
 let expected=digest
 let a=NSAlert(),field=NSTextField(frame:NSRect(x:0,y:0,width:320,height:26))
 NSApp.activate(ignoringOtherApps:true)
 a.messageText="Установить Jarvis "+p.version+"?"
 a.informativeText="Будет запущен код обновления. Вставь SHA-256 из сообщения с релизом. Предыдущая версия останется на диске."
 a.accessoryView=field;a.addButton(withTitle:"Отмена");a.addButton(withTitle:"Установить")
 guard a.runModal() == .alertSecondButtonReturn else{return}
 guard field.stringValue.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)==expected,!expected.isEmpty else{show("Контрольная сумма не совпала.");return}
 do{
 let root=home.appendingPathComponent(UUID().uuidString),src=root.appendingPathComponent("Source")
 try fm.createDirectory(at:src,withIntermediateDirectories:true)
 for (key,value) in p.files{try value.write(to:(key.hasSuffix(".swift") ? src:root).appendingPathComponent(key))}
 let script=root.appendingPathComponent("Install.command")
 try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:script.path)
 if NSWorkspace.shared.open(script){NSApp.terminate(nil)}else{show("Не удалось запустить установщик.")}
 }catch{show(error.localizedDescription)}
 }
}
