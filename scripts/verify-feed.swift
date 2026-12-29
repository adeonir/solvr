import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 4 else {
    fail("usage: swift scripts/verify-feed.swift <Solvr.app> <zip> <appcast.xml>")
}

let appURL = URL(fileURLWithPath: CommandLine.arguments[1])
let zipURL = URL(fileURLWithPath: CommandLine.arguments[2])
let feedURL = URL(fileURLWithPath: CommandLine.arguments[3])

guard FileManager.default.fileExists(atPath: feedURL.path) else {
    fail("the release has no feed: \(feedURL.lastPathComponent) is missing")
}

guard FileManager.default.fileExists(atPath: zipURL.path) else {
    fail("the zip \(zipURL.lastPathComponent) is missing")
}

let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
guard FileManager.default.fileExists(atPath: infoURL.path) else {
    fail("the app has no Info.plist at \(infoURL.path)")
}

let publicKeyData: Data
do {
    let infoData = try Data(contentsOf: infoURL)
    guard let plist = try PropertyListSerialization.propertyList(from: infoData, options: [], format: nil) as? [String: Any] else {
        fail("the app Info.plist is not a dictionary")
    }
    guard let publicKeyString = plist["SUPublicEDKey"] as? String,
          let decodedKey = Data(base64Encoded: publicKeyString),
          decodedKey.count == 32
    else {
        fail("the app has no 32-byte base64 SUPublicEDKey")
    }
    publicKeyData = decodedKey
} catch {
    fail("could not read \(infoURL.path): \(error)")
}

let publicKey: Curve25519.Signing.PublicKey
do {
    publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
} catch {
    fail("the app's SUPublicEDKey is not a valid Ed25519 public key")
}

final class FeedParser: NSObject, XMLParserDelegate {
    let zipName: String
    var foundEnclosure = false
    var signature: String?

    init(zipName: String) {
        self.zipName = zipName
    }

    func parser(
        _: XMLParser,
        didStartElement elementName: String,
        namespaceURI _: String?,
        qualifiedName _: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        guard elementName == "enclosure" else { return }
        let urlString = attributeDict["url"] ?? ""
        let name = URL(string: urlString)?.lastPathComponent ?? urlString
        guard name == zipName else { return }
        foundEnclosure = true
        signature = attributeDict.first { $0.key == "sparkle:edSignature" || $0.key.hasSuffix(":edSignature") }?.value
    }
}

guard let parser = XMLParser(contentsOf: feedURL) else {
    fail("could not read the feed \(feedURL.path)")
}

let feedParser = FeedParser(zipName: zipURL.lastPathComponent)
parser.delegate = feedParser
guard parser.parse() else {
    fail("the feed is not valid XML: \(parser.parserError?.localizedDescription ?? "unknown error")")
}

guard feedParser.foundEnclosure, let signatureString = feedParser.signature, !signatureString.isEmpty else {
    fail("the feed has no signature for \(zipURL.lastPathComponent)")
}

guard let signatureData = Data(base64Encoded: signatureString), signatureData.count == 64 else {
    fail("the feed signature for \(zipURL.lastPathComponent) is not a 64-byte base64 EdDSA signature")
}

let zipData: Data
do {
    zipData = try Data(contentsOf: zipURL, options: .mappedIfSafe)
} catch {
    fail("could not read the zip \(zipURL.path): \(error)")
}

guard publicKey.isValidSignature(signatureData, for: zipData) else {
    fail("the feed signature for \(zipURL.lastPathComponent) does not match the public key inside the app")
}

print("The feed signature for \(zipURL.lastPathComponent) matches the public key inside the app.")
