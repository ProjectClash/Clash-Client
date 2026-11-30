import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
 
 
public enum ConfigurationDialerReach {
     
    public struct Dialer: Equatable, Sendable {
        public let node: String
        public let dialer: String

        public init(node: String, dialer: String) {
            self.node = node
            self.dialer = dialer
        }
    }

     
     
    public struct Source: Equatable, Sendable {
        public let id: String
        public let nodes: Set<String>
        public let groups: Set<String>
        public let dialers: [Dialer]

        public init(id: String, nodes: Set<String>, groups: Set<String>, dialers: [Dialer]) {
            self.id = id
            self.nodes = nodes
            self.groups = groups
            self.dialers = dialers
        }

         
        public static func read(id: String, documentJSON: String) throws -> Source {
            let document = try OrderedJSON.topLevel(documentJSON)
            func items(_ key: String) throws -> [OrderedJSON] {
                if case .array(let values)? = try document?.value(key) { return values }
                return []
            }
            func string(_ key: String, of value: OrderedJSON) -> String? {
                if case .string(let text)? = value.topLevelValue(key) { return text }
                return nil
            }
            var nodes = Set<String>(), dialers: [Dialer] = []
            for node in try items("proxies") {
                guard let name = string("name", of: node) else { continue }
                nodes.insert(name)
                if let dialer = string("dialer-proxy", of: node), !dialer.isEmpty {
                    dialers.append(Dialer(node: name, dialer: dialer))
                }
            }
            let groups = Set(try items("proxy-groups").compactMap { string("name", of: $0) })
            return Source(id: id, nodes: nodes, groups: groups, dialers: dialers)
        }
    }

     
     
    public struct Missing: Equatable, Sendable {
        public let node: String
        public let dialer: String
        public let sourceID: String

        public init(node: String, dialer: String, sourceID: String) {
            self.node = node
            self.dialer = dialer
            self.sourceID = sourceID
        }
    }

     
     
     
     
     
    public static func firstMissing(selected: [String], library: [String], skipping: Set<String> = [],
                                    document: (String) -> String?) -> Missing? {
        firstMissing(selected: selected, library: library, skipping: skipping, document: document) { id, text in
            try? Source.read(id: id, documentJSON: text)
        }
    }

    static func firstMissing(selected: [String], library: [String], skipping: Set<String> = [],
                             document: (String) -> String?, read: (String, String) -> Source?) -> Missing? {
        var texts: [String: String] = [:]
        for id in selected { texts[id] = document(id) }
        guard texts.values.contains(where: { $0.contains("\"dialer-proxy\"") }) else { return nil }
        var sources: [String: Source] = [:]
        return firstMissing(selected: selected, library: library, skipping: skipping) { id in
            if let source = sources[id] { return source }
            guard let text = texts[id] ?? document(id), let source = read(id, text) else { return nil }
            sources[id] = source
            return source
        }
    }

     
     
     
     
     
    public static func firstMissing(selected: [String], library: [String], skipping: Set<String> = [],
                                    source: (String) -> Source?) -> Missing? {
        let picked = selected.compactMap(source)
        let reachable = picked.reduce(into: Set<String>()) { $0.formUnion($1.nodes) }
         
         
         
         
         
        let unresolved = picked.filter { !skipping.contains($0.id) }.flatMap { source in
            source.dialers.filter { !ConfigurationComposer.builtins.contains($0.dialer)
                && !reachable.contains($0.dialer) && !source.groups.contains($0.dialer) }
        }
        guard !unresolved.isEmpty else { return nil }
        let others = library.filter { !selected.contains($0) }.compactMap(source)
        let groups = (picked + others).reduce(into: Set<String>()) { $0.formUnion($1.groups) }
        for item in unresolved where !groups.contains(item.dialer) {
            let holders = others.filter { $0.nodes.contains(item.dialer) }
            if holders.count == 1, let holder = holders.first {
                return Missing(node: item.node, dialer: item.dialer, sourceID: holder.id)
            }
        }
        return nil
    }
}
