import Foundation
import NetworkExtension
import ClashClientUI

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
enum MacVPNDisconnectErrorPresentation {
    struct Verdict: Equatable {
        let message: String
        let offersVPNProfileReset: Bool
         
         
        var refusal: CoreStartRefusal? = nil
    }

    static let extensionDidNotStartMessage =
        "Couldn’t connect. Try again. If it still doesn’t work, quit and reopen Clash."
    static let extensionDisabledMessage =
        "Clash’s VPN is turned off. In System Settings, go to General > Login Items & Extensions, turn it on, then try again."
    static let configurationNotFoundMessage =
        "VPN profile not found. Click to reinstall it."
    static let genericStartFailureMessage =
        "Couldn’t connect. Try again."

     
     
     
     
     
     
    static func verdict(for error: NSError?, status: NEVPNStatus, record: StartupOutcomeRecord? = nil,
                        issuedAt: Date? = nil) -> Verdict {
        if status == .invalid {
            return Verdict(message: configurationNotFoundMessage, offersVPNProfileReset: true)
        }
        guard let error else {
            return Verdict(message: genericStartFailureMessage, offersVPNProfileReset: false)
        }
        if let refusal = CoreStartRefusal.from(error: error, record: record, issuedAt: issuedAt) {
            return Verdict(message: refusal.message, offersVPNProfileReset: false, refusal: refusal)
        }
        if error.domain == ClashTunnelStart.startErrorDomain {
            return Verdict(message: genericStartFailureMessage, offersVPNProfileReset: false)
        }
        if error.domain == NEVPNConnectionErrorDomain {
            switch NEVPNConnectionError(rawValue: error.code) {
            case .pluginFailed:
                return Verdict(message: extensionDidNotStartMessage, offersVPNProfileReset: false)
            case .pluginDisabled:
                return Verdict(message: extensionDisabledMessage, offersVPNProfileReset: false)
            case .configurationNotFound:
                return Verdict(message: configurationNotFoundMessage, offersVPNProfileReset: true)
            default:
                break
            }
        } else if error.domain == NEVPNErrorDomain,
                  NEVPNError.Code(rawValue: error.code) == .configurationInvalid {
            return Verdict(message: configurationNotFoundMessage, offersVPNProfileReset: true)
        }
        let sentence = error.localizedDescription
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Verdict(
            message: sentence.isEmpty ? genericStartFailureMessage : sentence,
            offersVPNProfileReset: false)
    }
}

 
 
 
final class MacVPNDisconnectErrorFetchGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<NSError?, Never>?

    init(_ continuation: CheckedContinuation<NSError?, Never>) {
        self.continuation = continuation
    }

    func resolve(_ error: NSError?) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: error)
    }
}

 
 
 
 
 
 
enum MacHomeStartError {
    struct Line: Equatable {
        let message: String
        let subject: String?
         
         
        var unrequested: ClashHomeUnrequestedStop? = nil
    }

     
     
     
     
     
     
    static func line(lastError: String, refusal: CoreStartRefusal?, selected: String?,
                     paused: CoreStartRefusal? = nil, unrequestedStop: MacUnrequestedStop? = nil) -> Line {
         
        if let paused = pausedRefusalSaid(lastError: lastError, selected: selected, paused: paused) {
            return Line(message: paused.message, subject: paused.words)
        }
         
         
         
         
        if let stopped = unrequestedStop?.line { return stopped }
        return liveLine(lastError: lastError, refusal: refusal, selected: selected, paused: paused)
    }

    private static func liveLine(lastError: String, refusal: CoreStartRefusal?, selected: String?,
                                 paused: CoreStartRefusal?) -> Line {
        if let paused = pausedRefusalSaid(lastError: lastError, selected: selected, paused: paused) {
            return Line(message: paused.message, subject: paused.words)
        }
        guard let refusal else { return Line(message: lastError, subject: nil) }
        guard refusal.isAbout(selected: selected) else { return Line(message: "", subject: nil) }
        return Line(message: lastError, subject: refusal.words)
    }

     
     
