import Foundation

public enum ClashHomeTrafficScope: String, Codable, Equatable, Sendable {
    case proxiedOnly
    case allTraffic
}

public struct ClashHomeDomainSnapshot: Codable, Equatable, Sendable {
    public let count: Int?
     
     
     
    public let countUnit: String?
    public let breakdown: String?
    public let names: [String]
     
     
     
     
     
     
    public let ruleScheme: ClashHomeRuleScheme?

    public init(
        count: Int? = nil,
        countUnit: String? = nil,
        breakdown: String? = nil,
        names: [String] = [],
        ruleScheme: ClashHomeRuleScheme? = nil
    ) {
        self.count = count.map { max(0, $0) }
        self.countUnit = countUnit.map { String($0.prefix(64)) }
        self.breakdown = breakdown.map { String($0.prefix(256)) }
        self.names = names.prefix(12).map { String($0.prefix(128)) }
         
        self.ruleScheme = ruleScheme.map {
            ClashHomeRuleScheme(name: $0.name.bounded(to: 128), schemeRules: $0.schemeRules, customRules: $0.customRules,
                                total: $0.total)
        }
    }

    public static let empty = ClashHomeDomainSnapshot()
}

public struct ClashHomeEgressSnapshot: Codable, Equatable, Sendable {
    public let address: String?
    public let flag: String
    public let detail: String
    public let canRefresh: Bool
    public let isChecking: Bool
     
     
     
    public let opensRoutes: Bool

    public init(
        address: String? = nil,
        flag: String = "",
        detail: String = "",
        canRefresh: Bool = false,
        isChecking: Bool = false,
        opensRoutes: Bool = false
    ) {
        self.address = address.map { String($0.prefix(128)) }
        self.flag = String(flag.prefix(16))
        self.detail = String(detail.prefix(256))
        self.canRefresh = canRefresh
        self.isChecking = isChecking
        self.opensRoutes = opensRoutes
    }

    public static let unavailable = ClashHomeEgressSnapshot()
}

public enum ClashHomeRecoveryMode: String, Codable, Equatable, Sendable {
    case none
    case direct
}

public enum ClashHomeConnectionPhase:
    String,
    CaseIterable,
    Codable,
    Equatable,
    Sendable
{
    case noProfile
    case ready
    case connecting
    case connected
    case switching
    case recoverableError
    case directRecovery
}

public enum ClashHomePrimaryAction: String, Codable, Equatable, Sendable {
    case openProfiles
    case connect
    case cancel
    case disconnect
    case retry
    case retryProxy
    case none
}

public struct ClashHomeConnectionIssue:
    Codable,
    Equatable,
    Identifiable,
    Sendable
{
     
     
     
     
     
     
     
     
    public enum Kind: String, Codable, Equatable, Sendable {
        case connectionFailure
         
         
        case startupStopped
         
         
         
         
         
         
        case providerNotLaunched
         
         
         
         
         
         
         
         
         
         
        case configurationNotFound
         
         
         
         
         
        case runningPreviousRevision
         
         
         
         
         
         
        case stoppedByOnDemandRule
         
         
         
         
        case globalOnDirect
         
         
         
         
        case stoppedForMemory
         
         
         
         
         
        case stoppedUnexpectedly

         
         
        public var lineTapResetsVPNProfile: Bool {
            self == .providerNotLaunched || self == .configurationNotFound
        }

         
         
         
         
        public var lineTapCommand: ClashHomeCommand {
            if lineTapResetsVPNProfile { return .resetVPNProfile }
            if self == .stoppedByOnDemandRule { return .openOnDemand }
            if self == .globalOnDirect { return .openProxies }
            if self == .stoppedUnexpectedly { return .performPrimaryAction(.none) }
            return .showConnectionIssue
        }
    }

    public let message: String
    public let kind: Kind
    public let allowsSystemVPNProfileReset: Bool
     
     
     
    public let subject: String?

    public init(
        message: String,
        kind: Kind = .connectionFailure,
        allowsSystemVPNProfileReset: Bool = false,
        subject: String? = nil
    ) {
        self.message = String(
            message
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(512)
        )
        self.kind = kind
        self.allowsSystemVPNProfileReset = allowsSystemVPNProfileReset
        self.subject = subject
    }

    public var id: String {
        "\(kind.rawValue)|\(allowsSystemVPNProfileReset)|\(message)|\(subject ?? "")"
    }

     
    public var text: ClashDisplayText {
        subject.map { .format(message, [$0]) } ?? .copy(message)
    }

     
     
     
     
    public var coreWords: String? {
        kind == .connectionFailure ? subject : nil
    }

     
     
     
     
     
    public static let configurationRefusalRow = "The core rejected this configuration: %@"

     
     
    public var refusesConfiguration: Bool {
        coreWords != nil && message == Self.configurationRefusalRow
    }
}

