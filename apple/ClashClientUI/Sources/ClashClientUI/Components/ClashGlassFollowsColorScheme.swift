import SwiftUI

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
struct ClashGlassFollowsColorScheme: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.id(colorScheme)
    }
}

extension View {
     
    func clashGlassFollowsColorScheme() -> some View {
        modifier(ClashGlassFollowsColorScheme())
    }
}
