import ClashClientKit
import Foundation

 
 
 
 
 
enum ConfigurationListRead {
    static func library(_ store: ConfigurationLibraryStore) throws -> ConfigurationLibrarySnapshot {


        return try store.snapshot()
    }


}