public enum ClashVPNAuthorizationState: String, Codable, Equatable, Sendable {
    case required
    case waiting
    case notCompleted
}

 
 
public enum ClashHomeUnrequestedStop: String, Codable, Equatable, Sendable {
     
    case memory
     
    case unexplained
}

 
 
 
public enum ClashHomeGlobalExit: String, Codable, Equatable, Sendable {
     
    case direct
     
    case reject
     
    case other
}

public extension ClashHomeGlobalExit {
     
     
    init?(_ exit: ClashTunnelOutboundMode.GlobalExit?) {
        switch exit {
        case .direct: self = .direct
        case .reject: self = .reject
        case .other: self = .other
        case .proxy, nil: return nil
        }
    }
}

public struct ClashHomeConnectionFacts: Codable, Equatable, Sendable {
    public var activeProfileName: String?
    public var vpnStatus: String
    public var errorMessage: String
    public var vpnAuthorization: ClashVPNAuthorizationState?
     
     
     
    public var errorIsStartupStopped: Bool
     
     
     
    public var errorIsProviderNotLaunched: Bool
     
     
     
     
    public var errorIsConfigurationNotFound: Bool
     
     
     
     
     
    public var errorOnDemandRuleNames: String?
     
     
     
    public var errorSubject: String?
     
     
     
     
    public var errorUnrequestedStop: ClashHomeUnrequestedStop?
    public var allowsSystemVPNProfileReset: Bool
    public var isSwitchingProxy: Bool
    public var recoveryMode: ClashHomeRecoveryMode
    public var mode: String
    public var selectedProxyName: String?
    public var selectedProxyDelayMilliseconds: Int?
     
     
    public var runningPreviousRevision: Bool
     
     
    public var runningPreviousProfileName: String?
     
     
     
    public var globalExitWithoutProxy: ClashHomeGlobalExit?
     
     
     
     
    public var finalRuleRoute: ClashHomeFinalRuleRoute?
     
     
    public var downloadsRuleSetsBeforeStart: Bool
     
     
    public var ruleSetsStillDownloading: Int
     
     
     
    public var ruleSetsFailedToDownload: Int
     
     
     
    public var geoSiteCategoriesMissing: Int
     
     
     
     
    public var geoSiteMissingRefusesStart: Bool

