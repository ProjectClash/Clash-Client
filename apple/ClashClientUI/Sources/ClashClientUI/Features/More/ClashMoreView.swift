import SwiftUI

 
 
 
 
 
 
public struct ClashMoreView<Icon: View, DestinationContent: View>: View {
    private let snapshot: AppleClientSnapshot
     
     
    @Binding private var destination: AppleClientDestination
    private let presentationClass: ClashPresentationClass
    private let palette: ClashProductPalette
    private let icon: (ClashSymbol) -> Icon
    private let destinationContent:
        (AppleClientDestination) -> DestinationContent
    private let omitting: Set<AppleClientDestination>
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
     
     
    private let attentionAction: (String) -> Void

    public init(
        snapshot: AppleClientSnapshot,
        destination: Binding<AppleClientDestination>,
        presentationClass: ClashPresentationClass,
        palette: ClashProductPalette,
        omitting: Set<AppleClientDestination> = [],
        attentionAction: @escaping (String) -> Void = { _ in },
        @ViewBuilder icon: @escaping (ClashSymbol) -> Icon,
        @ViewBuilder destinationContent: @escaping (
            AppleClientDestination
        ) -> DestinationContent
    ) {
        self.snapshot = snapshot
        _destination = destination
        self.presentationClass = presentationClass
        self.palette = palette
        self.omitting = omitting
        self.attentionAction = attentionAction
        self.icon = icon
        self.destinationContent = destinationContent
    }

    var sections: [ClashMoreSection] {
        ClashMoreCatalog.page(
            omitting: omitting,
            showsDeveloper: snapshot.more.showsDeveloperDestination,
            showsNetworkMode: snapshot.more.networkModeEnabled != nil
        )
    }

    public var body: some View {
        ClashProductRootPage(
            palette: palette,
            accessibilityIdentifier: "more.root",
            hostsSelfDrawnCards: true,
            maximumContentWidth: ClashProductCardMetrics.pageMaximumWidth
        ) {
            if let attention = snapshot.more.attention {
                attentionSection(attention)
            }
            ForEach(sections) { section in
                ClashProductPageSection(heading: section.heading) {
                    if !section.rows.isEmpty {
                        rowsCard(section.rows)
                    }
                    if !section.cards.isEmpty {
                        ClashCardGrid(items: section.cards, card: toolCard)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("more.section.\(section.title)")
            }
        }
        .background(deepLink)
    }

     

    private func rowsCard(_ rows: [AppleClientDestination]) -> some View {
        ClashProductCard(palette: palette, presentationClass: presentationClass) {
            VStack(spacing: 0) {
                ForEach(rows, id: \.self) { row in
                    if row != rows.first {
                        Divider()
                            .padding(.leading, ClashProductCardMetrics.dividerInset(for: dynamicTypeSize))
                            .padding(.trailing, ClashProductCardMetrics.rowInset)
                    }
                    if let item = ClashMoreItem(row) {
                        link(to: row, item) {
                            ClashProductDestinationRow(
                                title: .copy(item.title),
                                 
                                value: row == .utilities(.activity) ? snapshot.utilities.activityValue : nil,
                                symbol: item.symbol,
                                tint: item.accent.color,
                                presentationClass: presentationClass,
                                icon: icon
                            )
                        }
                    }
                }
            }
        }
    }

     
     
     
    @ViewBuilder
    private func toolCard(_ tool: AppleClientDestination) -> some View {
        if let item = ClashMoreItem(tool) {
            if ClashProductCard<EmptyView>.wearsSystemMaterial(for: presentationClass) {
                link(to: tool, item) {
                    ClashProductCard(palette: palette, presentationClass: presentationClass, isInteractive: true) {
                        toolFace(item)
                    }
                }
            } else {
                ClashProductCard(palette: palette, presentationClass: presentationClass, isInteractive: true) {
                    link(to: tool, item) { toolFace(item) }
                }
            }
        }
    }

    private func toolFace(_ item: ClashMoreItem) -> some View {
        ClashProductDestinationCard(
            title: .copy(item.title),
            symbol: item.symbol,
            tint: item.accent.color,
            icon: icon
        )
    }

    @ViewBuilder
    private func link<Label: View>(
        to page: AppleClientDestination,
        _ item: ClashMoreItem,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Group {
            if ClashHubNavigationPolicy.usesSelection(for: presentationClass) {
                Button { destination = page } label: { label() }
            } else {
                 
                 
                 
                 
                 
                 
                NavigationLink {
                    ClashLazyView {
                        destinationContent(page)
                    }
                     
                     
                     
                     
                     
                    .clashNativePushBoundary()
                } label: {
                    label()
                }
            }
        }
         
         
        .buttonStyle(ClashPushRowButtonStyle(labelFillsTheRow: true))
        .accessibilityIdentifier(item.identifier)
    }

     

     
     
     
     
     
     
     
    @ViewBuilder
    private var deepLink: some View {
        if presentationClass == .compactTouch {
            ClashRoutedViewDestination(isPresented: deepLinkBinding) {
                if let page = ClashMoreDeepLink.presented(for: destination) {
                    destinationContent(page)
                }
            }
            .opacity(0)
        }
    }

     
     
     
     
     
     
     
     
    private var deepLinkBinding: Binding<Bool> {
        Binding(
            get: { ClashMoreDeepLink.presented(for: destination) != nil },
            set: { presented in
                guard !presented,
                      ClashMoreDeepLink.presented(for: destination) != nil
                else { return }
                destination = ClashMoreDeepLink.dismissed
            }
        )
    }

     

     
     
     
     
    private func attentionSection(_ attention: ClashMoreAttention) -> some View {
        ClashProductPageSection(heading: "Needs Attention") {
            ClashProductCard(palette: palette, presentationClass: presentationClass) {
                VStack(alignment: .leading, spacing: ClashTheme.Spacing.compact) {
                    HStack(alignment: .top, spacing: ClashTheme.Spacing.compact) {
                        icon(attention.emphasised ? .exclamationmarkTriangle : .infoCircle)
                        Text(clash: attention.message)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: ClashTheme.Spacing.row) {
                        ForEach(attention.actions) { action in
                            Button(role: action.destructive ? .destructive : nil) {
                                attentionAction(action.id)
                            } label: {
                                Text(clash: action.title)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("more.legacy-settings-action.\(action.id)")
                        }
                    }
                }
                .padding(ClashTheme.Spacing.standard)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("more.legacy-settings")
            }
        }
    }
}
