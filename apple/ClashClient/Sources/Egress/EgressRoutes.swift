import Foundation

 
 
 
 
 
 
 
 
 
 

 
 
struct EgressGroupInfo: Equatable, Sendable {
     
     
    var balancesLoad: Bool
     
     
    var terminal: String?
}

 
struct EgressRoute: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
         
        case group
         
        case node
        case direct
        case reject
        case loadBalance
    }

     
    let name: String
    let kind: Kind
     
     
    var terminal: String?

    var id: String { name }

     
     
    var outbound: String? {
        switch kind {
        case .group: return terminal
        case .node: return name
        case .direct: return EgressRoutes.direct
        case .reject, .loadBalance: return nil
        }
    }
}

 
 
 
 
 
enum EgressCardID: Hashable, Sendable {
    case address(String)
    case pending(node: String)
    case loadBalance(group: String)
    case reject
}

struct EgressExitCard: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        case checking
        case found(EgressLookupResult)
        case failed
        case loadBalance
        case reject
    }

    let id: EgressCardID
    let state: State
    let routes: [EgressRoute]

     
     
     
    var folds: Bool { state != .reject && routes.count > EgressRoutes.foldThreshold }
}

 
enum EgressLookupState: Equatable, Sendable {
    case checking
    case found(EgressLookupResult)
    case failed
}

 
struct EgressRouteInputs: Equatable, Sendable {
     
    var ruleTargets: [String]
    var groups: [String: EgressGroupInfo]
     
    var homeAddress: String?
     
    var isOpenable: Bool
     
     
    var run: UInt64
}

extension EgressRouteInputs {
     
     
     
     
     
    static func make(rulesOverview: RulesOverviewModel?, groups: [ProxyGroup], homeAddress: String,
                     connected: Bool, mode: String, run: UInt64) -> EgressRouteInputs {
        make(ruleTargets: ruleTargets(of: rulesOverview), groups: groups, homeAddress: homeAddress,
             connected: connected, mode: mode, run: run)
    }

     
     
     
    static func ruleTargets(of rulesOverview: RulesOverviewModel?,
                            hiding hidden: Set<String> = ModuleRouteHiding.hiddenNames()) -> [String] {
        let rules = rulesOverview?.allRules ?? []
        let named = rules.isEmpty ? (rulesOverview?.buckets.map(\.target) ?? []) : rules.map(\.target)
        var seen = Set<String>()
         
         
         
        return named.filter { !$0.isEmpty && !hidden.contains($0) && seen.insert($0).inserted }
    }

    static func make(ruleTargets: [String], groups: [ProxyGroup], homeAddress: String,
                     connected: Bool, mode: String, run: UInt64) -> EgressRouteInputs {
        var seen = Set<String>()
        let targets = ruleTargets.filter { !$0.isEmpty && seen.insert($0).inserted }
        var infos: [String: EgressGroupInfo] = [:]
        for group in groups where infos[group.name] == nil {
            infos[group.name] = EgressGroupInfo(
                balancesLoad: ProxyGroupControlKind(rawType: group.type) == .loadBalance,
                 
                 
                terminal: group.isEmpty || group.resolvedNow.isEmpty ? nil : group.resolvedNow)
        }
         
        let address = homeAddress.trimmingCharacters(in: .whitespaces)
        let isAddress = !address.isEmpty && !["—", "checking…", "VPN not connected", "unexpected response"].contains(address)
            && !address.hasPrefix("error")
        return EgressRouteInputs(
            ruleTargets: targets, groups: infos, homeAddress: isAddress ? address : nil,
            isOpenable: connected && mode.caseInsensitiveCompare("rule") == .orderedSame, run: run)
    }
}

 
 
 
 
 
enum EgressRouteTrailing: Equatable, Sendable {
    case none
    case node(String)
    case direct
    case reject
}

extension EgressRoute {
    var trailing: EgressRouteTrailing {
        guard kind == .group || kind == .reject, let terminal else { return .none }
        if EgressRoutes.isReject(terminal) { return .reject }
        if EgressRoutes.isDirect(terminal) { return .direct }
        return .node(terminal)
    }
}