    static func reasonSheetSaysADrop(words: String?, lastError: String, refusal: CoreStartRefusal?, selected: String?,
                                     paused: CoreStartRefusal?, unrequestedStop: MacUnrequestedStop?) -> Bool {
        guard let words, let drop = unrequestedStop?.line, drop.subject == words else { return false }
        return line(lastError: lastError, refusal: refusal, selected: selected,
                    paused: paused, unrequestedStop: unrequestedStop) == drop
    }

     
     
     
     
     
     
     
    static func revisionForThePauseNote(words: String?, lastError: String, refusal: CoreStartRefusal?,
                                        selected: String?, paused: CoreStartRefusal?) -> StartupOutcomeRecord.Revision? {
        let said = pausedRefusalSaid(lastError: lastError, selected: selected, paused: paused)
            ?? refusal.flatMap { $0.isAbout(selected: selected) ? $0 : nil }
        guard let said, let words, said.words == words else { return nil }
        return said.requested
    }

     
    private static func pausedRefusalSaid(lastError: String, selected: String?,
                                          paused: CoreStartRefusal?) -> CoreStartRefusal? {
        guard lastError.isEmpty || lastError == MacVPNDisconnectErrorPresentation.genericStartFailureMessage,
              let paused, paused.isAbout(selected: selected)
        else { return nil }
        return paused
    }
}

 
 
 
 
struct MacUnrequestedStop: Codable, Equatable {
    enum Kind: String, Codable, Equatable {
         
        case anotherVPN
         
         
        case turnedOff
         
        case configurationRemoved
         
        case sleep
         
        case noNetwork
         
         
        case connectionFailed
         
        case unexpected
         
        case disconnected
    }

    let kind: Kind
     
     
    let words: String?
     
    let seenDownAt: Date

     
     
     
     
     
     
     
     
    static func judge(run: VPNUnrequestedStopLog.Run, seenDownAt: Date,
                      record: ClashProviderStopRecord?, error: NSError?) -> MacUnrequestedStop {
        if let record, isOfThisRun(record.at, run: run, seenDownAt: seenDownAt) {
            if let failure = record.tunnelFailure, !failure.isEmpty {
                return MacUnrequestedStop(kind: .connectionFailed, words: failure, seenDownAt: seenDownAt)
            }
            if let raw = record.reason, let reason = NEProviderStopReason(rawValue: raw) {
                let kind = kind(for: reason)
                return MacUnrequestedStop(kind: kind, words: kind == .connectionFailed ? sentence(error) : nil,
                                          seenDownAt: seenDownAt)
            }
        }
        if UnrequestedStopAccount.providerWentAway(error) {
            return MacUnrequestedStop(kind: .unexpected, words: nil, seenDownAt: seenDownAt)
        }
        return MacUnrequestedStop(kind: .disconnected, words: nil, seenDownAt: seenDownAt)
    }

     
    static func kind(for reason: NEProviderStopReason) -> Kind {
        switch reason {
        case .superceded: return .anotherVPN
         
         
         
         
        case .userInitiated, .providerDisabled, .configurationDisabled: return .turnedOff
        case .configurationRemoved: return .configurationRemoved
        case .sleep: return .sleep
        case .noNetworkAvailable, .unrecoverableNetworkChange: return .noNetwork
        case .providerFailed, .connectionFailed: return .connectionFailed
        default: return .disconnected
        }
    }

     
     
     
     
     
    static func isOfThisRun(_ at: Date, run: VPNUnrequestedStopLog.Run, seenDownAt: Date) -> Bool {
        let since = (run.connectedSince ?? run.lastSeenUp).timeIntervalSince1970
        return at.timeIntervalSince1970 >= since
            && at.timeIntervalSince1970 - seenDownAt.timeIntervalSince1970 <= recordLatenessAllowed
    }

     
     
     
    static let recordLatenessAllowed: TimeInterval = 5

     
    private static func sentence(_ error: NSError?) -> String? {
        let words = error?.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return words?.isEmpty == false ? words : nil
    }

    static let anotherVPNMessage = "Disconnected: another VPN took over the network"
     
    static let turnedOffMessage = "Disconnected: turned off in macOS"
    static let sleepMessage = "Disconnected: the Mac went to sleep"
    static let noNetworkMessage = "Disconnected: no network available"
    static let connectionFailedMessage = "Disconnected: the connection failed"
    static let unexpectedMessage = "Disconnected: the connection stopped unexpectedly"
     
    static let disconnectedMessage = "Disconnected, with no reason given"

     
     
     
    private var message: String? {
        switch kind {
        case .anotherVPN: return Self.anotherVPNMessage
        case .turnedOff: return Self.turnedOffMessage
        case .configurationRemoved: return nil
        case .sleep: return Self.sleepMessage
        case .noNetwork: return Self.noNetworkMessage
        case .connectionFailed: return Self.connectionFailedMessage
        case .unexpected: return Self.unexpectedMessage
        case .disconnected: return Self.disconnectedMessage
        }
    }

     
     
     
    var homeStop: ClashHomeUnrequestedStop? {
        kind == .connectionFailed && words?.isEmpty == false ? nil : .unexplained
    }

     
    var line: MacHomeStartError.Line? {
        message.map { MacHomeStartError.Line(message: $0, subject: homeStop == nil ? words : nil, unrequested: homeStop) }
    }
}