    public init(
        activeProfileName: String?,
        vpnStatus: String,
        errorMessage: String = "",
        vpnAuthorization: ClashVPNAuthorizationState? = nil,
        errorIsStartupStopped: Bool = false,
        errorIsProviderNotLaunched: Bool = false,
        errorIsConfigurationNotFound: Bool = false,
        errorOnDemandRuleNames: String? = nil,
        errorSubject: String? = nil,
        errorUnrequestedStop: ClashHomeUnrequestedStop? = nil,
        allowsSystemVPNProfileReset: Bool = false,
        isSwitchingProxy: Bool = false,
        recoveryMode: ClashHomeRecoveryMode = .none,
        mode: String = "rule",
        selectedProxyName: String? = nil,
        selectedProxyDelayMilliseconds: Int? = nil,
        runningPreviousRevision: Bool = false,
        runningPreviousProfileName: String? = nil,
        globalExitWithoutProxy: ClashHomeGlobalExit? = nil,
        finalRuleRoute: ClashHomeFinalRuleRoute? = nil,
        downloadsRuleSetsBeforeStart: Bool = false,
        ruleSetsStillDownloading: Int = 0,
        ruleSetsFailedToDownload: Int = 0,
        geoSiteCategoriesMissing: Int = 0,
        geoSiteMissingRefusesStart: Bool = false
    ) {
        self.activeProfileName = activeProfileName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.vpnStatus = vpnStatus
        self.errorMessage = errorMessage
        self.vpnAuthorization = vpnAuthorization
        self.errorIsStartupStopped = errorIsStartupStopped
        self.errorIsProviderNotLaunched = errorIsProviderNotLaunched
        self.errorIsConfigurationNotFound = errorIsConfigurationNotFound
        self.errorOnDemandRuleNames = errorOnDemandRuleNames
        self.errorSubject = errorSubject
        self.errorUnrequestedStop = errorUnrequestedStop
        self.allowsSystemVPNProfileReset = allowsSystemVPNProfileReset
        self.isSwitchingProxy = isSwitchingProxy
        self.recoveryMode = recoveryMode
        self.mode = mode
        self.selectedProxyName = selectedProxyName
        self.selectedProxyDelayMilliseconds = selectedProxyDelayMilliseconds
        self.runningPreviousRevision = runningPreviousRevision
        self.runningPreviousProfileName = runningPreviousProfileName
        self.globalExitWithoutProxy = globalExitWithoutProxy
        self.finalRuleRoute = finalRuleRoute
        self.downloadsRuleSetsBeforeStart = downloadsRuleSetsBeforeStart
        self.ruleSetsStillDownloading = ruleSetsStillDownloading
        self.ruleSetsFailedToDownload = ruleSetsFailedToDownload
        self.geoSiteCategoriesMissing = geoSiteCategoriesMissing
        self.geoSiteMissingRefusesStart = geoSiteMissingRefusesStart
    }
}

 
 
public struct ClashHomeFinalRuleRoute: Codable, Equatable, Sendable {
    public var group: String?
    public var node: String
    public var delayMilliseconds: Int?

    public init(group: String?, node: String, delayMilliseconds: Int?) {
        self.group = group
        self.node = node
        self.delayMilliseconds = delayMilliseconds
    }
}

 
 
 
 
 
 
public struct ClashHomeRuleScheme: Codable, Equatable, Sendable {
     
    public var name: ClashDisplayText
    public var schemeRules: Int
    public var customRules: Int

     
     
     
     
    public var total: Int?

    public init(name: ClashDisplayText, schemeRules: Int, customRules: Int, total: Int? = nil) {
        self.name = name
        self.schemeRules = max(0, schemeRules)
        self.customRules = max(0, customRules)
        self.total = total.map { max(0, $0) }
    }

     
    public func totalling(_ total: Int?) -> ClashHomeRuleScheme {
        ClashHomeRuleScheme(name: name, schemeRules: schemeRules, customRules: customRules, total: total)
    }

     
     
     
     
     
     
     
     
     
     
     
    public func countsLine(locale: Locale, total: Int? = nil) -> String {
        let scheme = ClashCopy.format(schemeRules == 1 ? "%d scheme rule" : "%d scheme rules", locale: locale, schemeRules)
        let custom = ClashCopy.format(customRules == 1 ? "%d custom rule" : "%d custom rules", locale: locale, customRules)
        guard let total else { return scheme + " · " + custom }
         
         
        let all = ClashCopy.format(total == 1 ? "%@ rule" : "%@ rules", locale: locale,
                                   ClashCopy.count(max(0, total), locale: locale))
        return scheme + " · " + custom + " · " + all
    }
}

