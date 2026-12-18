#if os(tvOS)
import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
struct ClashTVPickRecord: Codable, Equatable, Sendable {
    static let defaultsKey = "clash.tv.selections"
     
    static let byteLimit = 48 * 1024
    static let nameLimit = 256
    static let groupLimit = 256

    struct Entry: Codable, Equatable, Sendable {
         
        var member: String?
         
        var pending: Bool
    }

    private(set) var profiles: [String: [String: Entry]]
     
    private(set) var order: [String]

    init(profiles: [String: [String: Entry]] = [:], order: [String] = []) {
        self.profiles = profiles
        self.order = order
    }

    func entries(for profileID: String) -> [String: Entry] {
        profiles[profileID] ?? [:]
    }

     
    func picks(for profileID: String) -> [String: String] {
        entries(for: profileID).compactMapValues(\.member)
    }

    mutating func record(_ member: String, in group: String, profile: String, pending: Bool) {
        guard !member.isEmpty, member.utf8.count <= Self.nameLimit else { return }
        put(Entry(member: member, pending: pending), in: group, profile: profile)
    }

     
    mutating func release(group: String, profile: String) {
        put(Entry(member: nil, pending: true), in: group, profile: profile)
    }

    mutating func forget(group: String, profile: String) {
        profiles[profile]?[group] = nil
        if profiles[profile]?.isEmpty == true { drop(profile) }
    }

     
    mutating func keep(only profileIDs: Set<String>) {
        for profile in profiles.keys where !profileIDs.contains(profile) { drop(profile) }
    }

    private mutating func put(_ entry: Entry, in group: String, profile: String) {
        guard !profile.isEmpty, !group.isEmpty, profile.utf8.count <= Self.nameLimit,
              group.utf8.count <= Self.nameLimit else { return }
        var entries = profiles[profile] ?? [:]
        guard entries[group] != nil || entries.count < Self.groupLimit else { return }
        entries[group] = entry
        profiles[profile] = entries
        order.removeAll { $0 == profile }
        order.append(profile)
        while bytes > Self.byteLimit, let oldest = order.first, oldest != profile { drop(oldest) }
    }

    private mutating func drop(_ profile: String) {
        profiles[profile] = nil
        order.removeAll { $0 == profile }
    }

     
    private var bytes: Int {
        profiles.reduce(0) { total, profile in
            total + profile.key.utf8.count * 2 + 16 + profile.value.reduce(0) {
                $0 + $1.key.utf8.count + ($1.value.member?.utf8.count ?? 4) + 40
            }
        }
    }

     

    enum ReadOutcome: Equatable {
        case absent
        case unreadable
        case read(ClashTVPickRecord)
    }

    static func read(from defaults: UserDefaults?) -> ReadOutcome {
        guard let defaults, let data = defaults.data(forKey: defaultsKey) else { return .absent }
        guard let record = try? JSONDecoder().decode(ClashTVPickRecord.self, from: data) else { return .unreadable }
        return .read(record)
    }

     
    static func load(from defaults: UserDefaults?) -> ClashTVPickRecord {
        if case .read(let record) = read(from: defaults) { return record }
        return ClashTVPickRecord()
    }

