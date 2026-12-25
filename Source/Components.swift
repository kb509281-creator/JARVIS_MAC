import Foundation
import CryptoKit
import SwiftUI
import AppKit
import AVFoundation

let fm=FileManager.default
let home=fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("JarvisLocal")
let voiceDir=home.appendingPathComponent("Dmitri")
let aiDir=home.appendingPathComponent("Engine")
let modelDir=home.appendingPathComponent("Models")
let runtime="sherpa-onnx-v1.13.8-osx-universal2-shared"
let profile="vits-piper-ru_RU-dmitri-medium"
let greeting="На связи, Кирилл."
let testLine="Добрый день, Кирилл. Голос настроен. Жду команду."
struct Fault:LocalizedError {
 let reason:String
 init(_ r:String){reason=r}
 var errorDescription:String?{reason}
}
func digest(_ data:Data)->String {SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()}
func verified(_ file:URL,_ sha:String)throws{
 let d=try Data(contentsOf:file,options:.mappedIfSafe)
 guard digest(d)==sha else{throw Fault("Контрольная сумма не совпала. Установка остановлена.")}
}
func extract(_ archive:URL,_ root:URL)throws{
 let files=readTool("/usr/bin/tar",["-tf",archive.path])
 guard files != "ERROR",!files.isEmpty,files.split(separator:"\n").allSatisfy({!$0.hasPrefix("/") && !$0.split(separator:"/").contains("..")}) else {throw Fault("Некорректный архив.")}
 guard readTool("/usr/bin/tar",["-xf",archive.path,"-C",root.path]) != "ERROR" else{throw Fault("Не удалось распаковать архив. Проверь свободное место.")}
}
func findExe(in dir:URL,name:String)throws->URL{
 guard let it=fm.enumerator(at:dir,includingPropertiesForKeys:nil) else{throw Fault("Компонент не установлен.")}
 for case let file as URL in it where file.lastPathComponent==name && fm.isExecutabl…2387 tokens truncated…р. Переустанови голос."}
 }
}
struct Setup:View{
 @ObservedObject var c=Components.shared
 var body:some View{
 VStack(alignment:.leading,spacing:18){
 HStack{Text("Компоненты Jarvis").font(.title2.bold());Spacer()
 Button("Закрыть"){c.visible=false}.keyboardShortcut(.cancelAction)}
 Text("Выбирай только то, что нужно. Команды и таймер уже работают без загрузок.").fixedSize(horizontal:false,vertical:true)
 row(true,"Дмитрий  •  русский мужской голос","Piper + sherpa-onnx  •  около 100 МБ.\nДо установки ответы будут только текстом.",c.voice)
 row(false,"Локальный ИИ  •  по желанию","Qwen 2.5 3B + движок Ollama  •  около 2,1 ГБ.\nДля свободных вопросов. Оставь 4 ГБ свободного места.",c.ai)
 if c.voice{Button("Послушать Дмитрия"){c.preview()}.disabled(c.working)}
 if c.working{HStack{ProgressView().controlSize(.small);Button("Отменить"){c.cancel()}}}
 Text(c.message).foregroundStyle(.cyan).lineLimit(5).fixedSize(horizontal:false,vertical:true)
 Text("Загрузка с GitHub и из реестра Ollama. Модули хранятся в папке JarvisLocal и запускаются на этом Mac. Системные разрешения на микрофон и распознавание запрашиваются отдельно.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
 }.padding(24).frame(width:520).preferredColorScheme(.dark)
 }
 func row(_ speech:Bool,_ title:String,_ detail:String,_ ready:Bool)->some View{
 VStack(alignment:.leading,spacing:8){
 HStack{Text(title).bold();Spacer();if ready{Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)}}
 Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
 Button(ready ? "Переустановить":"Установить"){c.install(speech)}.buttonStyle(.borderedProminent).tint(.teal).disabled(c.working)
 }.padding(14).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
 }
}
func testParts(){
 let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 try! fm.createDirectory(at:root,withIntermediateDirectories:true)
 defer{try? fm.removeItem(at:root)}
 let item=root.appendingPathComponent("file")
 try! Data("abc".utf8).write(to:item)
 try! verified(item,"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
 precondition((try? verified(item,"bad"))==nil)
 let a=root.appendingPathComponent("bundle.tar.bz2")
 precondition(readTool("/usr/bin/tar",["-cjf",a.path,"-C",root.path,"file"]) != "ERROR")
 try! fm.removeItem(at:item)
 try! extract(a,root)
 precondition((try? String(contentsOf:item,encoding:.utf8))=="abc")
 precondition((try? findExe(in:root,name:"ollama"))==nil)
 let engine=root.appendingPathComponent("packed/folder")
 let model=root.appendingPathComponent("data/"+profile)
 for d in [engine.appendingPathComponent("bin"),engine.appendingPathComponent("lib"),model.appendingPathComponent("espeak-ng-data")]{try! fm.createDirectory(at:d,withIntermediateDirectories:true)}
 let exe=engine.appendingPathComponent("bin/sherpa-onnx-offline-tts")
 try! Data().write(to:exe)
 try! fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:exe.path)
 for f in ["tokens.txt","ru_RU-dmitri-medium.onnx"]{try! Data().write(to:model.appendingPathComponent(f))}
 try! prepareVoice(root)
 precondition(fm.fileExists(atPath:root.appendingPathComponent(runtime+"/bin/sherpa-onnx-offline-tts").path))
 print("Installer checks OK")
}
