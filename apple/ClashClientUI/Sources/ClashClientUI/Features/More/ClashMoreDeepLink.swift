 
 
 
 
 
 
 
 
 
 
 
 
 
public enum ClashMoreDeepLink {
     
     
     
    public static func presented(
        for destination: AppleClientDestination
    ) -> AppleClientDestination? {
        switch destination {
        case .utilities(let tool) where tool != .root: destination
        case .more(let page) where page != .root: destination
        default: nil
        }
    }

     
     
     
    public static let dismissed: AppleClientDestination = .more(.root)
}
