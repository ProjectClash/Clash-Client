import ClashClientKit
import ClashClientUI
import Foundation

 
 
 
 
 
 
 
@MainActor
enum ClashMacNodeLibraryAsk {
     
    static func offer(before: ConfigurationLibrarySnapshot, after: ConfigurationLibrarySnapshot,
                      profiles: ProfilesViewModel, locale: Locale) -> NodeLibraryUseOffer? {
        let configurations = profiles.profiles.map {
            LibraryUsage.Configuration(id: $0.id, name: ProfileRowPresentation.label(for: $0, locale: locale))
        }
        return NodeLibraryUseOffer.offer(before: before, after: after, activeProfileID: profiles.activeProfileID,
                                         profiles: configurations, locale: locale)
    }

     
     
    static func result(_ offer: NodeLibraryUseOffer) -> ClashFeedbackPresentation {
        ClashFeedbackPresentation(kind: .success, title: offer.message, action: .use, actionTitle: offer.accept,
                                  accessibilityIdentifier: "feedback.nodes.use-offer")
    }

     
     
    static func accept(_ offer: NodeLibraryUseOffer, in draft: inout ConfigurationCreationDraft) {
        draft.selectedSourceIDs = ClashMacProxiesRail.sources(draft.selectedSourceIDs, adding: offer.sourceID)
    }
}
