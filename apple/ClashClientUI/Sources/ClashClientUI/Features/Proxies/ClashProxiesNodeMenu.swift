import Foundation

 
 
 
public enum ClashProxiesNodeMenuItem: String, CaseIterable, Equatable, Sendable {
    case use
    case pinToTop
    case unpinFromTop
    case testLatency
    case viewDetails
    case editNode
    case copyYAML
    case remove
    case deleteNode
}

public enum ClashProxiesNodeMenu {
     
     
     
     
     
     
     
     
    public static func items(choosable: Bool, onTop: Bool? = nil, measures: Bool, isNode: Bool, isEditable: Bool,
                             isSelfBuilt: Bool, isRemovable: Bool = true,
                             page: ClashProxiesConfigurationPage?) -> [ClashProxiesNodeMenuItem] {
        let pinning = onTop.map { [onTopItem($0)] } ?? []
        guard let page, page.offersNodeRemoval else { return pinning + (isEditable ? [.editNode] : []) }
        var items: [ClashProxiesNodeMenuItem] = []
        if choosable { items.append(.use) }
        items += pinning
        if measures { items.append(.testLatency) }
        if isNode { items.append(.viewDetails) }
        if isEditable { items.append(.editNode) }
        if isNode { items.append(.copyYAML) }
        if isNode, isRemovable { items.append(.remove) }
        if isNode, isSelfBuilt { items.append(.deleteNode) }
        return items
    }

     
    public static func onTopItem(_ isOnTop: Bool) -> ClashProxiesNodeMenuItem {
        isOnTop ? .unpinFromTop : .pinToTop
    }

    public static func title(_ item: ClashProxiesNodeMenuItem, configurationName: String) -> ClashDisplayText {
        switch item {
        case .use: .copy("Use")
        case .pinToTop: .copy("Pin to Top")
        case .unpinFromTop: .copy("Unpin from Top")
        case .testLatency: .copy("Test Latency")
        case .viewDetails: .copy("View Details")
        case .editNode: .copy("Edit Node…")
        case .copyYAML: .copy("Copy YAML")
        case .remove: .format("Remove from “%@”", [configurationName])
        case .deleteNode: .copy("Delete Node")
        }
    }
}
