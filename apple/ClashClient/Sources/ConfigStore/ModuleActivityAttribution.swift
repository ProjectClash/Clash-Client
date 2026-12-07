import ClashClientUI
import Foundation

 
 
 
 
 
 
 
 
 
 
struct ModuleActivityAttribution: Equatable, Sendable {
    struct Module: Equatable, Sendable {
        let id: String
        let name: String
         
         
         
        let mitm: ModuleHostList?
        let plainHTTP: ModuleHostList?
    }

     
    let mitm: ModuleHostList
    let plainHTTP: ModuleHostList
     
    let modules: [Module]

     
     
     
    static func read(_ locations: ModuleLocations) -> ModuleActivityAttribution? {
        guard let manifest = ModuleStore.publishedGlobalManifest(locations) else { return nil }
        let irs = manifest.modules.map { module in
            (try? Data(contentsOf: locations.moduleManifest(module.id))).flatMap { data -> ModuleIR? in
                guard ModuleJSON.sha256(data) == module.irSHA256 else { return nil }
                return try? ModuleJSON.decoder().decode(ModuleIR.self, from: data)
            }
        }
         
         
         
        func replaced(after index: Int, _ lines: (ModuleIR) -> [ModuleHostListLine]) -> Bool {
            irs[(index + 1)...].contains { $0.map(lines)?.contains { $0.directive == .replace } ?? false }
        }
        func own(_ id: String, _ lines: [ModuleHostListLine], standardPort: UInt16, replaced: Bool) -> ModuleHostList {
            ModuleHostList.merged([(moduleID: id, lines: replaced ? [] : lines)], standardPort: standardPort)
        }
        let modules = manifest.modules.enumerated().map { index, module -> Module in
            let ir = irs[index]
            return Module(
                id: module.id, name: module.name,
                mitm: ir.map {
                    own(module.id, $0.mitmHostLines, standardPort: ModuleHostList.mitmStandardPort,
                        replaced: replaced(after: index, \.mitmHostLines))
                },
                plainHTTP: ir.map {
                    own(module.id, $0.forceHTTPEngineHostLines, standardPort: ModuleHostList.forceHTTPStandardPort,
                        replaced: replaced(after: index, \.forceHTTPEngineHostLines))
                })
        }
        return ModuleActivityAttribution(mitm: manifest.mitmHosts, plainHTTP: manifest.forceHTTPEngineHosts, modules: modules)
    }

     
     
    static func isEngineHop(_ connection: ClashActivityConnectionSnapshot) -> Bool {
        connection.chains.first.map { ModuleRuntimeNames.engineGeneration(of: $0) != nil } ?? false
    }

     
     
     
     
     
     
     
     
     
    func modules(of connection: ClashActivityConnectionSnapshot) -> [String]? {
        guard Self.isEngineHop(connection) else { return nil }
        guard let judged = Self.judged(connection) else { return [] }
        let byMITM: (merged: ModuleHostList, own: (Module) -> ModuleHostList?) = (mitm, { $0.mitm })
        let byPlainHTTP: (merged: ModuleHostList, own: (Module) -> ModuleHostList?) = (plainHTTP, { $0.plainHTTP })
        let order = judged.port == ModuleHostList.forceHTTPStandardPort ? [byPlainHTTP, byMITM] : [byMITM, byPlainHTTP]
        for list in order where list.merged.includes(judged) {
            var names: [String] = []
            for module in modules where list.own(module)?.includes(judged) == true && !names.contains(module.name) {
                names.append(module.name)
            }
            if names.isEmpty, let entry = list.merged.decision(for: judged),
               let id = list.merged.items.first(where: { $0.entry == entry })?.moduleID,
               let module = modules.first(where: { $0.id == id }) {
                names = [module.name]
            }
            return names
        }
        return []
    }

     
     
     
    static func judged(_ connection: ClashActivityConnectionSnapshot) -> ModuleHostList.Connection? {
        let port = UInt16(connection.destinationPort)
            ?? connection.destination.split(separator: ":").last.flatMap { UInt16($0) }
        guard let port else { return nil }
        var name = connection.host
        while name.hasSuffix(".") { name.removeLast() }
         
         
        if !name.isEmpty, !isAddress(name) {
            return ModuleHostList.Connection(host: name, addressIsIPv6: false, port: port)
        }
        let literal = name.isEmpty ? connection.destinationIP : name
        guard !literal.isEmpty else { return nil }
        return ModuleHostList.Connection(host: nil, addressIsIPv6: literal.contains(":"), address: literal, port: port)
    }

    private static func isAddress(_ text: String) -> Bool {
        if text.contains(":") { return true }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { !$0.isEmpty && $0.count <= 3 && $0.allSatisfy { ("0"..."9").contains($0) } }
    }
}
