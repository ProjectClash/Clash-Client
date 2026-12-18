import Foundation
import ClashClientUI

 
 
 
 
 
 
 
 
 
enum ProviderNoticeCopy {
     
    static func summary(count: Int) -> ClashDisplayText {
        .format("%@ affected.", [String(count)])
    }

     
     
     
    static func changedList(_ keys: [String], locale: Locale) -> String {
        keys.map { key in
            if key.hasPrefix("payload.") {
                return ClashCopy.format("node %@", locale: locale, String(key.dropFirst("payload.".count)))
            }
            return key
        }.joined(separator: ", ")
    }

     
     
    static func line(for notice: ProviderDefinitionMergeNotice, locale: Locale = .current) -> ClashDisplayText {
        switch notice.reason {
        case .keyConflict(let key, let mineJSON, let theirsJSON):
            return .format(
                "You set %@ to %@; the profile URL now says %@. Yours is kept.",
                [key, mineJSON, theirsJSON]
            )
        case .nameCollision:
            return .copy("The link now has a source with this name too. Your changes were added to it.")
        case .legacyUnfrozen(let differingKeys):
             
             
             
             
            return .format(
                "%@ updates with the link again. What changed: %@. If any of these were your own edits, set them again.",
                [notice.provider, changedList(differingKeys, locale: locale)]
            )
        case .baselineRemoved:
            return .copy("The link no longer has this source, so your changes to it are gone too.")
        case .payloadNodeRemoved(let node):
            return .format(
                "The link no longer has the node %@, so the Dialer Proxy you set for it is gone too.",
                [node]
            )
        }
    }
}