public struct ClashHomeConnectionPresentation:
    Codable,
    Equatable,
    Sendable
{
    public let phase: ClashHomeConnectionPhase
    public let title: String
     
     
     
     
    public let subtitle: ClashDisplayText
    public let primaryAction: ClashHomePrimaryAction
    public let primaryActionTitle: String?
    public let issue: ClashHomeConnectionIssue?
     
     
    public let note: ClashDisplayText?
     
     
     
    public let noteOpens: ClashHomeCommand?

    public init(
        phase: ClashHomeConnectionPhase,
        title: String,
        subtitle: ClashDisplayText,
        primaryAction: ClashHomePrimaryAction,
        primaryActionTitle: String?,
        issue: ClashHomeConnectionIssue? = nil,
        note: ClashDisplayText? = nil,
        noteOpens: ClashHomeCommand? = nil
    ) {
        self.phase = phase
        self.title = String(title.prefix(160))
        self.subtitle = subtitle
        self.primaryAction = primaryAction
        self.primaryActionTitle = primaryActionTitle.map {
            String($0.prefix(64))
        }
        self.issue = issue
        self.note = note
        self.noteOpens = noteOpens
    }

    public var primaryActionEnabled: Bool {
        primaryAction != .none
    }

    public static let unavailable = ClashHomeConnectionPresentation(
        phase: .noProfile,
        title: "Profile Unavailable",
        subtitle: "The local Direct profile could not be prepared",
        primaryAction: .openProfiles,
        primaryActionTitle: "Open Profiles"
    )

     
     
     
    public static let loadingProfiles = ClashHomeConnectionPresentation(
        phase: .noProfile,
        title: "Loading",
        subtitle: "",
        primaryAction: .none,
        primaryActionTitle: nil
    )
}

public enum ClashHomeConnectionPresenter {
     
     
     
    public static func globalLine(_ exit: ClashHomeGlobalExit) -> String {
        switch exit {
        case .direct: return "In Global mode, GLOBAL is set to DIRECT, so no traffic goes through a proxy"
        case .reject: return "In Global mode, GLOBAL is set to REJECT, so all traffic is rejected"
        case .other: return "In Global mode, GLOBAL has no proxy chosen"
        }
    }

     
     
     
     
     
     
     
    public static func homeStatus(
        status: String, isPreparingStart: Bool, systemHasNotAnswered: Bool = false
    ) -> String {
        guard isPreparingStart || systemHasNotAnswered,
              !["connected", "connecting", "reasserting", "disconnecting"].contains(status.lowercased())
        else { return status }
        return "connecting"
    }

     
    static func ruleSetsStillDownloadingLine(_ count: Int) -> ClashDisplayText? {
        guard count > 0 else { return nil }
        return count == 1
            ? .copy("1 rule set is still downloading; it takes effect once it's in")
            : .format("%@ rule sets are still downloading; they take effect once they're in", [String(count)])
    }

     
     
    static func ruleSetsFailedLine(_ count: Int) -> ClashDisplayText? {
        guard count > 0 else { return nil }
        return count == 1
            ? .copy("1 rule set failed to download; its rules aren't in effect")
            : .format("%@ rule sets failed to download; their rules aren't in effect", [String(count)])
    }

     
     
     
    static func geoSiteMissingLine(_ count: Int, refusesStart: Bool) -> ClashDisplayText? {
        guard count > 0 else { return nil }
        if refusesStart {
            return count == 1
                ? .copy("1 GEO category isn't in the current GEO data, so this configuration can't connect")
                : .format("%@ GEO categories aren't in the current GEO data, so this configuration can't connect",
                          [String(count)])
        }
        return count == 1
            ? .copy("1 GEO category isn't in the current GEO data; its rules aren't in effect")
            : .format("%@ GEO categories aren't in the current GEO data; their rules aren't in effect", [String(count)])
    }

     
     
     
    static func failureNote(_ facts: ClashHomeConnectionFacts, connected: Bool)
        -> (note: ClashDisplayText, opens: ClashHomeCommand)? {
        if connected, let line = ruleSetsFailedLine(facts.ruleSetsFailedToDownload) {
            return (line, .openProviders)
        }
        if let line = geoSiteMissingLine(facts.geoSiteCategoriesMissing, refusesStart: facts.geoSiteMissingRefusesStart) {
            return (line, .openGeoResources)
        }
        return nil
    }

     
    public static func noteHint(_ opens: ClashHomeCommand) -> ClashDisplayText {
        opens == .openGeoResources ? .copy("Opens Geo Resources") : .copy("Opens Providers")
    }

