import AppKit
import CryptoKit
import Foundation

struct BinaryPatch: Codable {
    let version: String
    let build: Int
    let files: [String:Data]
}
enum BinaryPolicy {
    static let package = "Jarvis-Binary.jarvisupdate"
    static let manifest = "Jarvis-Binary.manifest.json"
    static let signature = "Jarvis-Binary.manifest.sig"
    static let files: Set<String> = ["Jarvis","Info.plist","Jarvis.icns"]
    static let cap = 24_000_000
    static func verifyMetadata(_ data:Data, _ signature:Data, key:Data) throws -> ReleaseManifest {
        guard data.count <= 16384, signature.count == 64,
              let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation:key),
              verifier.isValidSignature(signature,for:data) else {throw ReleaseError.invalid("Подпись обновления недействительна.")}
        let m = try JSONDecoder().decode(ReleaseManifest.self,from:data)
        _ = try ReleaseVersion(m.version)
        guard m.format == 2, m.build > 0, m.package == package, m.bytes > 0, m.bytes <= cap,
              Set(m.files) == files,m.files.count == files.count,m.sha256.utf8.count == 64,
              m.sha256.utf8.allSatisfy({(48...57).contains($0) || (97...102).contains($0)}) else {
            throw ReleaseError.invalid("Некорректный манифест обновления.")
        }
        return m
    }
    static func verifyPackage(_ data:Data, _ m:ReleaseManifest,key:Data) throws -> BinaryPatch {
        guard data.count == m.bytes, data.count <= cap, ReleasePolicy.digest(data) == m.sha256 else {
            throw ReleaseError.invalid("Контрольная сумма обновления не совпадает.")
        }
        let p = try JSONDecoder().decode(BinaryPatch.self,from:data)
        guard p.version == m.version,p.build == m.build,Set(p.files.keys)==files,
              p.files.values.allSatisfy({!$0.isEmpty && $0.count <= cap}),
              let info=p.files["Info.plist"],info.count < 65536,
              let plist=try PropertyListSerialization.propertyList(from:info,format:nil) as? [String:Any],
              plist["CFBundleIdentifier"] as? String == "local.silverford.jarvis",
              plist["CFBundleExecutable"] as? String == "Jarvis",
              plist["CFBundleShortVersionString"] as? String == p.version,
              plist["CFBundleVersion"] as? String == String(p.build),
              plist["CFBundleIconFile"] as? String == "Jarvis.icns",
              try ReleasePolicy.pinnedKey(plist["JarvisUpdatePublicKey"] as? String)==key,
              p.files["Jarvis.icns"]?.prefix(4)==Data("icns".utf8) else {
            throw ReleaseError.invalid("Содержимое сборки не соответствует манифесту.")
        }
        return p
    }
}
enum BinaryChannel {
    static var root:URL {FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/JarvisReleaseChannel",isDirectory:true)}
    static var publicEnabled:Bool {Bundle.main.infoDictionary?["JarvisUpdateFeed"] as? String == "public"}
    // This immutable feed contains compiled binaries only, never source, key or token.
    static let base = "https://github.com/kb509281-creator/JARVIS_MAC_UPDATES/releases/latest/download/"
    static func localFolder() throws -> URL? {
        let pointer=root.appendingPathComponent("latest")
        guard FileManager.default.fileExists(atPath:pointer.path) else{return nil}
        let raw=try boundedRead(pointer,cap:128)
        guard let tag=String(data:raw,encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines) else{throw ReleaseError.invalid("Некорректный локальный канал.")}
        _=try ReleasePolicy.tagVersion(tag)
        let dir=root.appendingPathComponent(tag,isDirectory:true)
        guard try dir.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]).isDirectory == true,
              try dir.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {throw ReleaseError.invalid("Некорректная папка обновления.")}
        return dir
    }
    static func boundedRead(_ u:URL,cap:Int) throws -> Data {
        let attrs=try u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard attrs.isRegularFile == true,attrs.isSymbolicLink != true,let size=attrs.fileSize,size>0,size<=cap else {throw ReleaseError.invalid("Некорректный файл обновления.")}
        let handle=try FileHandle(forReadingFrom:u);defer{try? handle.close()}
        let bytes=try handle.read(upToCount:cap+1) ?? Data()
        guard bytes.count==size,bytes.count<=cap else{throw ReleaseError.invalid("Размер обновления изменился.")}
        return bytes
    }
    static func remote(_ name:String, cap:Int) async throws -> Data {
        guard [BinaryPolicy.manifest,BinaryPolicy.signature,BinaryPolicy.package].contains(name),let url=URL(string:base+name) else {throw ReleaseError.invalid("Некорректный путь релиза.")}
        let config=URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies=false;config.httpCookieAcceptPolicy = .never
        config.timeoutIntervalForRequest=30
        let session=URLSession(configuration:config,delegate:PublicReleaseRedirect(),delegateQueue:nil)
        defer {session.finishTasksAndInvalidate()}
        let (bytes,response)=try await session.bytes(from:url)
        guard (response as? HTTPURLResponse)?.statusCode==200,response.expectedContentLength<=Int64(cap) else{throw ReleaseError.invalid("Канал обновлений недоступен.")}
        var data=Data();data.reserveCapacity(max(0,min(cap,Int(response.expectedContentLength))))
        for try await byte in bytes {guard data.count<cap else{throw ReleaseError.invalid("Файл обновления слишком большой.")};data.append(byte)}
        return data
    }
}
final class PublicReleaseRedirect:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void) {
        guard let u=request.url,u.scheme=="https",u.user==nil,u.password==nil,u.port==nil,let host=u.host?.lowercased() else {completionHandler(nil);return}
        let allowed = (host=="github.com" && u.path.hasPrefix("/kb509281-creator/JARVIS_MAC_UPDATES/releases/download/")) ||
            ["release-assets.githubusercontent.com","objects.githubusercontent.com","github-releases.githubusercontent.com"].contains(host)
        completionHandler(allowed ? URLRequest(url:u) : nil)
    }
}
func testBinaryUpdate(){
    do {
        let signing=Curve25519.Signing.PrivateKey()
        let key=signing.publicKey.rawRepresentation
        let info:[String:Any]=["CFBundleIdentifier":"local.silverford.jarvis","CFBundleExecutable":"Jarvis","CFBundleIconFile":"Jarvis.icns","CFBundleShortVersionString":"1.4","CFBundleVersion":"6","JarvisUpdatePublicKey":key.base64EncodedString()]
        let plist=try PropertyListSerialization.data(fromPropertyList:info,format:.xml,options:0)
        let p=BinaryPatch(version:"1.4",build:6,files:["Info.plist":plist,"Jarvis":Data([1,2]),"Jarvis.icns":Data("icns".utf8)])
        let bytes=try JSONEncoder().encode(p)
        let m=ReleaseManifest(format:2,version:"1.4",build:6,package:BinaryPolicy.package,bytes:bytes.count,sha256:ReleasePolicy.digest(bytes),files:BinaryPolicy.files.sorted())
        let raw=try JSONEncoder().encode(m),sig=try signing.signature(for:raw)
        let checked=try BinaryPolicy.verifyMetadata(raw,sig,key:key)
        _=try BinaryPolicy.verifyPackage(bytes,checked,key:key)
        precondition((try? BinaryPolicy.verifyMetadata(raw+Data([1]),sig,key:key)) == nil)
        precondition((try? BinaryPolicy.verifyPackage(bytes+Data([1]),checked,key:key)) == nil)
        let bad=BinaryPatch(version:"1.4",build:6,files:p.files.merging(["../secrets":Data([1])]){$1})
        let badRaw=try JSONEncoder().encode(bad)
        let badManifest=ReleaseManifest(format:2,version:"1.4",build:6,package:BinaryPolicy.package,bytes:badRaw.count,sha256:ReleasePolicy.digest(badRaw),files:BinaryPolicy.files.sorted())
        precondition((try? BinaryPolicy.verifyPackage(badRaw,badManifest,key:key)) == nil)
        print("PASS binary update signature, hashes, exact files and tamper rejection")
    }catch{fatalError("Binary update self-test: \(error)")}
}
