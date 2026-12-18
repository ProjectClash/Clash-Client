import ClashClientUI
import Foundation
import Network

 
 
 
 
 
 
enum OfflineNodeProbe {
    enum Result: Equatable, Sendable {
        case measured(milliseconds: Int)
        case untestable
        case failed(category: String)
    }

     
     
     
    static func target(of node: [String: Any]) -> (host: String, port: UInt16)? {
         
         
         
        let mapping = Dictionary(
            node.map { ($0.key.lowercased().replacingOccurrences(of: "_", with: "-"), $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        guard !ridesUDP(mapping), let port = plainPort(mapping["port"]),
              let server = (mapping["server"] as? String)?.trimmingCharacters(in: .whitespaces),
              !server.isEmpty else { return nil }
        return (server, port)
    }

     
     
     
    private static func plainPort(_ value: Any?) -> UInt16? {
        let number: Int?
        if let text = value as? String {
            number = text.hasPrefix("0") || !text.allSatisfy { "0"..."9" ~= $0 } ? nil : Int(text)
        } else {
            number = value as? Int
        }
        return number.flatMap { (1...65_535).contains($0) ? UInt16($0) : nil }
    }

     
     
     
     
    static func ridesUDP(_ mapping: [String: Any]) -> Bool {
        func text(_ key: String) -> String { mapping[key] as? String ?? "" }
        switch text("type").lowercased() {
        case "hysteria", "hysteria2", "tuic", "shadowquic", "wireguard":
            return true
        case "masque":  
            return text("network") != "h2"
        case "vmess":  
            return ["kcp", "mkcp"].contains(text("network"))
        case "vless":  
            return text("network") == "xhttp" && mapping["alpn"] as? [String] == ["h3"]
        case "ss":  
            return text("plugin") == "kcptun"
        case "mieru":  
            return text("transport") == "UDP"
        case "openvpn":  
            return !text("proto").trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("tcp")
        case "trusttunnel":  
            return mapping["quic"] as? Bool == true
        default:
            return false
        }
    }

     
     
    static func live(name: String, profileID: String?) async -> Result {
        let answer = await Task.detached(priority: .userInitiated) {
            OfflineProxyCatalogLoader.nodeConfig(named: name, profileID: profileID)
        }.value
        guard let mapping = answer?.mapping, let target = target(of: mapping) else { return .untestable }
        return await connect(host: target.host, port: target.port)
    }

     
     
    static func connect(host: String, port: UInt16, timeout: TimeInterval = 5) async -> Result {
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { return .untestable }
        return await withCheckedContinuation { continuation in
            let connection = NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: .tcp)
            let queue = DispatchQueue(label: "clash.offline-node-probe")
            let started = DispatchTime.now().uptimeNanoseconds
            let lock = NSLock()
            var finished = false
            let finish: (Result) -> Void = { result in
                lock.lock()
                guard !finished else { lock.unlock(); return }
                finished = true
                lock.unlock()
                connection.stateUpdateHandler = nil
                connection.cancel()
                continuation.resume(returning: result)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let elapsed = (DispatchTime.now().uptimeNanoseconds &- started) / 1_000_000
                    finish(.measured(milliseconds: max(1, Int(elapsed))))
                case .failed(let error), .waiting(let error):
                     
                     
                    finish(.failed(category: category(of: error)))
                default:
                    break
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) { finish(.failed(category: "timeout")) }
            connection.start(queue: queue)
        }
    }

     
     
    static func category(of error: NWError) -> String {
        switch error {
        case .posix(let code):
            switch code {
            case .ECONNREFUSED: return "connection-refused"
            case .ECONNRESET: return "connection-reset"
            case .ETIMEDOUT: return "timeout"
            case .ENETUNREACH: return "network-unreachable"
            case .EHOSTUNREACH: return "unreachable"
            default: return "dial-failed"
            }
        case .dns: return "dns"
        default: return "dial-failed"
        }
    }
}

 
 
 
 
struct OfflineNodeReadings: Equatable {
    var profileID: String?
     
    var delays: [String: Int] = [:]
     
    var reasons: [String: String] = [:]

    mutating func file(_ result: OfflineNodeProbe.Result, for name: String) {
        switch result {
        case .measured(let milliseconds):
            (delays[name], reasons[name]) = (milliseconds, "")
        case .untestable:
            (delays[name], reasons[name]) = (-1, ClashProxyOfflineReading.untestable)
        case .failed(let category):
            (delays[name], reasons[name]) = (-1, category)
        }
    }

     
     
     
    func over(_ table: [String: Int], readingURLs: Set<String>) -> [String: Int] {
        Self.put(delays, over: table, readingURLs: readingURLs)
    }

    func over(reasons table: [String: String], readingURLs: Set<String>) -> [String: String] {
        Self.put(reasons, over: table, readingURLs: readingURLs)
    }

    private static func put<Value>(
        _ own: [String: Value], over table: [String: Value], readingURLs: Set<String>
    ) -> [String: Value] {
        guard !own.isEmpty else { return table }
        var merged = table
        for (name, value) in own {
            merged[name] = value
            for url in readingURLs { merged[NodeInventory.latencyKey(name, readingURL: url)] = value }
        }
        return merged
    }
}