    public static func presentation(
        for facts: ClashHomeConnectionFacts
    ) -> ClashHomeConnectionPresentation {
        if facts.recoveryMode == .direct {
            return .init(
                phase: .directRecovery,
                title: "Direct Recovery Mode",
                subtitle: "Proxy is not in use",
                primaryAction: .retryProxy,
                primaryActionTitle: "Retry Proxy"
            )
        }

        let status = facts.vpnStatus
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let hasProfile = facts.activeProfileName?.isEmpty == false
        let boundedError = facts.errorMessage
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let kind: ClashHomeConnectionIssue.Kind
        if facts.errorIsProviderNotLaunched {
            kind = .providerNotLaunched
        } else if facts.errorIsConfigurationNotFound {
            kind = .configurationNotFound
        } else if facts.errorOnDemandRuleNames != nil {
            kind = .stoppedByOnDemandRule
        } else if let stop = facts.errorUnrequestedStop {
            kind = stop == .memory ? .stoppedForMemory : .stoppedUnexpectedly
        } else if facts.errorIsStartupStopped {
            kind = .startupStopped
        } else {
            kind = .connectionFailure
        }
        let issue = boundedError.isEmpty ? nil : ClashHomeConnectionIssue(
            message: boundedError,
            kind: kind,
             
             
             
             
             
            allowsSystemVPNProfileReset: kind.lineTapResetsVPNProfile
                || (kind != .startupStopped && facts.allowsSystemVPNProfileReset),
             
             
            subject: kind == .stoppedByOnDemandRule ? facts.errorOnDemandRuleNames
                : kind == .connectionFailure ? facts.errorSubject : nil
        )

        if !hasProfile {
            return .unavailable
        }
        if let authorization = facts.vpnAuthorization, issue == nil,
           !["connected", "connecting", "reasserting", "disconnecting"].contains(status) {
            let waiting = authorization == .waiting
            return .init(
                phase: waiting ? .connecting : .ready,
                title: "VPN Authorization",
                subtitle: waiting
                    ? "Allow VPN setup to connect."
                    : authorization == .notCompleted
                        ? "Tap Retry, then allow VPN setup."
                        : "Tap START, then allow VPN setup.",
                primaryAction: waiting ? .cancel : .connect,
                primaryActionTitle: waiting ? nil : authorization == .notCompleted ? "Retry" : "START"
            )
        }
        if facts.isSwitchingProxy
            && ["connected", "reasserting"].contains(status)
        {
            return .init(
                phase: .switching,
                title: "Switching Route",
                 
                 
                subtitle: "Switching Route",
                 
                 
                 
                 
                 
                 
                 
                 
                primaryAction: .cancel,
                primaryActionTitle: "STOP"
            )
        }
        if ["connecting", "disconnecting"].contains(status) {
            let closing = status == "disconnecting"
            return .init(
                phase: .connecting,
                 
                 
                 
                 
                 
                 
                 
                 
                title: closing ? "STOPPING" : "STARTING",
                 
                subtitle: closing ? "STOPPING" : facts.downloadsRuleSetsBeforeStart ? .copy("Downloading rule sets") : "STARTING",
                 
                 
                 
                 
                 
                 
                 
                primaryAction: closing ? .none : .cancel,
                primaryActionTitle: nil
            )
        }
        if ["connected", "reasserting"].contains(status) {
            return .init(
                phase: .connected,
                title: "Connected",
                subtitle: .verbatim(connectedSubtitle(facts)),
                primaryAction: .disconnect,
                primaryActionTitle: "STOP",
                 
                 
                issue: facts.runningPreviousRevision
                    ? ClashHomeConnectionIssue(
                        message: facts.runningPreviousProfileName == nil
                            ? "Still running the previous version" : "Still running %@",
                        kind: .runningPreviousRevision,
                        subject: facts.runningPreviousProfileName
                    )
                     
                     
                    : facts.mode.lowercased() == "global"
                        ? facts.globalExitWithoutProxy.map {
                            ClashHomeConnectionIssue(message: Self.globalLine($0), kind: .globalOnDirect)
                        }
                        : nil,
                 
                 
                 
                 
                 
                 
                note: Self.failureNote(facts, connected: true)?.note
                    ?? Self.ruleSetsStillDownloadingLine(facts.ruleSetsStillDownloading),
                noteOpens: Self.failureNote(facts, connected: true)?.opens
            )
        }
        if issue != nil || ["invalid", "unknown"].contains(status) {
            return .init(
                phase: .recoverableError,
                title: "Connection Not Completed",
                subtitle: "Not Connected",
                primaryAction: .retry,
                primaryActionTitle: "Retry",
                issue: issue,
                note: Self.failureNote(facts, connected: false)?.note,
                noteOpens: Self.failureNote(facts, connected: false)?.opens
            )
        }

        return .init(
            phase: .ready,
            title: facts.activeProfileName ?? "Profile",
            subtitle: "Not Connected",
            primaryAction: .connect,
             
             
             
             
             
             
             
            primaryActionTitle: "START",
             
             
            note: Self.failureNote(facts, connected: false)?.note,
            noteOpens: Self.failureNote(facts, connected: false)?.opens
        )
    }

