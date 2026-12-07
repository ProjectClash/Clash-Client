import ClashClientKit
import ClashClientUI
import ClashMacClient
import Foundation

 
 
 
@MainActor
enum ClashMacSourceDetailReaders {
    static func read(sourceID: String, profiles: ProfilesViewModel, locale: Locale) async throws -> ClashMacSourceReaders {
        guard let store = profiles.configurationLibraryStore else { throw ConfigurationLibraryError.unreadable }
        let configurations = profiles.profiles.map {
            LibraryUsage.Configuration(id: $0.id, name: ProfileRowPresentation.label(for: $0, locale: locale))
        }
        let ownFiles = profiles.ownFileOriginals
        let read = try await Task.detached(priority: .userInitiated) { () throws -> ClashMacSourceReaders? in
            guard let facts = try NodeSourceDetailFacts.read(sourceID: sourceID, configurationID: nil, in: store,
                                                             configurations: configurations, locale: locale,
                                                             ownFiles: ownFiles) else { return nil }
            return ClashMacSourceReaders(uses: facts.uses.map { ClashMacSourceUse(id: $0.id, name: $0.name, how: $0.how) },
                                         deletionNote: facts.deletionNote(locale: locale))
        }.value
         
        return read ?? ClashMacSourceReaders()
    }
}

 
 
 
@MainActor
enum ClashMacSchemeDetailReaders {
     
     
     
    static func deletion(of scheme: ConfigurationRuleScheme, in library: ConfigurationLibrarySnapshot,
                         removal: ConfigurationSchemeDetailSnapshot.RemovalPreview?, locale: Locale) -> ClashMacSchemeDeletion {
        switch ConfigurationSchemeDetailSnapshot.deletion(of: scheme, in: library, removal: removal, locale: locale) {
        case .allowed(let note): .allowed(note: note)
        case .refused(let reason): .refused(reason: reason)
        }
    }

     
     
    static func read(_ scheme: ConfigurationRuleScheme, profiles: ProfilesViewModel, locale: Locale) async -> ClashMacSchemeDeletion? {
        guard let store = profiles.configurationLibraryStore else { return nil }
        let id = scheme.id
        let read = await Task.detached(priority: .userInitiated) { () -> (ConfigurationLibrarySnapshot, ConfigurationSchemeDetailSnapshot.RemovalPreview)? in
            guard let library = try? store.snapshot(),
                  let removal = ConfigurationSchemeDetailSnapshot.removalPreview(of: id, in: store, locale: locale) else { return nil }
            return (library, removal)
        }.value
        guard let read else { return nil }
        return deletion(of: scheme, in: read.0, removal: read.1, locale: locale)
    }
}
