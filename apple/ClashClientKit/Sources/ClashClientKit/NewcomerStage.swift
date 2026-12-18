import Foundation

 
 
 
 
 
public enum NewcomerStage: Equatable, Sendable {
     
     
     
    case hidden
    case noConfiguration
    case nodesReady(NewcomerNodes)

     
     
     
     
     
    public init(hasOwnConfiguration: Bool, isListRead: Bool, tunnelIsActive: Bool,
                library: ConfigurationLibrarySnapshot?, downloadedNodes: [String: Int] = [:]) {
        guard isListRead, !hasOwnConfiguration, !tunnelIsActive, let library else { self = .hidden; return }
        let sources = library.sourcesWithNodes
        self = sources.isEmpty ? .noConfiguration : .nodesReady(NewcomerNodes(sources: sources.map { source in
            let downloaded = downloadedNodes[source.id] ?? 0
            return .init(source: source, count: source.providerCount > 0 && downloaded == 0 ? nil : source.nodeCount + downloaded)
        }))
    }
}

 
public struct NewcomerNodes: Equatable, Sendable {
    public struct Source: Equatable, Identifiable, Sendable {
        public let source: ConfigurationSourceRecord
         
         
        public let count: Int?
        public var id: String { source.id }
        public init(source: ConfigurationSourceRecord, count: Int?) { self.source = source; self.count = count }
    }

    public let sources: [Source]
    public init(sources: [Source]) { self.sources = sources }

     
    public var named: [Source] { sources.filter { $0.source.origin != .customNodes } }

     
     
    public var own: Int? {
        let own = sources.filter { $0.source.origin == .customNodes }
        return own.isEmpty ? nil : own.reduce(0) { $0 + ($1.count ?? 0) }
    }

     
    public var count: Int? {
        sources.reduce(Int?.some(0)) { total, source in
            guard let total, let count = source.count else { return nil }
            return total + count
        }
    }
}

public extension ConfigurationLibrarySnapshot {
     
     
    var sourcesWithNodes: [ConfigurationSourceRecord] {
        availableSources.filter { $0.suppliesNodes && ($0.nodeCount > 0 || $0.providerCount > 0) }
    }
}

public extension ConfigurationCreationDraft {
     
     
     
    mutating func takeEveryNode(in snapshot: ConfigurationLibrarySnapshot) -> Bool {
        let sources = snapshot.sourcesWithNodes
        guard !sources.isEmpty else { return false }
        selectedSourceIDs = sources.map(\.id)
        selectedRuleID = selectedRuleID ?? ConfigurationBuiltins.basicRuleID
        step = .rules
        return true
    }
}
