#if os(iOS) || os(macOS)
import Foundation

 
 
 
 
 
enum ModulePauseBackoff {
    static let delays: [TimeInterval] = [60, 300, 1800]

    static func delay(afterStrike strike: Int) -> TimeInterval {
        delays[min(max(strike, 1), delays.count) - 1]
    }

     
    static func words(afterStrike strike: Int) -> String {
        "\(Int(delay(afterStrike: strike) / 60)) min"
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
final class ModuleScriptQuarantine: @unchecked Sendable {
     
     
     
    struct Entry: Codable, Equatable, Sendable {
        var sha256: String
        var scriptName: String
        var scriptPath: String
         
        var at: Date
        var timeoutSeconds: Double
         
        var reason: String
         
         
        var moduleID: String? = nil
        var moduleName: String? = nil
         
         
        var url: String? = nil
         
        var since: Date? = nil
         
         
        var strikes: Int = 1
         
        var retryAt: Date? = nil
         
         
         
        var waitsForTunnelStart: Bool = false

         
        var pausedSince: Date { since ?? at }

        init(sha256: String, scriptName: String, scriptPath: String, at: Date, timeoutSeconds: Double, reason: String,
             moduleID: String? = nil, moduleName: String? = nil, url: String? = nil, since: Date? = nil,
             strikes: Int = 1, retryAt: Date? = nil, waitsForTunnelStart: Bool = false) {
            self.sha256 = sha256
            self.scriptName = scriptName
            self.scriptPath = scriptPath
            self.at = at
            self.timeoutSeconds = timeoutSeconds
            self.reason = reason
            self.moduleID = moduleID
            self.moduleName = moduleName
            self.url = url
            self.since = since
            self.strikes = strikes
            self.retryAt = retryAt
            self.waitsForTunnelStart = waitsForTunnelStart
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            sha256 = try c.decode(String.self, forKey: .sha256)
            scriptName = try c.decode(String.self, forKey: .scriptName)
            scriptPath = try c.decode(String.self, forKey: .scriptPath)
            at = try c.decode(Date.self, forKey: .at)
            timeoutSeconds = try c.decode(Double.self, forKey: .timeoutSeconds)
            reason = try c.decode(String.self, forKey: .reason)
            moduleID = try c.decodeIfPresent(String.self, forKey: .moduleID)
            moduleName = try c.decodeIfPresent(String.self, forKey: .moduleName)
            url = try c.decodeIfPresent(String.self, forKey: .url)
            since = try c.decodeIfPresent(Date.self, forKey: .since)
            strikes = max(try c.decodeIfPresent(Int.self, forKey: .strikes) ?? 1, 1)
            retryAt = try c.decodeIfPresent(Date.self, forKey: .retryAt)
            waitsForTunnelStart = try c.decodeIfPresent(Bool.self, forKey: .waitsForTunnelStart) ?? false
        }
    }

    private struct Contents: Codable {
        var schemaVersion: Int
        var entries: [Entry]
    }

     
     
    static let fileName = #"module-scripts/quarantine.json"#
    static let currentSchemaVersion = 2

    let file: URL

    init(file: URL) {
        self.file = file
    }

    func entry(for sha256: String) -> Entry? {
        Self.read(file)[sha256.lowercased()]
    }

    var all: [Entry] {
        Self.read(file).values.sorted { $0.at < $1.at }
    }

     
    func add(_ entry: Entry, log: (String) -> Void) {
        var entries = Self.read(file)
        entries[entry.sha256.lowercased()] = entry
        write(entries, log: log, failure: #"the pause of \#(entry.scriptName)"#)
    }

     
     
     
    @discardableResult
    func remove(sha256: String, log: (String) -> Void,
                saying: (Entry) -> String = { #"[script] \#($0.scriptName) is no longer paused: it runs at its next run"# }) -> Entry? {
        var entries = Self.read(file)
        guard let removed = entries.removeValue(forKey: sha256.lowercased()) else { return nil }
        write(entries, log: log, failure: #"the end of \#(removed.scriptName)'s pause"#)
        log(saying(removed))
        return removed
    }

     
     
     
    @discardableResult
    func remove(moduleID: String, orBodies bodies: Set<String>, log: (String) -> Void) -> [Entry] {
        let bodies = Set(bodies.map { $0.lowercased() })
        var entries = Self.read(file)
        let removed = entries.values.filter { $0.moduleID == moduleID || bodies.contains($0.sha256.lowercased()) }
            .sorted { $0.at < $1.at }
        guard !removed.isEmpty else { return [] }
        for entry in removed { entries[entry.sha256.lowercased()] = nil }
        let module = removed.compactMap(\.moduleName).first.map { #"「\#($0)」"# } ?? moduleID
        write(entries, log: log, failure: #"the end of module \#(module)'s pauses"#)
        log(#"[script] module \#(module) changed: \#(removed.map(\.scriptName).joined(separator: ", ")) no longer paused"#)
        return removed
    }

     
     
     
    func markWaitingForThreads(_ sha256: String, log: (String) -> Void) {
        var entries = Self.read(file)
        let key = sha256.lowercased()
        guard let entry = entries[key], !entry.waitsForTunnelStart else { return }
        entries[key]?.waitsForTunnelStart = true
        write(entries, log: log, failure: #"the pause of \#(entry.scriptName)"#)
    }

     
     
    func threadsFreed(log: (String) -> Void) {
        var entries = Self.read(file)
        guard entries.values.contains(where: \.waitsForTunnelStart) else { return }
        for key in entries.keys { entries[key]?.waitsForTunnelStart = false }
        write(entries, log: log, failure: #"the scripts' pauses"#)
    }

     
     
     
     
    func tunnelStarted(userInitiated: Bool, log: (String) -> Void) {
        var entries = Self.read(file)
        guard !entries.isEmpty else { return }
        if userInitiated {
            let names = entries.values.sorted { $0.at < $1.at }.map(\.scriptName)
            write([:], log: log, failure: #"the end of the scripts' pauses"#)
            log(#"[script] Connect ends the pause of \#(names.count) script(s): \#(names.joined(separator: ", "))"#)
            return
        }
        let waiting = entries.values.filter(\.waitsForTunnelStart).count
        if waiting > 0 {
            for key in entries.keys { entries[key]?.waitsForTunnelStart = false }
            write(entries, log: log, failure: #"the scripts' pauses"#)
        }
        log(#"[script] the system started the tunnel: \#(entries.count) paused script(s) keep their retry times"#
            + (waiting > 0 ? #", \#(waiting) of them retried at their next run"# : ""))
    }

     
     
    private func write(_ entries: [String: Entry], log: (String) -> Void, failure what: String) {
        let contents = Contents(schemaVersion: Self.currentSchemaVersion, entries: entries.values.sorted { $0.at < $1.at })
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(contents).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            log(#"[script] \#(what) was not written: \#(error.localizedDescription)"#)
        }
    }

    private static func read(_ file: URL) -> [String: Entry] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        guard let data = try? Data(contentsOf: file),
              let contents = try? decoder.decode(Contents.self, from: data) else { return [:] }
        var entries: [String: Entry] = [:]
        for entry in contents.entries { entries[entry.sha256.lowercased()] = entry }
        return entries
    }
}
#endif
