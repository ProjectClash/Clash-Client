import ClashClientUI
import SwiftUI

 
 
 
 
 
 
 
 
 
public enum ClashMacConfigurationCenterSegment: Int, CaseIterable, Identifiable, Sendable {
    case configurations, nodes, rules, scripts

    public var id: Int { rawValue }

     
     
    public var title: String {
        switch self {
        case .configurations: "Configurations"
        case .nodes: "Node Library"
        case .rules: "Rule Library"
        case .scripts: "Override Library"
        }
    }

    public var identifier: String {
        switch self {
        case .configurations: "configurations"
        case .nodes: "nodes"
        case .rules: "rules"
        case .scripts: "scripts"
        }
    }
}
