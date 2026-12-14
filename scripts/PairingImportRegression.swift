import Foundation
import MinimuxerCommon

// Isolate all files and preferences from the user's real application.
// Only the app integration dependencies are stubbed; the production manager
// and the pinned Minimuxer parser are compiled unchanged.
private let fixtureRoot = FileManager.default.temporaryDirectory.appendingPathComponent("pairing-import-" + UUID().uuidString)
private let defaultsPrefix = "pairing-import-" + UUID().uuidString + "."

extension FileManager {
    var documentsDirectory: URL { fixtureRoot }
}

extension UserDefaults {
    var activePairingProtocol: PairingProtocol? {
        get { string(forKey: defaultsPrefix + "active").flatMap(PairingProtocol.init(rawValue:)) }
        set { set(newValue?.rawValue, forKey: defaultsPrefix + "active") }
    }
    var preferredPairingProtocol: PairingProtocol? {
        get { string(forKey: defaultsPrefix + "preferred").flatMap(PairingProtocol.init(rawValue:)) }
        set { set(newValue?.rawValue, forKey: defaultsPrefix + "preferred") }
    }
    var isPairingReset: Bool {
        get { bool(forKey: defaultsPrefix + "reset") }
        set { set(newValue, forKey: defaultsPrefix + "reset") }
    }
}

enum AppConstants {
    enum Pairing {
        static let supportedExtensions = ["mobiledevicepairing", "plist"]
        static let remotePairingFileName = "PairingFile_RemoteRP.plist"
        static let lockdownPairingFileName = "PairingFile_Lockdown.plist"
        static let legacyPairingFileName = "ALTPairingFile.mobiledevicepairing"
    }
}

func minimuxerPairingProtocol() -> PairingProtocol { .unknown }
func debugLog(_ message: String) {}

@main
struct PairingImportRegression {
    static func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        if try !condition() { fatalError(message) }
    }

    static func xml(_ values: [String: Any]) throws -> String {
        String(decoding: try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0), as: UTF8.self)
    }

    static func main() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: fixtureRoot, withIntermediateDirectories: false)
        defer {
            try? fm.removeItem(at: fixtureRoot)
            for key in ["active", "preferred", "reset"] {
                UserDefaults.standard.removeObject(forKey: defaultsPrefix + key)
            }
        }
        let manager = PairingFileManager.shared
        let fake = Data([1, 2, 3])
        let remote: [String: Any] = ["identifier": "synthetic-remote", "private_key": fake, "public_key": fake]
        let lockdown: [String: Any] = [
            "WiFiMACAddress": "synthetic", "SystemBUID": "synthetic", "RootPrivateKey": fake,
            "HostPrivateKey": fake, "HostID": "synthetic", "RootCertificate": fake, "UDID": "synthetic",
            "EscrowBag": fake, "HostCertificate": fake, "DeviceCertificate": fake
        ]
        let mixed = remote.merging(lockdown) { a, _ in a }
        let text = try xml(mixed)
        let input = fixtureRoot.appendingPathComponent("combined.plist")
        let bytes = Data(text.utf8)
        try bytes.write(to: input)
        do {
            _ = try manager.importPairingFile(from: input)
            fatalError("Mixed input must request a protocol without a preference")
        } catch PairingError.ambiguous(_) {}
        try check(!manager.hasPairingFile(for: .rppairing) && !manager.hasPairingFile(for: .lockdown), "Ambiguous import wrote files")
        let rp = try manager.importPairingFile(from: input, preferred: .rppairing)
        try check(rp.mode == .rppairing && manager.preferredProtocol == .rppairing, "Explicit remote import failed")
        try check(manager.persistedActiveProtocol == .rppairing && manager.hasPairingFile(), "Missing active preference")
        let storedRP = try String(contentsOf: manager.pairingFileURL(for: .rppairing), encoding: .utf8)
        try check(try PairingFileParser.parse(content: storedRP).mode == .rppairing, "Saved file is still ambiguous")
        try check(!storedRP.contains("HostPrivateKey"), "Saved remote file contains lockdown keys")
        try check(try manager.inspectPairingFile(from: input).file.mode == .rppairing, "Saved preference not respected")
        let ld = try manager.importPairingFile(from: input, preferred: .lockdown)
        try check(ld.mode == .lockdown, "Explicit lockdown import failed")
        try check(manager.preferredProtocol == .rppairing && manager.persistedActiveProtocol == .rppairing, "Importing a secondary file changed active preference")
        let storedLD = try String(contentsOf: manager.pairingFileURL(for: .lockdown), encoding: .utf8)
        try check(try PairingFileParser.parse(content: storedLD).mode == .lockdown, "Saved lockdown file is ambiguous")
        try check(!storedLD.contains("private_key"), "Saved lockdown file contains remote keys")
        try check(try Data(contentsOf: input) == bytes, "Original pairing file modified")
        do {
            _ = try manager.importPairingContent(try xml(lockdown), preferred: .rppairing)
            fatalError("Wrong explicit protocol accepted")
        } catch PairingError.incomplete(_, _) {}
        try check(try String(contentsOf: manager.pairingFileURL(for: .rppairing), encoding: .utf8) == storedRP, "Failed import replaced existing credentials")
        let binary = fixtureRoot.appendingPathComponent("binary.plist")
        try PropertyListSerialization.data(fromPropertyList: mixed, format: .binary, options: 0).write(to: binary)
        try check(try manager.inspectPairingFile(from: binary, preferred: .lockdown).file.mode == .lockdown, "Binary mixed import failed")
        try check(try manager.resolveImport(content: xml(lockdown)).mode == .lockdown, "Single-protocol detection failed")
        do {
            _ = try manager.importPairingContent("invalid", preferred: .rppairing)
            fatalError("Invalid input accepted")
        } catch PairingError.invalidPlist(_) {}
        print("PASS: mixed import ambiguity, explicit protocol selection, preference, separate files, original preserved, wrong protocol, invalid input, binary plist")
    }
}
