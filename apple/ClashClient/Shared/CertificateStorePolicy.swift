import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
 
 
enum CertificateStorePolicy {
    static let defaultsKey = "core.certificate-store"

     
     
    static let platform = ""

     
    static let selectable = ["system", "mozilla", "chrome", "none"]

     
     
     
     
    static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func isSelectable(_ value: String) -> Bool {
        selectable.contains(normalized(value))
    }

     
     
     
     
    static func setupValue(forStored stored: String?) -> String? {
        guard let stored, !normalized(stored).isEmpty else { return nil }
        return normalized(stored)
    }

     
     
     
     
     
     
     
     
    static func title(for value: String) -> String {
        switch normalized(value) {
        case "system": "System"
        case "mozilla": "Mozilla bundle"
        case "chrome": "Chrome bundle"
        case "none": "None"
        case platform: "Platform default"
        default: "Unsupported"
        }
    }

     
    static func detail(for value: String) -> String {
        switch normalized(value) {
        case "mozilla", "chrome":
            "Certificates you or your company installed on this device stop working."
        case "none":
            "Trusts no certificates. Choose this only if your profile says which ones to trust."
        case "system":
            "Uses your system’s certificates."
        case platform:
            "Uses your system’s certificates."
        default:
            "This value doesn’t work, and Clash can’t connect with it. Choose another one."
        }
    }
}
