import SwiftUI

 
 
 
 
 
 
public enum ClashAddDoor: CaseIterable, Sendable {
    case node, ruleScheme, module

    public var title: String {
        switch self {
        case .node: "Add Node"
        case .ruleScheme: "Add Rule Scheme"
        case .module: "Add Module"
        }
    }

     
    public var compactTitle: String {
        switch self {
        case .node: "Add Node (Toolbar)"
        case .ruleScheme: "Add Rule Scheme (Toolbar)"
        case .module: "Add Module (Toolbar)"
        }
    }
}

public struct ClashAddDoorLabel: View {
    private let door: ClashAddDoor
#if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
#endif

    public init(_ door: ClashAddDoor) {
        self.door = door
    }

    public var body: some View {
        Text(ClashCopy.key(isCompact ? door.compactTitle : door.title))
    }

    private var isCompact: Bool {
#if os(iOS)
        horizontalSizeClass != .regular
#else
        false
#endif
    }
}
