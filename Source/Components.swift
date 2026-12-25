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
let visionModelName="qwen2.5vl:3b"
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
 for case let file as URL in it where file.lastPathComponent==name && fm.isExecutableFile(atPath:file.path) && file.resolvingSymlinksInPath().path.hasPrefix(dir.resolvingSymlinksInPath().path+"/"){return file}
 throw Fault("В архиве отсутствует "+name)
}
func installPart(_ link:String,_ expected:String?,_ stage:URL) async throws{
 let url=URL(string:"https://github.com/"+link)!
 let (tmp,res)=try await URLSession.shared.download(from:url)
 defer{try? fm.removeItem(at:tmp)}
 guard let h=res as? HTTPURLResponse,h.statusCode==200,h.url?.scheme=="https" else{throw Fault("Сервер загрузки недоступен. Повтори попытку.")}
 if let sha=expected{try verified(tmp,sha)}
 try Task.checkCancellation()
 try extract(tmp,stage)
}
func prepareVoice(_ stage:URL) throws {
 let packed=stage.appendingPathComponent("packed")
 let unpacked=stage.appendingPathComponent("data")
 let exe=try findExe(in:packed,name:"sherpa-onnx-offline-tts")
 let root=exe.deletingLastPathComponent().deletingLastPathComponent()
 guard root.resolvingSymlinksInPath().path.hasPrefix(packed.resolvingSymlinksInPath().path),fm.fileExists(atPath:root.appendingPathComponent("lib").path) else{throw Fault("В архиве отсутствуют библиотеки речи. "+root.path+" "+packed.path)}
 try fm.moveItem(at:root,to:stage.appendingPathComponent(runtime))
 let target=stage.appendingPathComponent(profile)
 let original=unpacked.appendingPathComponent(profile)
 let source=fm.fileExists(atPath:original.path) ? original:unpacked
 guard let it=fm.enumerator(at:source,includingPropertiesForKeys:[.isSymbolicLinkKey]) else{throw Fault("Нет модели.")}
 for case let file as URL in it {
 guard try file.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else{throw Fault("Неверная структура голоса.")}
 }
 for file in ["ru_RU-dmitri-medium.onnx","tokens.txt","espeak-ng-data"] {
 guard fm.fileExists(atPath:source.appendingPathComponent(file).path) else{throw Fault("Неполная модель голоса.")}
 }
 try fm.moveItem(at:source,to:target)
}
func renderVoice(_ text:String,dir:URL)async throws->URL{
 let file=dir.appendingPathComponent("sample.wav")
 if text==testLine && fm.fileExists(atPath:file.path){return file}
 let greetingURL=dir.appendingPathComponent("greeting.wav")
 if text==greeting && fm.fileExists(atPath:greetingURL.path){return greetingURL}
 let target=text==testLine ? file : text==greeting ? greetingURL : fm.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
 let work=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
 defer{try? fm.removeItem(at:work)}
 let model=dir.appendingPathComponent(profile)
 let bin=dir.appendingPathComponent(runtime)
 let p=Process()
 p.executableURL=bin.appendingPathComponent("bin/sherpa-onnx-offline-tts")
 p.environment=["DYLD_LIBRARY_PATH":bin.appendingPathComponent("lib").path,"PATH":"/usr/bin:/bin","LANG":"en_US.UTF-8"]
 p.arguments=["--vits-model="+model.appendingPathComponent("ru_RU-dmitri-medium.onnx").path,"--vits-tokens="+model.appendingPathComponent("tokens.txt").path,"--vits-data-dir="+model.appendingPathComponent("espeak-ng-data").path,"--output-filename="+work.path,"--num-threads=2"," "+text]
 p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
 try p.run()
 defer{if p.isRunning{p.terminate()}}
 for _ in 0..<900 {
 if !p.isRunning{break}
 try await Task.sleep(nanoseconds:50000000)
 }
 guard !p.isRunning,p.terminationStatus==0,let sound=try? AVAudioFile(forReading:work),sound.length>1000 else{throw Fault("Не удалось синтезировать пробный звук. Проверь комплект голоса.")}
 try fm.moveItem(at:work,to:target)
 return target
}
@MainActor final class Components:ObservableObject{
 static let shared=Components()
 @Published var voice=fm.fileExists(atPath:voiceDir.appendingPathComponent("sample.wav").path)
 @Published var vision=fm.fileExists(atPath:home.appendingPathComponent("vision-ready").path)
 @Published var ai=fm.fileExists(atPath:home.appendingPathComponent("ready").path)
 @Published var message=""
 @Published var working=false
 @Published var visible = !fm.fileExists(atPath:voiceDir.appendingPathComponent("sample.wav").path)
 private var job:Task<Void,Never>?
 private var service:Process?
 private var clip:AVAudioPlayer?
 private let port=Int.random(in:49160...63500)
 var base:String{"http://127.0.0.1:"+String(port)}
 func shutdown(){if service?.isRunning==true{service?.terminate()};service=nil}
 func cancel(){job?.cancel();if !ai{shutdown()}}
 func launch() async throws{
 if service?.isRunning==true{return}
 let exe=try findExe(in:aiDir,name:"ollama")
 let p=Process();p.executableURL=exe;p.arguments=["serve"]
 var env=ProcessInfo.processInfo.environment
 env["OLLAMA_HOST"]="127.0.0.1:"+String(port);env["OLLAMA_MODELS"]=modelDir.path;env["OLLAMA_NO_CLOUD"]="1";env["OLLAMA_KEEP_ALIVE"]="45s"
 env["HOME"]=home.path;env["OLLAMA_CONTEXT_LENGTH"]="4096"
 p.environment=env;p.currentDirectoryURL=aiDir;p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
 try p.run();service=p
 for _ in 0..<60{
 try await Task.sleep(nanoseconds:200000000)
 guard p.isRunning else{service=nil;throw Fault("Локальная служба ИИ не запустилась. Попробуй переустановить компонент.")}
 if let (_,r)=try? await URLSession.shared.data(from:URL(string:base+"/api/version")!), (r as? HTTPURLResponse)?.statusCode==200{return}
 }
 shutdown();throw Fault("Служба не ответила за 12 секунд.")
 }
 func pull(_ model:String="qwen2.5:3b")async throws{
 guard ["qwen2.5:3b",visionModelName].contains(model) else{throw Fault("Модель не разрешена.")}
 var request=URLRequest(url:URL(string:base+"/api/pull")!,timeoutInterval:1800)
 request.httpMethod="POST";request.setValue("application/json",forHTTPHeaderField:"Content-Type")
 request.httpBody=try JSONSerialization.data(withJSONObject:["model":model,"stream":true])
 let (bytes,response)=try await URLSession.shared.bytes(for:request)
 guard (response as? HTTPURLResponse)?.statusCode==200 else{throw Fault("Модель недоступна. Проверь подключение.")}
 for try await line in bytes.lines{
 try Task.checkCancellation()
 guard let row=try JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any] else{continue}
 if let error=row["error"] as? String{throw Fault(error)}
 if row["status"] as? String=="success"{return}
 if let n=row["completed"] as? Int,let d=row["total"] as? Int,d>0{message="Загрузка части модели • "+String(n*100/d)+" %"}
 }
 throw Fault("Загрузка модели прервана. Нажми «Установить» ещё раз.")
 }
 func install(_ speech:Bool){
 guard !working else{return}
 working=true;message="Подготовка…"
 job=Task{
 defer{working=false;job=nil}
 do{
 try fm.createDirectory(at:home,withIntermediateDirectories:true)
 let stage=home.appendingPathComponent(UUID().uuidString)
 try fm.createDirectory(at:stage,withIntermediateDirectories:true)
 defer{try? fm.removeItem(at:stage)}
 if speech{
 let packed=stage.appendingPathComponent("packed")
 let unpacked=stage.appendingPathComponent("data")
 for d in [packed,unpacked]{try fm.createDirectory(at:d,withIntermediateDirectories:true)}
 message="1/3 • Загружаю речевой модуль…"
 try await installPart("k2-fsa/sherpa-onnx/releases/download/v1.13.8/"+runtime+".tar.bz2","2249f97f10df7d828af1b0d10e3d1eeaa2198b60b9a999a7ed853c150181ccfd",packed)
 message="2/3 • Загружаю мужской голос Дмитрия…"
 try await installPart("k2-fsa/sherpa-onnx/releases/download/tts-models/"+profile+".tar.bz2",nil,unpacked)
 try prepareVoice(stage)
 message="3/3 • Проверяю звук и готовлю приветствие…"
 _=try await renderVoice(testLine,dir:stage)
 _=try await renderVoice(greeting,dir:stage)
 try Task.checkCancellation()
 if fm.fileExists(atPath:voiceDir.path){_ = try fm.replaceItemAt(voiceDir,withItemAt:stage)}else{try fm.moveItem(at:stage,to:voiceDir)}
 voice=true;message="Дмитрий готов. Нажми «Послушать»."
 }else{
 if !fm.fileExists(atPath:aiDir.path) || ai{
 shutdown();message="1/2 • Загружаю локальный модуль ИИ…"
 try await installPart("ollama/ollama/releases/download/v0.40.11/ollama-darwin.tgz","aea7d3f2e32371b7644a6e2ec8d4f26820a0e3965918cce8a46cef3e947f6291",stage)
 _=try findExe(in:stage,name:"ollama")
 if fm.fileExists(atPath:aiDir.path){_=try fm.replaceItemAt(aiDir,withItemAt:stage)}else{try fm.moveItem(at:stage,to:aiDir)}
 }
 try fm.createDirectory(at:modelDir,withIntermediateDirectories:true)
 message="2/2 • Получаю Qwen 2.5…"
 try await launch();try await pull()
 try Data("ok".utf8).write(to:home.appendingPathComponent("ready"))
 ai=true;message="ИИ готов. Спроси «Джарвис, почему небо голубое?»"
 }
 }catch{
 if !speech{shutdown()}
 message=Task.isCancelled ? "Загрузка отменена." : "Ошибка. "+error.localizedDescription
 }
 }
 }
 func installVision(){
 guard !working else{return}
 guard ai else{message="Сначала установи локальный ИИ.";return}
 working=true;message="Подготавливаю визуальную модель (около 3,2 ГБ)…"
 job=Task{
 defer{working=false;job=nil}
 do{try await launch();try await pull(visionModelName);try Task.checkCancellation();try Data("ok".utf8).write(to:home.appendingPathComponent("vision-ready"));vision=true;message="Визуальный ИИ установлен. Скажи «посмотри на экран»."}
 catch{message=Task.isCancelled ? "Загрузка отменена.":"Ошибка установки визуального ИИ: "+error.localizedDescription}
 }
 }
 func preview(){
 do{clip=try AVAudioPlayer(contentsOf:voiceDir.appendingPathComponent("sample.wav"));if clip?.play() != true{message="Проверь устройство звука."}}
 catch{message="Не удалось проиграть пример. Переустанови голос."}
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
 VStack(alignment:.leading,spacing:6){
 HStack{Text("Визуальный ИИ  •  локально").bold();Spacer();if c.vision{Image(systemName:"checkmark.circle.fill")}}
 Text("Qwen 2.5 VL 3B • около 3,2 ГБ. Один кадр окна по запросу; не отправляется в облако.").font(.caption).foregroundStyle(.secondary)
 Button(c.vision ? "Переустановить визуальный ИИ":"Установить визуальный ИИ"){c.installVision()}.disabled(c.working || !c.ai)
 }
 if c.voice{Button("Послушать Дмитрия"){c.preview()}.disabled(c.working)}
 if c.working{HStack{ProgressView().controlSize(.small);Button("Отменить"){c.cancel()}}}
 Text(c.message).foregroundStyle(.white).lineLimit(5).fixedSize(horizontal:false,vertical:true)
 Text("Загрузка с GitHub и из реестра Ollama. Модули хранятся в папке JarvisLocal и запускаются на этом Mac. Системные разрешения на микрофон и распознавание запрашиваются отдельно.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
 }.padding(24).frame(width:520).preferredColorScheme(.dark)
 }
 func row(_ speech:Bool,_ title:String,_ detail:String,_ ready:Bool)->some View{
 VStack(alignment:.leading,spacing:8){
 HStack{Text(title).bold();Spacer();if ready{Image(systemName:"checkmark.circle.fill").foregroundStyle(.white)}}
 Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
 Button(ready ? "Переустановить":"Установить"){c.install(speech)}.buttonStyle(.borderedProminent).tint(Color(white:0.32)).disabled(c.working)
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