extension EgressLookupResult {
     
     
    func regionAndProvider(in locale: Locale) -> String {
        [Self.regionName(countryName: countryName, countryCode: countryCode, in: locale), provider]
            .filter { !$0.isEmpty && $0 != "—" && $0 != "?" }
            .joined(separator: " · ")
    }

     
     
     
    static func regionName(countryName: String, countryCode: String, in locale: Locale) -> String {
        if !countryCode.isEmpty, let name = locale.localizedString(forRegionCode: countryCode), !name.isEmpty {
            return name
        }
        return countryName.isEmpty ? countryCode : countryName
    }
}

 
protocol EgressLookupService: Sendable {
    func lookup(outbound: String) async -> EgressLookupState
}

enum EgressRoutes {
    static let direct = "DIRECT"
    static let foldThreshold = 4

     
     
     
     
    static func routes(ruleTargets: [String], groups: [String: EgressGroupInfo]) -> [EgressRoute] {
        var seen = Set<String>()
        return ruleTargets.compactMap { target -> EgressRoute? in
            guard seen.insert(target).inserted else { return nil }
            if let group = groups[target] {
                if group.balancesLoad { return EgressRoute(name: target, kind: .loadBalance, terminal: nil) }
                guard let terminal = group.terminal, !terminal.isEmpty else {
                    return EgressRoute(name: target, kind: .group, terminal: nil)
                }
                if isReject(terminal) { return EgressRoute(name: target, kind: .reject, terminal: terminal) }
                 
                 
                if groups[terminal]?.balancesLoad == true {
                    return EgressRoute(name: target, kind: .loadBalance, terminal: terminal)
                }
                return EgressRoute(name: target, kind: .group, terminal: isDirect(terminal) ? direct : terminal)
            }
            if isDirect(target) { return EgressRoute(name: target, kind: .direct, terminal: nil) }
            if isReject(target) { return EgressRoute(name: target, kind: .reject, terminal: nil) }
            return EgressRoute(name: target, kind: .node, terminal: nil)
        }
    }

     
     
     
     
     
     
    static func cards(routes: [EgressRoute], states: [String: EgressLookupState],
                      homeAddress: String?) -> [EgressExitCard] {
        var order: [EgressCardID] = []
        var cards: [EgressCardID: (state: EgressExitCard.State, routes: [EgressRoute])] = [:]
        func add(_ id: EgressCardID, _ state: EgressExitCard.State, _ route: EgressRoute) {
            if cards[id] == nil {
                order.append(id)
                cards[id] = (state, [])
            }
            cards[id]?.routes.append(route)
        }
        for route in routes {
            switch route.kind {
            case .reject:
                add(.reject, .reject, route)
            case .loadBalance:
                 
                add(.loadBalance(group: route.terminal ?? route.name), .loadBalance, route)
            case .group, .node, .direct:
                 
                guard let outbound = route.outbound else {
                    add(.pending(node: route.name), .failed, route)
                    continue
                }
                switch states[outbound] ?? .checking {
                case .found(let result): add(.address(result.address), .found(result), route)
                case .checking: add(.pending(node: outbound), .checking, route)
                case .failed: add(.pending(node: outbound), .failed, route)
                }
            }
        }
        func rank(_ id: EgressCardID) -> Int {
            switch id {
            case .address(let address) where address == homeAddress: return 0
            case .address, .pending: return 1
            case .loadBalance: return 2
            case .reject: return 3
            }
        }
        return order.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .compactMap { _, id in cards[id].map { EgressExitCard(id: id, state: $0.state, routes: $0.routes) } }
    }

     
     
    static func isDirect(_ name: String) -> Bool { name == direct }

    static func isReject(_ name: String) -> Bool { rejects.contains(name) }

    private static let rejects: Set<String> = ["REJECT", "REJECT-DROP"]
}

 
 
@MainActor
final class EgressRoutesModel: ObservableObject {
    @Published private(set) var cards: [EgressExitCard] = []
     
     
    @Published private(set) var shouldClose = false

    private var inputs: EgressRouteInputs
    private var routes: [EgressRoute] = []
    private let lookup: EgressLookupService
    private let cache: EgressLookupCache
    private var appeared = false

     
    init(inputs: EgressRouteInputs, lookup: EgressLookupService, cache: EgressLookupCache? = nil) {
        self.inputs = inputs
        self.lookup = lookup
        self.cache = cache ?? .shared
        self.cache.begin(run: inputs.run)
        shouldClose = !inputs.isOpenable
        rebuild()
         
         
        self.cache.attach(self)
    }

     
     
