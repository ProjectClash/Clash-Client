public enum ClashUtilitiesDestination:
    String,
    CaseIterable,
    Codable,
    Hashable,
    Identifiable,
    Sendable
{
     
     
     
    case root
     
     
     
     
    case activity
    case connections
    case requests
    case logs
    case networkQuality
    case stun
     
     
     
    case dnsQuery
    case proxyShare
    case runtime
    case providers
    case diagnosticsInbox

    public var id: Self { self }

    public var title: String {
        switch self {
        case .root: "Utilities"
        case .activity: "Activity"
        case .connections: "Connections"
        case .requests: "Requests"
        case .logs: "Logs"
        case .networkQuality: "Network Quality"
        case .stun: "STUN & NAT"
        case .dnsQuery: "DNS Query"
        case .proxyShare: "LAN Proxy Share"
        case .runtime: "Core Runtime"
        case .providers: "Providers"
        case .diagnosticsInbox: "Diagnostics Inbox"
        }
    }

    public var symbol: ClashSymbol {
        switch self {
        case .root: .wrenchAndScrewdriver
        case .activity: .waveformPathEcg
        case .connections: .listTriangle
        case .requests: .listBulletRectanglePortrait
        case .logs: .textAlignleft
        case .networkQuality: .speedometer
        case .stun: .arrowTriangleSwap
        case .dnsQuery: .magnifyingglass
        case .proxyShare: .network
        case .runtime: .cpu
        case .providers: .shippingbox
        case .diagnosticsInbox: .docTextMagnifyingglass
        }
    }

    public var accent: ClashAccentRole {
        switch self {
        case .root: .blue
        case .activity: .cyan
        case .connections: .cyan
        case .requests: .pink
        case .logs: .purple
        case .networkQuality: .orange
        case .stun: .green
        case .dnsQuery: .teal
        case .proxyShare: .orange
        case .runtime: .indigo
        case .providers: .orange
        case .diagnosticsInbox: .purple
        }
    }
}
