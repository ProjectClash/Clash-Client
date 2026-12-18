import Foundation

 
 
 
 
 
public enum ClashProxyOfflineReading {
     
    public static let untestable = "offline-untestable"

    public static func isUntestable(_ category: String) -> Bool {
        category == untestable
    }
}