    func update(_ inputs: EgressRouteInputs) {
        guard inputs != self.inputs else { return }
        self.inputs = inputs
        guard inputs.isOpenable else {
             
             
            if !shouldClose { shouldClose = true }
            return
        }
        if shouldClose { shouldClose = false }
        cache.begin(run: inputs.run)
        rebuild()
         
        if appeared { ask(outbounds.filter { cache.state(of: $0) == nil }) }
    }

     
    func appear() {
        appeared = true
        ask(outbounds.filter { cache.state(of: $0) == nil })
    }

     
     
    func disappear() {
        appeared = false
    }

     
     
     
    func refresh() {
        guard appeared else { return }
        ask(outbounds)
    }

     
    private var outbounds: [String] {
        var seen = Set<String>()
        return routes.compactMap(\.outbound).filter { seen.insert($0).inserted }
    }

    private func ask(_ outbounds: [String]) {
        guard inputs.isOpenable else { return }
        let lookup = lookup
        let run = inputs.run
        for outbound in outbounds where !cache.isAsking(outbound) {
            cache.startAsking(outbound)
            Task { [cache] in
                let state = await lookup.lookup(outbound: outbound)
                 
                 
                cache.finish(outbound, state, run: run)
            }
        }
        rebuild()
    }

     
    fileprivate func cacheChanged() {
        rebuild()
    }

    private func rebuild() {
        routes = EgressRoutes.routes(ruleTargets: inputs.ruleTargets, groups: inputs.groups)
        let next = EgressRoutes.cards(routes: routes, states: cache.states, homeAddress: inputs.homeAddress)
        if next != cards { cards = next }
    }
}

 
 
 
@MainActor
final class EgressLookupCache {
    static let shared = EgressLookupCache()

    private(set) var run: UInt64?
    private(set) var states: [String: EgressLookupState] = [:]
    private var asking: Set<String> = []
     
     
    private let pages = NSHashTable<EgressRoutesModel>.weakObjects()

    init() {}

    func attach(_ page: EgressRoutesModel) {
        pages.add(page)
    }

     
    func begin(run: UInt64) {
        guard run != self.run else { return }
        self.run = run
        states = [:]
        asking = []
    }

    func state(of outbound: String) -> EgressLookupState? { states[outbound] }

    func isAsking(_ outbound: String) -> Bool { asking.contains(outbound) }

    func startAsking(_ outbound: String) {
        asking.insert(outbound)
        states[outbound] = .checking
    }

     
    func finish(_ outbound: String, _ state: EgressLookupState, run: UInt64) {
        guard run == self.run else { return }
        asking.remove(outbound)
        states[outbound] = state
        for page in pages.allObjects { page.cacheChanged() }
    }
}

 
 
 
 
 
 
 
 
struct EgressSourceLookup: EgressLookupService {
     
     
    let fetch: @Sendable (_ outbound: String, _ url: String, _ timeoutMilliseconds: Int) async -> (status: Int, body: String)?

    static let timeoutMilliseconds = 6_000

    static var ipv4Sources: [EgressLookupResult.Source] {
        [EgressLookupResult.Source(address: #"https://api-ipv4.ip.sb/geoip"#, decode: EgressLookupResult.decode),
         EgressLookupResult.Source(address: #"https://1.1.1.1/cdn-cgi/trace"#, decode: EgressLookupResult.decodeCloudflareTrace)]
    }

    static var ipv6Sources: [EgressLookupResult.Source] {
        [EgressLookupResult.Source(address: #"https://api-ipv6.ip.sb/geoip"#, decode: EgressLookupResult.decode)]
    }

    func lookup(outbound: String) async -> EgressLookupState {
        for source in Self.ipv4Sources + Self.ipv6Sources {
            guard let answer = await fetch(outbound, source.address, Self.timeoutMilliseconds),
                  (200..<300).contains(answer.status),
                  let result = source.decode(Data(answer.body.utf8)) else { continue }
            return .found(result)
        }
        return .failed
    }
}

extension EgressSourceLookup {
     
    @MainActor
    static func throughCore(_ command: ClashCommandClient) -> EgressSourceLookup {
        EgressSourceLookup { [weak command] outbound, url, timeoutMilliseconds in
            await command?.fetchThrough(outbound: outbound, url: url, timeoutMilliseconds: timeoutMilliseconds)
        }
    }
}
