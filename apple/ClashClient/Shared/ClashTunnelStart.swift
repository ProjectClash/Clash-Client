import Foundation

 
 
 

enum ClashTunnelStart {
     
     
     
     
     
     
     
    static let userInitiatedStartOption = "clashUserInitiated"

     
     
    static let outcomeFileName = "clash-startup-outcome.json"

     
    static let stateFileName = "clash-start-state.json"

     
     
    static let stopFileName = "clash-provider-stop.json"

     
     
     
     
    static let startErrorDomain = "Clash.TunnelStart"

     
     
     
    enum StartErrorCode: Int {
        case serviceUnavailable = 0
         
        case coreRefused = 1
        case backedOff = 2
        case appGroupUnavailable = 3
        case configurationUnavailable = 4
        case physicalPathUnavailable = 5
    }
}

 
 
 
struct ClashStartupOutcomeRecord: Codable, Equatable {
    enum Outcome: String, Codable {
        case started
        case reloaded
        case recoveredFromLastKnownGood
        case refusedKeptRunning
        case refused
        case backedOff
         
        case unknown

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Outcome(rawValue: raw) ?? .unknown
        }
    }

    struct Revision: Codable, Equatable {
        let profileID: String
        let revision: String

         
         
        static let storeUnreadable = Revision(profileID: "", revision: "store-unreadable")
    }

    struct Quarantine: Codable, Equatable {
        let profileID: String
        let revision: String
        let message: String
        let at: Date
    }

    var schema = 1
    var at: Date?
    var operation: String?
    var outcome: Outcome
    var errorClass: String?
    var message: String?
    var requested: Revision?
    var running: Revision?
    var quarantined: Quarantine?
    var userInitiated: Bool?
    var backoffUntil: Date?

    init(at: Date, operation: String, outcome: Outcome, errorClass: String? = nil, message: String? = nil,
         requested: Revision? = nil, running: Revision? = nil, quarantined: Quarantine? = nil,
         userInitiated: Bool? = nil, backoffUntil: Date? = nil) {
        self.at = at
        self.operation = operation
        self.outcome = outcome
        self.errorClass = errorClass
        self.message = message
        self.requested = requested
        self.running = running
        self.quarantined = quarantined
        self.userInitiated = userInitiated
        self.backoffUntil = backoffUntil
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = (try? container.decodeIfPresent(Int.self, forKey: .schema)) ?? 1
        at = try? container.decodeIfPresent(Date.self, forKey: .at)
        operation = try? container.decodeIfPresent(String.self, forKey: .operation)
        outcome = (try? container.decodeIfPresent(Outcome.self, forKey: .outcome)) ?? .unknown
        errorClass = try? container.decodeIfPresent(String.self, forKey: .errorClass)
        message = try? container.decodeIfPresent(String.self, forKey: .message)
        requested = try? container.decodeIfPresent(Revision.self, forKey: .requested)
        running = try? container.decodeIfPresent(Revision.self, forKey: .running)
        quarantined = try? container.decodeIfPresent(Quarantine.self, forKey: .quarantined)
        userInitiated = try? container.decodeIfPresent(Bool.self, forKey: .userInitiated)
        backoffUntil = try? container.decodeIfPresent(Date.self, forKey: .backoffUntil)
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

     
    func write(in container: URL) throws {
        let data = try Self.encoder().encode(self)
        try data.write(to: container.appendingPathComponent(ClashTunnelStart.outcomeFileName), options: .atomic)
    }

    static func read(in container: URL) -> ClashStartupOutcomeRecord? {
        guard let data = try? Data(contentsOf: container.appendingPathComponent(ClashTunnelStart.outcomeFileName)) else {
            return nil
        }
        return try? decoder().decode(Self.self, from: data)
    }
}

 
 
 
 
 
 
 
 
 
 
 
struct ClashProviderStopRecord: Codable, Equatable {
     
     
    let reason: Int?
     
     
    let tunnelFailure: String?
    let at: Date

     
     
     
    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }

     
    func write(in container: URL) throws {
        let data = try Self.encoder().encode(self)
        try data.write(to: container.appendingPathComponent(ClashTunnelStart.stopFileName), options: .atomic)
    }

    static func read(in container: URL) -> ClashProviderStopRecord? {
        guard let data = try? Data(contentsOf: container.appendingPathComponent(ClashTunnelStart.stopFileName)) else {
            return nil
        }
        return try? decoder().decode(Self.self, from: data)
    }
}

 
 
 
 
 
 
 
enum ExpectedConfigurationGate {
    typealias Revision = ClashStartupOutcomeRecord.Revision

     
     
    static let capability = "select-expect-v1"

     
    static let requestKey = "expect"

     
    static func fields(_ expect: Revision) -> [String: Any] {
        [requestKey: ["profileID": expect.profileID, "revision": expect.revision]]
    }

     
    static func expect(in request: [String: Any]) -> Revision? {
        guard let named = request[requestKey] as? [String: Any],
              let profileID = named["profileID"] as? String,
              let revision = named["revision"] as? String else { return nil }
        return Revision(profileID: profileID, revision: revision)
    }

     
     
    static func admits(running: Revision?, expect: Revision) -> Bool {
        running == expect
    }

     
    static let made = Data(#"{"ok":true,"checked":true}"#.utf8)

     
     
    static func anotherRuns(_ running: Revision?) -> Data {
        encoded(["anotherRuns": running.map(spelled) ?? NSNull()])
    }

     
     
     
     
    static func whatRuns(stopped: Bool, settling: Bool, running: Revision?) -> Data {
        if stopped { return encoded(["stopped": true]) }
        guard !settling, let running else { return encoded(["settling": true]) }
        return encoded(["runs": spelled(running)])
    }

    private static func spelled(_ revision: Revision) -> [String: Any] {
        ["profileID": revision.profileID, "revision": revision.revision]
    }

    private static func encoded(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data(#"{"error":"?"}"#.utf8)
    }

    private static func object(_ data: Data?) -> [String: Any]? {
        data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    private static func revision(_ value: Any?) -> Revision? {
        guard let named = value as? [String: Any], let profileID = named["profileID"] as? String,
              let revision = named["revision"] as? String else { return nil }
        return Revision(profileID: profileID, revision: revision)
    }

     
    enum Answer: Equatable {
         
        case made
         
        case anotherRuns(Revision?)
         
        case madeUnchecked
         
        case refused(String)
         
        case none
    }

    static func answer(of data: Data?) -> Answer {
        guard let answer = object(data) else { return .none }
        if let runs = answer["anotherRuns"] { return .anotherRuns(revision(runs)) }
        if answer["checked"] as? Bool == true { return .made }
        if answer["ok"] as? Bool == true { return .madeUnchecked }
        if let error = answer["error"] as? String { return .refused(error) }
        return .none
    }

     
    enum Running: Equatable {
        case runs(Revision)
         
        case settling
         
        case stopped
         
        case notSaid

         
         
        static func read(before: Running, after: Running) -> Running {
            before == after ? after : .settling
        }
    }

    static func running(of data: Data?) -> Running {
        guard let answer = object(data) else { return .notSaid }
        if answer["stopped"] as? Bool == true { return .stopped }
        if answer["settling"] as? Bool == true { return .settling }
        return revision(answer["runs"]).map(Running.runs) ?? .notSaid
    }
}
