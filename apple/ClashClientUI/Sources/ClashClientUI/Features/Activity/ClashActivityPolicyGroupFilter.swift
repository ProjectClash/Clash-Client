import Foundation

import SwiftUI

 
 
 
 
@MainActor
public final class ClashActivitySearchRequest: ObservableObject {
    @Published public var isPresented = false
    public init() {}
}

private struct ClashActivitySearchKey: EnvironmentKey {
    static let defaultValue: ClashActivitySearchRequest? = nil
}

public extension EnvironmentValues {
    var clashActivitySearch: ClashActivitySearchRequest? {
        get { self[ClashActivitySearchKey.self] }
        set { self[ClashActivitySearchKey.self] = newValue }
    }
}

 
 
public struct ClashActivityPolicyGroupChoice: Equatable, Identifiable, Sendable {
     
    public let id: String
    public let connectionCount: Int
}

public extension ClashActivityProjection {
     
     
     
    static func policyGroups(of connection: ClashActivityConnectionSnapshot) -> ArraySlice<String> {
        connection.chains.count > 1 ? connection.chains.dropFirst() : connection.chains[...]
    }

     
    static func policyGroups(_ values: [ClashActivityConnectionSnapshot]) -> [ClashActivityPolicyGroupChoice] {
        var counts: [String: Int] = [:]
        for connection in values {
            for group in Set(policyGroups(of: connection)) { counts[group, default: 0] += 1 }
        }
        return counts.map { ClashActivityPolicyGroupChoice(id: $0.key, connectionCount: $0.value) }
            .sorted { $0.connectionCount != $1.connectionCount ? $0.connectionCount > $1.connectionCount : $0.id < $1.id }
    }

     
     
     
     
    static func choosing(_ group: String?, in keywords: Set<String>, among groups: Set<String>) -> Set<String> {
        var chosen = keywords.subtracting(groups)
        if let group { chosen.insert(group) }
        return chosen
    }

     
     
     
     
     
    static func rememberedGroups(_ chosen: Set<String>, keywords: Set<String>, listed: Set<String> = []) -> Set<String> {
        chosen.intersection(keywords).union(keywords.intersection(listed))
    }

     
     
    static func connectionsChoosingPolicyGroup(
        _ values: [ClashActivityConnectionSnapshot],
        query: String,
        sort: ClashActivityConnectionSort,
        keywords: Set<String>,
        chosenGroups: Set<String> = []
    ) -> (connections: [ClashActivityConnectionSnapshot], groups: [ClashActivityPolicyGroupChoice]) {
         
         
         
         
         
         
         
         
        var groups = Set(values.flatMap { policyGroups(of: $0) })
        groups.formUnion(chosenGroups.intersection(keywords))
        let chosenGroups = keywords.intersection(groups)
        let chosen = chosenGroups.map { $0.lowercased() }
        let unchosen = connections(values, query: query, sort: sort, keywords: keywords.subtracting(groups), limit: nil)
        let narrowed = chosen.isEmpty ? unchosen : unchosen.filter { connection in
            chosen.allSatisfy { keyword in
                connection.process.lowercased() == keyword
                    || connection.chains.contains { $0.lowercased() == keyword }
            }
        }
         
         
         
         
         
        var listed = policyGroups(unchosen)
        let shown = Set(listed.map(\.id))
        for group in chosenGroups.subtracting(shown).sorted() {
            listed.append(ClashActivityPolicyGroupChoice(id: group, connectionCount: 0))
        }
        return (narrowed, listed)
    }
}
