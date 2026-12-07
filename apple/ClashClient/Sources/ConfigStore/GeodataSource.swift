import CryptoKit
import Foundation

 
 
 
enum GeodataFileIdentity {
    static func of(_ url: URL) -> String? {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        let mtime = Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9
        return "\(url.path)|\(info.st_size)|\(mtime)|\(info.st_ino)"
    }
}

 
 
 
 
 
struct GeodataSourceRecord: Codable, Equatable, Sendable {
    var url: String
    var sha256: String
    var bytes: Int
    var writtenAt: Date
}

enum GeodataSource {
    static let defaultsKey = "geodata.source.records"

    static var appGroupDefaults: UserDefaults {
        UserDefaults(suiteName: ClashAppIdentifiers.defaultsSuite) ?? .standard
    }

    private static func all(_ defaults: UserDefaults) -> [String: GeodataSourceRecord] {
        defaults.data(forKey: defaultsKey)
            .flatMap { try? JSONDecoder().decode([String: GeodataSourceRecord].self, from: $0) } ?? [:]
    }

    private static func save(_ records: [String: GeodataSourceRecord], _ defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func record(_ record: GeodataSourceRecord, fileName: String, defaults: UserDefaults) {
        var records = all(defaults)
        records[fileName] = record
        save(records, defaults)
    }

    static func forget(fileName: String, defaults: UserDefaults) {
        var records = all(defaults)
        guard records.removeValue(forKey: fileName) != nil else { return }
        save(records, defaults)
    }

    static func load(fileName: String, defaults: UserDefaults) -> GeodataSourceRecord? {
        all(defaults)[fileName]
    }

    private static let digestLock = NSLock()
    nonisolated(unsafe) private static var digests: [String: String] = [:]

     
    private static func digest(of url: URL) -> String? {
        guard let identity = GeodataFileIdentity.of(url) else { return nil }
        digestLock.lock()
        if let known = digests[identity] { digestLock.unlock(); return known }
        digestLock.unlock()
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        let value = sha256(data)
        digestLock.lock(); digests[identity] = value; digestLock.unlock()
        return value
    }

    static func shownSource(fileName: String, homeDir: URL, shownURL: String, defaults: UserDefaults) -> String? {
        guard let kept = load(fileName: fileName, defaults: defaults), kept.url != shownURL else { return nil }
        let url = homeDir.appendingPathComponent(fileName)
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber,
              size.intValue == kept.bytes, digest(of: url) == kept.sha256
        else { return nil }
        return kept.url
    }

}

extension Notification.Name {
     
     
     
    static let clashGeodataWritten = Notification.Name("clash.geodata.written")
}

extension GeodataSource {
    static let writtenFileNameKey = "fileName"
}
