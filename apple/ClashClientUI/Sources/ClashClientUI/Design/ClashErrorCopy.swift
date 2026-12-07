import ClashClientKit
import Foundation

 
 
 
 
 
public protocol ClashAuthoredError: Error {
    var displayText: ClashDisplayText { get }
}

 
public enum ClashErrorCopy {
     
     
     
     
     
     
    public static func text(_ error: Error) -> ClashDisplayText {
        if let authored = error as? ClashAuthoredError { return authored.displayText }
        if !(type(of: error) is NSError.Type),
           let description = (error as? LocalizedError)?.errorDescription, !description.isEmpty {
            return .copy(description)
        }
        return .verbatim(error.localizedDescription)
    }

     
    public static func message(_ error: Error, locale: Locale) -> String {
        ClashCopy.string(for: text(error), locale: locale)
    }
}

extension ConfigurationLibraryError: ClashAuthoredError {
    public var displayText: ClashDisplayText { .copy(copyKey) }
}

 
 
 
extension ConfigurationRuleGroupError: ClashAuthoredError {
    public var displayText: ClashDisplayText {
        switch self {
        case .nameRequired: .copy("Group name is required.")
        case .duplicate(let name): .format("Group name is already in use: %@", [name])
        case .cycle(let name): .format("Groups cannot refer back to themselves: %@", [name])
        case .inUse(let name): .format("Change references to this group before deleting it: %@", [name])
        case .typeRequired: .copy("Choose a type to use this group.")
        case .unreadable(let name): .format("The group “%@” can’t be read. Its contents were left unchanged.", [name])
        case .unreadableAt(let place): .format("Group %@ can’t be read. Its contents were left unchanged.", [String(place)])
        case .untyped(let name, _): .format("The group “%@” has no type.", [name])
        }
    }

     
     
     
     
    public func sourceText(line: Int?) -> ClashDisplayText {
        guard case .untyped(let name, _) = self, let line else { return displayText }
        return .format("Line %@: the group “%@” has no type.", [String(line), name])
    }
}
