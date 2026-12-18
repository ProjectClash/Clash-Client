import SwiftUI

 
 
 
 
struct ClashCardGrid<Item: Hashable, Card: View>: View {
     
    static var wideWidth: CGFloat { 640 }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let items: [Item]
    @ViewBuilder let card: (Item) -> Card

     
     
    var body: AnyView {
        if dynamicTypeSize.isAccessibilitySize { return AnyView(rows(of: 1)) }
        if items.count > 2, #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            return AnyView(ViewThatFits(in: .horizontal) {
                rows(of: 4)
                    .frame(minWidth: Self.wideWidth, idealWidth: Self.wideWidth, maxWidth: .infinity)
                rows(of: 2)
            })
        }
        return AnyView(rows(of: 2))
    }

    private func rows(of columns: Int) -> some View {
        VStack(spacing: ClashTheme.Spacing.cardGap) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                HStack(spacing: ClashTheme.Spacing.cardGap) {
                    ForEach(items[start..<min(start + columns, items.count)], id: \.self) { item in
                        card(item)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                     
                     
                    ForEach(0..<max(0, start + columns - items.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
