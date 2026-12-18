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

 
 
 
extension ConfigurationCompositionError: ClashAuthoredError {
    public var displayText: ClashDisplayText {
        if case .duplicateName(_, let name) = self {
            return .format("Two items are both named “%@”. Rename one.", [name])
        }
        return .copy(errorDescription ?? "")
    }
}

extension ConfigurationLibraryError: ClashAuthoredError {
    public var displayText: ClashDisplayText { .copy(copyKey) }
}

 
 
 
extension ConfigurationRuleGroupError: ClashAuthoredError {
    public var displayText: ClashDisplayText {
        switch self {
        case .nameRequired: .copy("Group name is required.")
        case .duplicate(let name): .format("A group named “%@” already exists. Choose another name.", [name])
        case .cycle(let name): .format("“%@” ends up containing itself. Choose other members.", [name])
        case .inUse(let name): .format("“%@” is still in use by a rule or another group. Change that first, then delete it.", [name])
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
