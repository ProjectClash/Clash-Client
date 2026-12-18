public enum ClashMoreDestination:
    String,
    CaseIterable,
    Codable,
    Hashable,
    Identifiable,
    Sendable
{
    case root
    case geoResources
    case storage
    case onDemand
     
     
    case networkMode
    case tunnel
    case tunnelAndRoutes
    case clientSettings
    case appearance
    case about
    case developer

    public var id: Self { self }

    public var title: String {
        switch self {
        case .root: "More"
        case .geoResources: "Geo Resources"
        case .storage: "Storage"
        case .onDemand: "On Demand"
        case .networkMode: "Mode by Network"
         
         
        case .tunnel: "VPN"
        case .tunnelAndRoutes: "Tunnel & Routes"
        case .clientSettings: "Client Settings"
        case .appearance: "Appearance"
        case .about: "About Clash"
        case .developer: "Developer"
        }
    }

    public var symbol: ClashSymbol {
        switch self {
        case .root: .ellipsisCircle
        case .geoResources: .globeAsiaAustralia
        case .storage: .externaldrive
        case .onDemand: .appBadgeCheckmarkFill
        case .networkMode: .wifi
        case .tunnel: .arrowLeftAndRightSquareFill
        case .tunnelAndRoutes: .globeBadgeChevronBackward
        case .clientSettings: .gearshape
        case .appearance: .circleLefthalfFilled
        case .about: .infoCircle
        case .developer: .wrenchAndScrewdriver
        }
    }

    public var accent: ClashAccentRole {
        switch self {
        case .root: .blue
        case .geoResources: .green
        case .storage: .indigo
        case .onDemand: .cyan
        case .networkMode: .green
        case .tunnel: .blue
        case .tunnelAndRoutes: .teal
        case .clientSettings: .purple
        case .appearance: .indigo
        case .about: .blue
        case .developer: .orange
        }
    }
}

 
public struct ClashMoreSection: Identifiable, Equatable, Sendable {
    public enum ID: String, CaseIterable, Hashable, Sendable {
        case currentSession
        case networkTools
        case settings
        case dataAndResources
        case about
        case development
    }

    public let id: ID
    public let rows: [AppleClientDestination]
    public let cards: [AppleClientDestination]

    public init(
        id: ID,
        rows: [AppleClientDestination] = [],
        cards: [AppleClientDestination] = []
    ) {
        self.id = id
        self.rows = rows
        self.cards = cards
    }

    public var destinations: [AppleClientDestination] { rows + cards }

    public var title: String {
        switch id {
        case .currentSession: "Current Session"
        case .networkTools: "Network Tools"
        case .settings: "Settings"
        case .dataAndResources: "Data & Resources"
        case .about: "About"
        case .development: "Development"
        }
    }

     
    public var heading: String? {
        id == .about ? nil : title
    }
}

public enum ClashMoreCatalog {
     
     
     
     
     
     
     
     
     
    public static let page = [
        ClashMoreSection(
            id: .currentSession,
            rows: [.utilities(.activity)],
            cards: [.utilities(.runtime), .utilities(.providers)]
        ),
        ClashMoreSection(
            id: .networkTools,
            cards: [
                .utilities(.networkQuality), .utilities(.stun),
                .utilities(.dnsQuery), .utilities(.proxyShare),
            ]
        ),
        ClashMoreSection(
            id: .settings,
            rows: [
                .more(.onDemand), .more(.tunnel),
                .more(.clientSettings), .more(.appearance),
            ]
        ),
        ClashMoreSection(
            id: .dataAndResources,
             
             
            rows: [
                .more(.geoResources), .more(.storage),
                .utilities(.diagnosticsInbox),
            ]
        ),
        ClashMoreSection(id: .about, rows: [.more(.about)]),
    ]

     
     
     
    public static let regularHubExcludes: Set<AppleClientDestination> = [
        .utilities(.activity), .more(.about),
    ]

     
     
     
     
    public static func page(
        omitting: Set<AppleClientDestination>,
        showsDeveloper: Bool,
        showsNetworkMode: Bool = false
    ) -> [ClashMoreSection] {
        let groups = showsDeveloper
            ? page + [ClashMoreSection(id: .development, rows: [.more(.developer)])]
            : page
        return groups.compactMap { group in
            let rows = group.rows.flatMap { row in
                showsNetworkMode && row == .more(.onDemand) ? [row, .more(.networkMode)] : [row]
            }
            let left = ClashMoreSection(
                id: group.id,
                rows: rows.filter { !omitting.contains($0) },
                cards: group.cards.filter { !omitting.contains($0) }
            )
            return left.destinations.isEmpty ? nil : left
        }
    }
}

 
struct ClashMoreItem: Equatable {
    let title: String
    let symbol: ClashSymbol
    let accent: ClashAccentRole
    let identifier: String

     
    init?(_ destination: AppleClientDestination) {
        switch destination {
        case .utilities(let tool):
            symbol = tool.symbol
            accent = tool.accent
            identifier = "utilities.\(tool.rawValue)"
        case .more(let page):
            symbol = page.symbol
            accent = page.accent
            identifier = "more.\(page.rawValue)"
        default:
            return nil
        }
        title = destination.title
    }
}
