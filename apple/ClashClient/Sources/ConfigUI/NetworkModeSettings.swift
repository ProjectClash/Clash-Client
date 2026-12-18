import Foundation

 
 
 
 
 
 
 
 
 
enum NetworkModeChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case rule
    case global
    case direct

    var id: String { rawValue }
}

 
enum NetworkModeNetwork: Codable, Equatable, Sendable {
     
    case wifi(String?)
    case cellular
     
    case other
}

struct NetworkModeRules: Codable, Equatable, Sendable {
    struct WiFi: Codable, Equatable, Sendable {
        var ssid: String
        var choice: NetworkModeChoice
    }

    var enabled = false
     
    var cellular: NetworkModeChoice?
     
    var otherWiFi: NetworkModeChoice?
    var wifi: [WiFi] = []

    static let defaultsKey = "networkMode.rules.v1"

    static func load(from defaults: UserDefaults?) -> NetworkModeRules {
        guard let data = defaults?.data(forKey: defaultsKey),
              let rules = try? JSONDecoder().decode(NetworkModeRules.self, from: data) else { return NetworkModeRules() }
        return rules
    }

    func save(to defaults: UserDefaults?) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults?.set(data, forKey: Self.defaultsKey)
    }

     
    func choice(for network: NetworkModeNetwork) -> NetworkModeChoice {
        switch network {
        case .cellular: return cellular ?? .rule
        case .wifi(let name?): return listed(name) ?? otherWiFi ?? .rule
        case .wifi(nil), .other: return otherWiFi ?? .rule
        }
    }

    private func listed(_ name: String) -> NetworkModeChoice? { wifi.first { $0.ssid == name }?.choice }

     

     
     
    func turnedOn(using mode: NetworkModeChoice) -> NetworkModeRules {
        var rules = self
        rules.enabled = true
        rules.cellular = cellular ?? mode
        rules.otherWiFi = otherWiFi ?? mode
        return rules
    }

     
     
    func adding(wifi name: String) -> NetworkModeRules? {
        addingCurrent(wifi: name.trimmingCharacters(in: .whitespacesAndNewlines))
    }

     
    func addingCurrent(wifi name: String) -> NetworkModeRules? {
        guard offersCurrent(name) else { return nil }
        var rules = self
        rules.wifi.append(WiFi(ssid: name, choice: otherWiFi ?? .rule))
        return rules
    }

    func removingWiFi(at offsets: IndexSet) -> NetworkModeRules {
        var rules = self
        rules.wifi = wifi.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        return rules
    }

    func setting(_ choice: NetworkModeChoice, forWiFi name: String) -> NetworkModeRules {
        var rules = self
        rules.wifi = wifi.map { $0.ssid == name ? WiFi(ssid: $0.ssid, choice: choice) : $0 }
        return rules
    }

     
    func offersCurrent(_ name: String?) -> Bool {
        guard let name, !name.isEmpty else { return false }
        return listed(name) == nil
    }
}

 
 
 
 
struct NetworkModeState: Codable, Equatable, Sendable {
    static let file = "networkMode/state.json"

    var network: NetworkModeNetwork
     
    var setting: NetworkModeChoice
     
     
    var runsByRule = false
     
    var foundNoNode = false
}

 
enum NetworkModeHome {
    static func state(in container: URL? = ClashAppIdentifiers.appGroupContainer) -> NetworkModeState? {
        guard let file = container?.appendingPathComponent(NetworkModeState.file),
              let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(NetworkModeState.self, from: data)
    }

    static func rules() -> NetworkModeRules {
        .load(from: UserDefaults(suiteName: ClashAppIdentifiers.defaultsSuite))
    }
}
