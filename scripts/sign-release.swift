import Foundation
import CryptoKit
import Darwin

// Keep the raw 32-byte private signing key outside the checkout.
// keygen refuses to overwrite an existing file.
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
let args = CommandLine.arguments
guard args.count >= 3 else { fail("Usage: swift sign-release.swift keygen|public|sign KEY [MANIFEST SIGNATURE]") }
let keyURL = URL(fileURLWithPath: args[2])
do {
    switch args[1] {
    case "keygen":
        guard args.count == 3 else { fail("keygen KEY") }
        let key = Curve25519.Signing.PrivateKey()
        let fd = open(keyURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { fail("Cannot create new signing key (already exists or unsafe path).") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try handle.write(contentsOf: key.rawRepresentation)
        try handle.close()
        print(key.publicKey.rawRepresentation.base64EncodedString())
    case "public", "sign":
        let fd = open(keyURL.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { fail("Cannot read signing key.") }
        var attrs = stat()
        guard fstat(fd, &attrs) == 0, (attrs.st_mode & S_IFMT) == S_IFREG,
              (attrs.st_mode & 0o077) == 0, attrs.st_uid == getuid(), attrs.st_size == 32
              else { close(fd); fail("Key must be a 32-byte regular file owned by you and mode 600.") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        let raw = try handle.readToEnd() ?? Data()
        try handle.close()
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: raw)
        if args[1] == "public" && args.count == 3 {
            print(key.publicKey.rawRepresentation.base64EncodedString())
        } else if args[1] == "sign" && args.count == 5 {
            let manifest = try Data(contentsOf: URL(fileURLWithPath: args[3]))
            guard manifest.count <= 16384 else { fail("Manifest too large.") }
            let signature = try key.signature(for: manifest)
            try signature.write(to: URL(fileURLWithPath: args[4]), options: [.withoutOverwriting])
        } else { fail("Wrong signing arguments.") }
    default: fail("Unknown command.")
    }
} catch { fail("Signing failed.") }
