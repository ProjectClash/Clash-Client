import ClashClientUI
import Foundation

 
 
 
 
 
 
 
 
 
 
struct GeoSiteActivationRecord: Codable, Equatable, Sendable {
    var profileID: String
     
    var named: [String]
     
     
    var datIdentity: String
     
    var missing: [String]
}

enum GeoSiteCoverage {
    static let defaultsKey = "geosite.coverage.activation"

     
     
    enum Replacement: Equatable, Sendable {
         
        case reconnectToApply
         
        case reconnectWillBreak
    }

    struct Status: Equatable, Sendable {
         
        var missingInFile: [String] = []
         
         
         
        var missingForHome: [String] = []
        var replacement: Replacement?

        static let none = Status()
    }

     

     
     
     
     
     
    static func listName(_ raw: String) -> String? {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name.hasPrefix("!") { name.removeFirst() }
        if let at = name.firstIndex(of: "@") { name = String(name[..<at]) }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

     
     
     
     
    static func listNames(categoryLines: String) -> [String] {
        Array(Set(categoryLines.split(whereSeparator: \.isNewline).compactMap { listName(String($0)) })).sorted()
    }

     

    static func datIdentity(of url: URL) -> String? { GeodataFileIdentity.of(url) }

    private static let memoLock = NSLock()
    nonisolated(unsafe) private static var memo: (identity: String, lists: [String])?

     
     
    static func lists(at url: URL) -> [String] {
        guard let identity = datIdentity(of: url) else { return [] }
        memoLock.lock()
        if let memo, memo.identity == identity { memoLock.unlock(); return memo.lists }
        memoLock.unlock()
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        let lists = GeoCategoryParser.categories(from: data)
        memoLock.lock(); memo = (identity, lists); memoLock.unlock()
        return lists
    }

     

    static func activationRecord(profileID: String, categoryLines: String, datURL: URL) -> GeoSiteActivationRecord {
        let named = listNames(categoryLines: categoryLines)
        let held = Set(lists(at: datURL))
        return GeoSiteActivationRecord(
            profileID: profileID,
            named: named,
            datIdentity: datIdentity(of: datURL) ?? "",
            missing: named.filter { !held.contains($0) })
    }

    static func store(_ record: GeoSiteActivationRecord, defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    static func load(defaults: UserDefaults) -> GeoSiteActivationRecord? {
        defaults.data(forKey: defaultsKey).flatMap { try? JSONDecoder().decode(GeoSiteActivationRecord.self, from: $0) }
    }

     

     
     
     
     
    static func status(
        record: GeoSiteActivationRecord?,
        activeProfileID: String?,
        datIdentity: String?,
        lists: [String],
        tunnelRunning: Bool
    ) -> Status {
        guard let record, let activeProfileID, record.profileID == activeProfileID, !record.named.isEmpty else {
            return .none
        }
        let held = Set(lists)
        let missingNow = record.named.filter { !held.contains($0) }
        guard tunnelRunning, (datIdentity ?? "") != record.datIdentity else {
            return Status(missingInFile: missingNow, missingForHome: missingNow, replacement: nil)
        }
         
         
        let ranWithout = Set(record.missing)
        let replacement: Replacement?
        if missingNow.contains(where: { !ranWithout.contains($0) }) {
            replacement = .reconnectWillBreak
        } else if missingNow.count < record.missing.count {
            replacement = .reconnectToApply
        } else {
            replacement = nil
        }
        return Status(missingInFile: missingNow, missingForHome: record.missing, replacement: replacement)
    }

    static func current(
        activeProfileID: String?,
        tunnelRunning: Bool,
        homeDir: URL?,
        defaults: UserDefaults
    ) -> Status {
        guard let record = load(defaults: defaults), let homeDir else { return .none }
        let url = homeDir.appendingPathComponent(GeoResource.geosite.fileName)
        return status(record: record, activeProfileID: activeProfileID, datIdentity: datIdentity(of: url),
                      lists: lists(at: url), tunnelRunning: tunnelRunning)
    }

     
     
    static func activationWarning(_ record: GeoSiteActivationRecord, datBytes: Int) -> String? {
        guard !record.missing.isEmpty else { return nil }
        return "geosite: \(record.missing.count) named categories are not in GeoSite.dat and match nothing: "
            + record.missing.joined(separator: ", ") + " (GeoSite.dat \(datBytes) B)"
    }

     

     
     
    static let namesInTheSentence = 8

     
     
    static func cardLine(missing: [String], refusesStart: Bool, separator: String,
                         replacement: Replacement? = nil) -> ClashDisplayText? {
        guard !missing.isEmpty else { return nil }
         
         
        if replacement == .reconnectWillBreak {
            if missing.count == 1 {
                return .format("1 category the current configuration uses isn't in this file: %@.", [missing[0]])
            }
            if missing.count <= namesInTheSentence {
                return .format("%@ categories the current configuration uses aren't in this file: %@.",
                               [String(missing.count), missing.joined(separator: separator)])
            }
            return .format("%@ categories the current configuration uses aren't in this file, including %@.",
                           [String(missing.count), missing.prefix(namesInTheSentence).joined(separator: separator)])
        }
        if missing.count == 1 {
            return .format(refusesStart
                ? "1 category the current configuration uses isn't in this file: %@. This configuration can't connect."
                : "1 category the current configuration uses isn't in this file: %@. Its rules aren't in effect.",
                           [missing[0]])
        }
        let count = String(missing.count)
        if missing.count <= namesInTheSentence {
            return .format(refusesStart
                ? "%@ categories the current configuration uses aren't in this file: %@. This configuration can't connect."
                : "%@ categories the current configuration uses aren't in this file: %@. Their rules aren't in effect.",
                           [count, missing.joined(separator: separator)])
        }
        return .format(refusesStart
            ? "%@ categories the current configuration uses aren't in this file, including %@. This configuration can't connect."
            : "%@ categories the current configuration uses aren't in this file, including %@. Their rules aren't in effect.",
                       [count, missing.prefix(namesInTheSentence).joined(separator: separator)])
    }

    static func allCategoriesTitle(_ count: Int) -> ClashDisplayText {
        .format("All %@ categories", [String(count)])
    }

     
     
    static func replacementLine(_ replacement: Replacement?, refusesStart: Bool = false) -> ClashDisplayText? {
        switch replacement {
        case .reconnectToApply: .copy("GeoSite was replaced. It takes effect after you reconnect.")
        case .reconnectWillBreak where refusesStart:
            .copy("GeoSite was replaced. After you reconnect, this configuration won't connect.")
        case .reconnectWillBreak: .copy("GeoSite was replaced. After you reconnect, these rules will stop working.")
        case nil: nil
        }
    }
}

extension GeoSiteCoverage {
     
     
     
    struct Inputs: Equatable, Sendable {
        var profileID: String?
        var running: Bool
        var datIdentity: String?
        var record: Data?
    }

    static func inputs(profileID: String?, running: Bool, homeDir: URL?, defaults: UserDefaults) -> Inputs {
        Inputs(profileID: profileID, running: running,
               datIdentity: homeDir.flatMap { datIdentity(of: $0.appendingPathComponent(GeoResource.geosite.fileName)) },
               record: defaults.data(forKey: defaultsKey))
    }
}

 
 
@MainActor
final class GeoSiteCoverageReads<Value: Sendable> {
    private var latest = 0

     
    nonisolated init() {}

     
     
    @discardableResult
    func start(_ read: @escaping @Sendable () async -> Value,
               apply: @escaping @MainActor (Value) -> Void) -> Task<Void, Never> {
        latest += 1
        let ticket = latest
        return Task { @MainActor in
            let value = await Task.detached(priority: .utility, operation: read).value
            guard ticket == self.latest else { return }
            apply(value)
        }
    }
}

extension GeodataSource {
    static func sourceLine(_ url: String) -> ClashDisplayText {
        .format("This file came from %@", [url])
    }
}
