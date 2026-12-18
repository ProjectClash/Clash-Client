import Foundation

 
enum NetworkModePathKind: Equatable, Sendable {
    case wifi
    case cellular
     
    case other
     
    case none

     
     
    init(ready: Bool, interfaceType: String) {
        guard ready else { self = .none; return }
        switch interfaceType {
        case "wifi": self = .wifi
        case "cellular": self = .cellular
        default: self = .other
        }
    }
}

 
 
 
 
 
final class NetworkModeTunnel: @unchecked Sendable {
    struct Environment: Sendable {
         
        var rules: @Sendable () -> NetworkModeRules
         
        var chosen: @Sendable () -> String?
         
        var chosenByNetwork: @Sendable () -> Bool
         
        var keep: @Sendable (_ mode: String) -> Void
         
        var wifiName: @Sendable () async -> String?
        var wait: @Sendable (_ seconds: Double) async -> Void
         
        var runningMode: @Sendable () -> String?
         
        var setMode: @Sendable (_ mode: String) -> Bool
         
        var globalHasANode: @Sendable () -> Bool?
        var readState: @Sendable () -> NetworkModeState?
         
        var writeState: @Sendable (NetworkModeState?) -> Void
        var log: @Sendable (String) -> Void
    }

     
     
    static let debounceSeconds = 1.0
     
    static let nameRetrySeconds = 2.0
     
     
    static let globalAsksAgainAfter = [2.0, 3.0, 5.0]

    private let environment: Environment
    private let lock = NSLock()
     
    private let switching = NSLock()
     
    private var generation: UInt64 = 0
     
    private var coreIsUp = false
     
     
    private var startedOn: NetworkModePathKind?
    private var missed: NetworkModePathKind?
     
    private var undecided = false
     
    private var switchedDuringReload = false
     
    private var asking: UInt64 = 0

