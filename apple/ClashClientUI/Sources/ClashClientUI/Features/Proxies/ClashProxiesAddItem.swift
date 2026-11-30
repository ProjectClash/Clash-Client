import Foundation

 
 
public enum ClashProxiesAddItem: String, CaseIterable, Codable, Equatable, Sendable {
     
    case addNodeSource
     
    case addFromShareLink
     
    case newNode
     
    case newProxyChain

    public var title: ClashDisplayText {
        switch self {
        case .addNodeSource: .copy("Add Node Source…")
        case .addFromShareLink: .copy("Add from a Share Link…")
        case .newNode: .copy("New Node…")
        case .newProxyChain: .copy("New Proxy Chain…")
        }
    }
}

 
 
 
 
 
public enum ClashProxiesEmptyAdd: Equatable, Sendable {
    case plusMenu([ClashProxiesAddItem])
    case addCard
    case none

    public static func offer(for page: ClashProxiesConfigurationPage?) -> ClashProxiesEmptyAdd {
        if let items = page?.addItems, !items.isEmpty { return .plusMenu(items) }
        return page?.offersAddNodes == true ? .addCard : .none
    }
}