    public static func semanticMode(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        {
        case "global":
            "Global"
        case "direct":
            "Direct"
        default:
            "Rule"
        }
    }

    private static func connectedSubtitle(
        _ facts: ClashHomeConnectionFacts
    ) -> String {
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
        let mode = semanticMode(facts.mode)
        if mode == "Rule" { return finalRuleLine(facts.finalRuleRoute) }
        guard mode == "Global" else { return "" }
        var parts: [String] = []
        if let selected = facts.selectedProxyName?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !selected.isEmpty {
            parts.append(selected)
        }
        if let delay = facts.selectedProxyDelayMilliseconds, delay >= 0 {
            parts.append("\(delay) ms")
        }
        return parts.joined(separator: " · ")
    }

     
     
     
    private static func finalRuleLine(_ route: ClashHomeFinalRuleRoute?) -> String {
        guard let route else { return "" }
        let node = route.node.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !node.isEmpty else { return "" }
        var parts: [String] = []
        if let group = route.group?.trimmingCharacters(in: .whitespacesAndNewlines), !group.isEmpty {
            parts.append(group)
        }
        parts.append(node)
        if let delay = route.delayMilliseconds, delay >= 0 {
            parts.append("\(delay) ms")
        }
        return parts.joined(separator: " · ")
    }
}

public enum ClashHomeCommand: Codable, Equatable, Sendable {
    case openProfiles
    case performPrimaryAction(ClashHomePrimaryAction)
    case showConnectionIssue
     
     
     
    case resetVPNProfile
     
     
     
    case openOnDemand
    case openProxies
    case openRules
    case openRuntimeConfiguration
     
     
    case openProviders
     
     
    case openGeoResources
    case setCards([ClashHomeCard])
    case setTrafficScope(ClashHomeTrafficScope)
    case refreshExternalIP
     
    case openExternalIPRoutes
    case refreshLANIP
}