    init(_ environment: Environment) {
        self.environment = environment
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func oneAtATime<T>(_ body: () -> T) -> T {
        switching.lock()
        defer { switching.unlock() }
        return body()
    }

    private func isCurrent(_ mine: UInt64) -> Bool { locked { generation == mine } }

     
    private func decides(_ mine: UInt64) -> Bool {
        locked { if generation == mine { undecided = false }; return generation == mine }
    }

     
     
     
    func starting(on kind: NetworkModePathKind) async {
        let mine = locked { () -> UInt64 in
            generation &+= 1
            asking &+= 1
            coreIsUp = false; startedOn = kind; missed = nil; undecided = false
            return generation
        }
        guard environment.rules().enabled else { return environment.writeState(nil) }
        oneAtATime { holdGlobal() }
        let name = kind == .wifi ? await environment.wifiName() : nil
        guard isCurrent(mine) else { return }
        if kind == .wifi, name == nil { return locked { missed = missed ?? kind } }
        guard let network = Self.network(kind, name: name) else { return }
        oneAtATime { arrive(on: network) }
    }

     
     
    private func holdGlobal() {
        guard environment.chosenByNetwork(), let chosen = environment.chosen(), chosen != "direct",
              var state = environment.readState(), state.setting == .global else { return }
        state.runsByRule = true
        state.foundNoNode = false
        if chosen == "global" { environment.keep("rule") }
        environment.writeState(state)
    }

     
     
    @discardableResult
    func coreStarted(on kind: NetworkModePathKind) -> Task<Void, Never>? {
         
        let turn = locked { () -> (kind: NetworkModePathKind, mine: UInt64)? in
            coreIsUp = true
            undecided = missed != nil || kind != startedOn || kind == .none
            guard let next = missed ?? (kind == startedOn ? nil : kind) else { return nil }
            generation &+= 1
            return (next, generation)
        }
        oneAtATime { confirmGlobal() }
        return turn.map { settle($0.kind, $0.mine) }
    }

     
    @discardableResult
    func pathChanged(to kind: NetworkModePathKind) -> Task<Void, Never> {
        let turn = locked { () -> UInt64? in
            guard coreIsUp else { missed = kind; return nil }
            generation &+= 1
            asking &+= 1
            undecided = true
            return generation
        }
        guard let mine = turn else { return Task {} }
        return settle(kind, mine)
    }

    private func settle(_ kind: NetworkModePathKind, _ mine: UInt64) -> Task<Void, Never> {
        Task { [self] in
            await environment.wait(Self.debounceSeconds)
            guard isCurrent(mine) else { return }
             
            guard environment.rules().enabled else { return oneAtATime { environment.writeState(nil) } }
            guard kind != .none else { return }
            var name: String?
            if kind == .wifi {
                name = await environment.wifiName()
                if name == nil {
                    await environment.wait(Self.nameRetrySeconds)
                    guard isCurrent(mine) else { return }
                    name = await environment.wifiName()
                }
            }
            guard let network = Self.network(kind, name: name) else { return }
            oneAtATime { if decides(mine) { arrive(on: network) } }
        }
    }

     
    func stopped() {
        locked { generation &+= 1; asking &+= 1; coreIsUp = false; missed = nil }
    }

     
    func reloadStarting() {
        oneAtATime { switchedDuringReload = false }
    }

     
     
     
    func reloadEnded() {
        oneAtATime {
            if switchedDuringReload, let mode = environment.chosen(), environment.runningMode() != mode {
                _ = environment.setMode(mode)
            }
            confirmGlobal()
        }
    }

     
     
    func nodePicked() {
        oneAtATime {
            guard environment.runningMode() == "rule" else { return }
            confirmGlobal()
        }
    }

     
     
    private func arrive(on network: NetworkModeNetwork) {
        let rules = environment.rules()
         
        guard rules.enabled else { return environment.writeState(nil) }
        var state = NetworkModeState(network: network, setting: rules.choice(for: network))
        if let last = environment.readState(), last.network == network, last.setting == state.setting {
            return confirmGlobal()
        }
        environment.log("network mode: \(Self.label(network)) → \(state.setting.rawValue)")
        guard locked({ coreIsUp }) else {
             
            state.runsByRule = state.setting == .global
            environment.keep(state.runsByRule ? "rule" : state.setting.rawValue)
            return environment.writeState(state)
        }
        run(state)
    }

     
     
    private func run(_ state: NetworkModeState) {
        var state = state
        state.runsByRule = state.setting == .global && environment.globalHasANode() != true
        if !state.runsByRule { state.foundNoNode = false }
        let mode = state.runsByRule ? "rule" : state.setting.rawValue
        environment.keep(mode)
        environment.writeState(state)
        switchedDuringReload = true
        if environment.runningMode() != mode { _ = environment.setMode(mode) }
        if state.runsByRule { askAgain(state) }
    }

     
     
     
     
    private func confirmGlobal() {
        guard locked({ coreIsUp && !undecided }), environment.rules().enabled, environment.chosenByNetwork(),
              let state = environment.readState(), state.setting == .global,
              let mode = environment.runningMode(), mode == environment.chosen() else { return }
        let runsByRule = environment.globalHasANode() != true
        if runsByRule != state.runsByRule || runsByRule != (mode == "rule") { return run(state) }
        if runsByRule { askAgain(state) }
    }

     
     
     
    private func askAgain(_ state: NetworkModeState) {
        environment.log(#"network mode: no node for Global, runs by rule"#)
        let mine = locked { () -> UInt64 in asking &+= 1; return asking }
        Task { [self] in
            var state = state
            for seconds in Self.globalAsksAgainAfter {
                await environment.wait(seconds)
                let settled = oneAtATime { () -> Bool in
                    guard locked({ asking == mine }), environment.chosenByNetwork(),
                          environment.readState() == state, environment.runningMode() == "rule" else { return true }
                    let hasANode = environment.globalHasANode()
                    guard hasANode == true else {
                        if hasANode == false, !state.foundNoNode {
                            state.foundNoNode = true
                            environment.writeState(state)
                        }
                        return false
                    }
                    environment.log(#"network mode: a node for Global, runs global"#)
                    run(state)
                    return true
                }
                if settled { return }
            }
        }
    }

    private static func network(_ kind: NetworkModePathKind, name: String?) -> NetworkModeNetwork? {
        switch kind {
        case .wifi: .wifi(name)
        case .cellular: .cellular
        case .other: .other
        case .none: nil
        }
    }

     
    private static func label(_ network: NetworkModeNetwork) -> String {
        switch network {
        case .wifi(let name?): #"wifi "\#(name)""#
        case .wifi(nil): #"wifi, name unavailable"#
        case .cellular: #"cellular"#
        case .other: #"other network"#
        }
    }
}
