#if os(iOS)
import ClashClientUI
import NetworkExtension
import SwiftUI

 
 
 
struct NetworkModeSettingsView: View {
    let vpn: VPNController
     
     
    let modeInUse: () async -> NetworkModeChoice
    @State private var rules = NetworkModeHome.rules()
     
    @StateObject private var switches = ClashStoredSwitch<String>()
     
    @State private var currentWiFi: String?
    @Environment(\.scenePhase) private var scenePhase
    @State private var asksForAName = false
    @State private var typedName = ""
    private let onDemand = OnDemandSettings.configuration()
    private let state = NetworkModeHome.state()

    var body: some View {
        ClashMacSettingsFormContainer {
            if rules.enabled, state?.network == .wifi(nil) {
                Section {
                    Text("Wi-Fi not recognized, so the mode for Other Networks is used")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("networkMode.nameUnavailable")
                }
            }

            Section {
                ClashStoredToggle(switches, key: "enabled", stored: rules.enabled,
                                  identifier: "networkMode.enabled", write: { on in
                    guard on else { return save(\.enabled, false) }
                    let mode = await modeInUse()
                    save(rules.turnedOn(using: mode))
                }) { Text("Mode by Network") }
            } footer: {
                Text("For example, Direct at home and Rule on the go")
            }

            if rules.enabled {
                Section {
                    Picker("Cellular", selection: Binding(
                        get: { rules.choice(for: .cellular) },
                        set: { save(\.cellular, $0) }
                    )) {
                        choices
                    }
                    .accessibilityIdentifier("networkMode.cellular")
                    Picker("Other Networks", selection: Binding(
                        get: { rules.choice(for: .other) },
                        set: { save(\.otherWiFi, $0) }
                    )) {
                        choices
                    }
                    .accessibilityIdentifier("networkMode.otherWiFi")
                }

                Section {
                    ForEach(rules.wifi, id: \.ssid) { wifi in
                        VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                            Picker(selection: Binding(
                                get: { wifi.choice },
                                set: { save(rules.setting($0, forWiFi: wifi.ssid)) }
                            )) {
                                choices
                            } label: {
                                Text(verbatim: wifi.ssid)
                            }
                            .accessibilityIdentifier("networkMode.wifi.row")
                            if onDemand.disconnects(onWiFi: wifi.ssid) {
                                Text("Clash disconnects on this Wi-Fi; change that in On Demand")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("networkMode.wifi.onDemandConflict")
                            }
                        }
                    }
                    .onDelete { save(rules.removingWiFi(at: $0)) }

                    if rules.offersCurrent(currentWiFi), let name = currentWiFi {
                        Button {
                            save(rules.addingCurrent(wifi: name))
                        } label: {
                            Text("Add “\(name)”")
                        }
                        .accessibilityIdentifier("networkMode.wifi.addCurrent")
                    }
                    Button("Enter Wi-Fi Name") {
                        typedName = ""
                        asksForAName = true
                    }
                    .accessibilityIdentifier("networkMode.wifi.enterName")
                } header: {
                    Text("Wi-Fi")
                }
            }
        }
        .clashTextFieldAlert("Wi-Fi Name", isPresented: $asksForAName, text: $typedName,
                             field: ClashTextFieldAlertField(placeholder: "Name", identifier: "networkMode.wifi.name"),
                             confirm: "Add", confirmIdentifier: "networkMode.wifi.name.add") { typed in
            save(rules.adding(wifi: typed))
        }
         
        .task { _ = await modeInUse() }
         
        .task(id: rules.enabled && scenePhase == .active) {
            guard rules.enabled, scenePhase == .active else { return }
            currentWiFi = await NEHotspotNetwork.fetchCurrent()?.ssid
        }
    }

    @ViewBuilder
    private var choices: some View {
        Text("Rule").tag(NetworkModeChoice.rule)
        Text("Global").tag(NetworkModeChoice.global)
        Text("Direct").tag(NetworkModeChoice.direct)
    }

    private func save<Value>(_ setting: WritableKeyPath<NetworkModeRules, Value>, _ value: Value) {
        var changed = rules
        changed[keyPath: setting] = value
        save(changed)
    }

     
    private func save(_ changed: NetworkModeRules?) {
        guard let changed else { return }
        rules = changed
        rules.save(to: UserDefaults(suiteName: ClashAppIdentifiers.defaultsSuite))
         
        if !changed.enabled { NotificationCenter.default.post(name: .clashModeChosenElsewhere, object: nil) }
        Task { await tellTheTunnel() }
    }

     
     
     
    private func tellTheTunnel() async {
        guard let session = vpn.session else { return }
        for _ in 0..<60 where session.status == .connecting || session.status == .reasserting {
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        guard session.status == .connected else { return }
        _ = await ClashClient(session: session).send(["cmd": "networkModeSettingsChanged"])
    }
}

 
extension NetworkModeHome {
     
     
     
    static func note(runningMode: String, locale: Locale) -> ClashDisplayText? {
        guard rules().enabled, let state = state() else { return nil }
        return note(state, chosenByNetwork: ClashWidgetFactsPublisher.modeOfANetwork() != nil,
                    runningMode: runningMode, locale: locale)
    }

     
    static func opens(_ note: ClashDisplayText?) -> ClashHomeCommand? { note == noNodeChosen ? .chooseInGlobal : nil }

    private static let noNodeChosen: ClashDisplayText = .copy("No node chosen for Global yet, so Rule is used for now")

    static func note(_ state: NetworkModeState, chosenByNetwork: Bool, runningMode: String,
                     locale: Locale) -> ClashDisplayText? {
         
        if state.runsByRule, state.foundNoNode, chosenByNetwork, runningMode == "rule" {
            return noNodeChosen
        }
        guard runningMode == state.setting.rawValue else { return nil }
        let key: String
        switch state.setting {
        case .rule: key = "Rule (Mode)"
        case .global: key = "Global"
        case .direct: key = "Direct"
        }
        let mode = ClashCopy.string(key, locale: locale)
        switch state.network {
        case .cellular: return .format("Cellular automatically uses %@", [mode])
        case .wifi(let name?): return .format("Wi-Fi “%@” automatically uses %@", [name, mode])
        case .wifi(nil), .other: return .format("Other networks automatically use %@", [mode])
        }
    }
}
#endif