    func write(to defaults: UserDefaults?) {
        guard let defaults else { return }
        if profiles.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

     

     
    struct Held: Equatable, Sendable {
        let type: String
        let now: String?
        let fixed: String?
         
         
        var first: String?

        init(type: String, now: String?, fixed: String?, first: String? = nil) {
            self.type = type
            self.now = now
            self.fixed = fixed
            self.first = first
        }

        var kind: String { type.lowercased() }

         
         
         
         
        func holds(_ entry: Entry) -> Bool {
            switch kind {
            case "selector":
                guard let member = entry.member else { return true }
                return now == member && first != nil && first != member
            case "urltest", "fallback":
                if let member = entry.member { return fixed == member }
                return fixed == nil || fixed == ""
            default: return false
            }
        }
    }

     
     
     
    mutating func settle(profile: String, held: [String: Held]) -> Bool {
        guard var entries = profiles[profile] else { return false }
        var changed = false
        for (group, entry) in entries where entry.pending {
            guard let state = held[group], state.holds(entry) else { continue }
            entries[group] = entry.member == nil ? nil : Entry(member: entry.member, pending: false)
            changed = true
        }
        guard changed else { return false }
        if entries.isEmpty { drop(profile) } else { profiles[profile] = entries }
        return true
    }

    static func held(fromSummaryJSON summaryJSON: String) -> [String: Held]? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(summaryJSON.utf8)) as? [String: Any],
              let groups = object["groups"] as? [String: Any] else { return nil }
        var held: [String: Held] = [:]
        for (name, value) in groups {
            guard let entry = value as? [String: Any] else { continue }
            held[name] = Held(type: entry["type"] as? String ?? "", now: entry["now"] as? String,
                              fixed: entry["fixed"] as? String)
        }
        return held
    }

     
     
     
     
    static func storesSelections(in yaml: String) -> Bool {
        var inProfile = false
        var first = true
        for raw in yaml.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            if first, trimmed.hasPrefix("{") { return !Self.saysOff(yaml) }
            first = false
            let indented = line.first == " " || line.first == "\t"
            if !indented {
                inProfile = false
                guard let key = line.range(of: #"^["']?profile["']?\s*:"#, options: .regularExpression) else { continue }
                let rest = line[key.upperBound...].trimmingCharacters(in: .whitespaces)
                if rest.hasPrefix("{") { return !Self.saysOff(rest) }
                inProfile = true
                continue
            }
            if inProfile, trimmed.range(of: #"^["']?store-selected["']?\s*:"#, options: .regularExpression) != nil {
                return !Self.saysOff(trimmed)
            }
        }
        return true
    }

    private static func saysOff(_ text: String) -> Bool {
        text.range(of: #"["']?store-selected["']?\s*:\s*["']?(false|no|off)\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

     

     
     
     
     
     
     
     
     
     
     
     
     
     
     
    struct Marks: Codable, Equatable, Sendable {
        static let defaultsKey = "clash.tv.selections.restored.per-configuration"
         
        static let defaultsKeyBeforePerConfigurationPicks = "clash.tv.selections.restored"

        private(set) var byProfile: [String: String]

        init(byProfile: [String: String] = [:]) {
            self.byProfile = byProfile
        }

         
         
        mutating func begin(profile: String, cacheGone: Bool, storesSelections: Bool, cache: String?) -> Bool {
            let everything = cacheGone || !storesSelections || cache == nil || byProfile[profile] != cache
            byProfile = everything ? [:] : byProfile.filter { $0.key == profile }
            return everything
        }

         
        mutating func sentEverything(profile: String, cache: String?) {
            byProfile = cache.map { [profile: $0] } ?? [:]
        }

         
        mutating func forgetAll() {
            byProfile = [:]
        }

         
        mutating func keep(only profileIDs: Set<String>) {
            byProfile = byProfile.filter { profileIDs.contains($0.key) }
        }

         
        static func load(from defaults: UserDefaults?) -> Marks {
            guard let data = defaults?.data(forKey: defaultsKey),
                  let marks = try? JSONDecoder().decode(Marks.self, from: data) else { return Marks() }
            return marks
        }

        func write(to defaults: UserDefaults?) {
            guard let defaults else { return }
            defaults.removeObject(forKey: Self.defaultsKeyBeforePerConfigurationPicks)
            if byProfile.isEmpty {
                defaults.removeObject(forKey: Self.defaultsKey)
            } else if let data = try? JSONEncoder().encode(self) {
                defaults.set(data, forKey: Self.defaultsKey)
            }
        }
    }

     
     
    static func cacheGeneration(at path: String) -> String? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let created = attributes[.creationDate] as? Date else { return nil }
        let number = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        return "\(Int64((created.timeIntervalSince1970 * 1_000_000).rounded()))-\(number)"
    }

     

    struct Action: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
             
            case select
             
             
             
            case selectOutsideLock
             
            case unfix
        }
        let group: String
        let member: String?
        let kind: Kind
    }

    struct Skip: Equatable, Sendable {
        let group: String
        let member: String?
        let why: String
    }

    struct Restore: Equatable, Sendable {
        var send: [Action] = []
        var held: [String] = []
        var skipped: [Skip] = []
        var summaryUnreadable = false
    }

     
     
     
    static func restore(_ entries: [String: Entry], summaryJSON: String, everything: Bool) -> Restore {
        var plan = Restore()
        let wanted = entries.filter { everything || $0.value.pending }
        guard !wanted.isEmpty else { return plan }
        guard let groups = held(fromSummaryJSON: summaryJSON) else {
            plan.skipped = wanted.keys.sorted().map { Skip(group: $0, member: wanted[$0]?.member, why: "summary unreadable") }
            plan.summaryUnreadable = true
            return plan
        }
        for group in wanted.keys.sorted() {
            guard let entry = wanted[group] else { continue }
            guard let state = groups[group] else {
                plan.skipped.append(Skip(group: group, member: entry.member, why: "group gone"))
                continue
            }
            let kind: Action.Kind
            switch state.kind {
            case "selector": kind = .select
            case "urltest": kind = entry.member == nil ? .unfix : .select
            case "fallback": kind = entry.member == nil ? .unfix : .selectOutsideLock
            default:
                plan.skipped.append(Skip(group: group, member: entry.member, why: "takes no choice (\(state.kind))"))
                continue
            }
            if state.holds(entry) { plan.held.append(group) } else { plan.send.append(Action(group: group, member: entry.member, kind: kind)) }
        }
        return plan
    }

     

    enum SendOutcome: Equatable, Sendable {
        case taken
        case refused(String)
         
        case changed
         
         
        case notRunning
    }

    struct RunReport: Equatable, Sendable {
        var sent: [Action] = []
        var held: [String] = []
        var skipped: [Skip] = []
         
         
        var retry: [Action] = []
        var stopped = false
        var summaryUnreadable = false

         
        var ranThrough: Bool { !stopped && !summaryUnreadable }
    }

     
     
     
    static func correction(for action: Action, now entry: Entry?) -> Action? {
        guard action.kind == .selectOutsideLock else { return nil }
        if let entry, entry.member == action.member { return nil }
        guard let member = entry?.member else { return Action(group: action.group, member: nil, kind: .unfix) }
        return Action(group: action.group, member: member, kind: .selectOutsideLock)
    }

     
     
     
    static func correction(for action: Action, in record: ReadOutcome, profile: String) -> Action? {
        switch record {
        case .unreadable: return nil
        case .absent: return correction(for: action, now: nil)
        case .read(let read): return correction(for: action, now: read.entries(for: profile)[action.group])
        }
    }

     
     
     
    struct Core {
        let notRunning: String
        let select: (_ group: String, _ member: String?) -> NSError?
        let unfix: (_ group: String) -> NSError?

        func send(_ action: Action) -> NSError? {
            action.kind == .unfix ? unfix(action.group) : select(action.group, action.member)
        }

         
        func saysNotRunning(_ error: NSError) -> Bool {
            !notRunning.isEmpty && error.localizedDescription.hasPrefix(notRunning)
        }
    }

     
     
     
     
     
     
     
     
    static func send(_ action: Action, under lock: NSLocking, runs: () -> Bool, stillRecorded: (Action) -> Bool,
                     recordNow: () -> ReadOutcome, profile: String, core: Core,
                     log: (_ line: String, _ warning: Bool) -> Void) -> SendOutcome {
        var error: NSError?
        switch action.kind {
        case .select, .unfix:
            lock.lock()
            defer { lock.unlock() }
            guard runs() else { return .notRunning }
            guard stillRecorded(action) else { return .changed }
            error = core.send(action)
        case .selectOutsideLock:
            lock.lock()
            let ready = runs(), unchanged = stillRecorded(action)
            lock.unlock()
            guard ready else { return .notRunning }
            guard unchanged else { return .changed }
            error = core.send(action)
            if let error, core.saysNotRunning(error) { return .notRunning }
             
             
             
             
             
            lock.lock()
            let after = runs()
            let correction = Self.correction(for: action, in: recordNow(), profile: profile)
            lock.unlock()
            guard after else {
                if let correction {
                    log("tv pick's newer word not sent as the configuration changed group=\(correction.group) "
                            + "member=\(correction.member ?? "(release)")", true)
                }
                return .notRunning
            }
            if let correction {
                let again = core.send(correction)
                if let again, core.saysNotRunning(again) { return .notRunning }
                log("tv pick gave way to a newer one group=\(correction.group) member=\(correction.member ?? "(release)")"
                        + (again.map { " error=\($0.localizedDescription)" } ?? ""), false)
                return .changed
            }
        }
        guard let error else { return .taken }
        return core.saysNotRunning(error) ? .notRunning : .refused(error.localizedDescription)
    }

     
     
    static func run(_ entries: [String: Entry], summaryJSON: String, everything: Bool,
                    send: (Action) -> SendOutcome) -> RunReport {
        let plan = restore(entries, summaryJSON: summaryJSON, everything: everything)
        var report = RunReport(held: plan.held, skipped: plan.skipped, summaryUnreadable: plan.summaryUnreadable)
        for action in plan.send {
            switch send(action) {
            case .taken:
                report.sent.append(action)
            case .changed:
                report.skipped.append(Skip(group: action.group, member: action.member, why: "changed in the App"))
            case .refused(let message):
                 
                 
                if message.hasPrefix("clash: select ") {
                    report.retry.append(action)
                } else {
                    report.skipped.append(Skip(group: action.group, member: action.member, why: message))
                }
            case .notRunning:
                report.stopped = true
                return report
            }
        }
        return report
    }
}
#endif
