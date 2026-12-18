import Combine
import SwiftUI

private struct ClashRegularRootScrollsContentKey: EnvironmentKey {
    static let defaultValue = false
}

 
 
 
 
 
 
struct ClashScrollRequestKey: EnvironmentKey {
     
     
    static let defaultValue: ClashScrollRequest? = nil
}

 
 
 
 
 
public struct ClashScrollRequest: @unchecked Sendable, Equatable {
     
     
     
    private let token: UUID
    private let perform: (AnyHashable, UnitPoint) -> Void

    init(token: UUID = UUID(), perform: @escaping (AnyHashable, UnitPoint) -> Void) {
        self.token = token
        self.perform = perform
    }

     
    public func callAsFunction(_ id: AnyHashable) {
        perform(id, .top)
    }

     
    public func callAsFunction(_ id: AnyHashable, anchor: UnitPoint) {
        perform(id, anchor)
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.token == b.token
    }
}

struct ClashShellDrawsRootHeadingKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    internal var clashScrollToID: ClashScrollRequest? {
        get { self[ClashScrollRequestKey.self] }
        set { self[ClashScrollRequestKey.self] = newValue }
    }
}

private struct ClashRegularRootLargeTitleKey: EnvironmentKey {
    static let defaultValue: ClashRootLargeTitle.Value? = nil
}

 
 
 
 
 
 
 
 
 
 
 
enum ClashRootLargeTitle {
    typealias Value = ClashDisplayText

     
     
    static func published(_ heading: ClashDisplayText) -> Value {
        heading
    }

     
    static func drawn(_ value: Value) -> ClashDisplayText {
        value
    }
}

private struct ClashRegularShellOwnsCanvasKey: EnvironmentKey {
    static let defaultValue = false
}

 
 
 
 
 
 
 
 
 
private struct ClashRegularRootIsActiveKey: EnvironmentKey {
    static let defaultValue = true
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
public final class ClashLatencyPulseGate: @unchecked Sendable, Equatable {
    public var isOpen = true
     
     
     
     
     
     
     
    public let opened = PassthroughSubject<Void, Never>()
     
     
     
     
    public let closed = PassthroughSubject<Void, Never>()
    public init() {}

     
    public func setOpen(_ open: Bool) {
        let wasOpen = isOpen
        isOpen = open
        if open, !wasOpen { opened.send() }
        if !open, wasOpen { closed.send() }
    }

     
     
     
     
     
     
     
    public static func == (a: ClashLatencyPulseGate, b: ClashLatencyPulseGate) -> Bool {
        a === b
    }
}

private struct ClashLatencyPulseGateKey: EnvironmentKey {
     
     
    static let defaultValue: ClashLatencyPulseGate? = nil
}

 
 
 
 
 
 
 
 
 
@MainActor
public final class ClashRegularRootChannels: ObservableObject {
    @Published public var searchText = ""
    @Published public var foldCommand = 0
     
     
     
    @Published public var contentGeneration = 0
    @Published public var isActive = true
     
     
     
     
     
    public let latencyPulseGate = ClashLatencyPulseGate()
     
     
     
    public var uiTransitionSink: (() -> Void)?
     
     
     
     
     
     
     
     
    @Published public var openGroup = ClashRootOpenGroupSignal()
    @Published public var displayPreferences = ClashRootDisplaySignal()
     
     
     
     
    @Published public var editsInPlace = false

    public init() {}

     
     
     
     
    public func requestOpenGroup(
        _ name: String,
        opening: ClashRootOpenGroupSignal.Opening = .browsing
    ) {
        openGroup = ClashRootOpenGroupSignal(
            token: openGroup.token &+ 1,
            group: name,
            opening: opening
        )
    }

     
     
     
     
     
     
    public func requestBrowsing() {
        openGroup = ClashRootOpenGroupSignal(
            token: openGroup.token &+ 1,
            group: nil,
            opening: .browsing
        )
    }

     
     
     
     
     
     
     
     
    public func requestDisplayPreferences(
        _ value: ClashProxiesDisplayPreferences
    ) {
        displayPreferences = ClashRootDisplaySignal(
            token: displayPreferences.token &+ 1,
            preferences: value
        )
    }
}

 
 
public struct ClashRootOpenGroupSignal: Equatable, Sendable {
     
     
     
    public enum Opening: Equatable, Hashable, Sendable {
         
        case browsing
         
         
        case choosingInGlobal
    }

    public var token = 0
    public var group: String?
    public var opening: Opening = .browsing

    public init(token: Int = 0, group: String? = nil, opening: Opening = .browsing) {
        self.token = token
        self.group = group
        self.opening = opening
    }
}

 
 
public struct ClashRootDisplaySignal: Equatable, Sendable {
    public var token = 0
    public var preferences: ClashProxiesDisplayPreferences?

    public init(
        token: Int = 0,
        preferences: ClashProxiesDisplayPreferences? = nil
    ) {
        self.token = token
        self.preferences = preferences
    }
}

private struct ClashRegularRootOpenGroupKey: EnvironmentKey {
    static let defaultValue = ClashRootOpenGroupSignal()
}

private struct ClashRegularRootDisplayKey: EnvironmentKey {
    static let defaultValue = ClashRootDisplaySignal()
}

 
 
 
 
 
 
private struct ClashHostedInRootPoolKey: EnvironmentKey {
    static let defaultValue = false
}

 
 
 
public struct ClashPooledRootFeed: View {
    @ObservedObject private var channels: ClashRegularRootChannels
    private let foldStateSink: ClashBoolSink?
     
     
    private let background: Color
    private let build: () -> AnyView

    public init(
        channels: ClashRegularRootChannels,
        foldStateSink: ClashBoolSink? = nil,
        background: Color,
        build: @escaping () -> AnyView
    ) {
        self.channels = channels
        self.foldStateSink = foldStateSink
        self.background = background
        self.build = build
    }

    public var body: some View {
         
         
         
         
         
        ClashRegularDetailNavigationFrame(background: background) {
            fed
        }
    }

    private var fed: some View {
        build()
            .environment(\.clashRegularRootSearchText, channels.searchText)
            .environment(\.clashRegularRootFoldCommand, channels.foldCommand)
            .environment(\.clashRegularRootFoldStateSink, foldStateSink)
            .environment(\.clashRegularRootIsActive, channels.isActive)
            .environment(\.clashLatencyPulseGate, channels.latencyPulseGate)
            .environment(\.clashRegularRootOpenGroup, channels.openGroup)
            .environment(
                \.clashRegularRootDisplayPreferences, channels.displayPreferences
            )
            .environment(\.clashRegularRootEditsInPlace, channels.editsInPlace)
            .environment(\.clashHostedInRootPool, true)
             
             
             
             
             
             
             
            .environment(\.clashRegularRootScrollsContent, false)
            .environment(\.clashRegularRootLargeTitle, nil)
            .environment(\.clashShellDrawsRootHeading, true)
            .environment(\.clashRegularShellOwnsCanvas, true)
    }
}

 
 
 
 
 
 
 
 
 
 
private struct ClashPageDrawsOwnCardsKey: EnvironmentKey {
    static let defaultValue = false
}

 
 
 
 
 
 
 
private struct ClashRegularRootSearchTextKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

 
 
 
private struct ClashRegularRootEditsInPlaceKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

 
 
 
 
 
 
private struct ClashRegularRootFoldCommandKey: EnvironmentKey {
    static let defaultValue = 0
}

 
 
private struct ClashRegularRootFoldStateSinkKey: EnvironmentKey {
     
     
    nonisolated(unsafe) static let defaultValue: ClashBoolSink? = nil
}

 
 
 
 
public struct ClashBoolSink: Equatable {
    private let token: UUID
    private let sink: (Bool) -> Void

    public init(token: UUID = UUID(), _ sink: @escaping (Bool) -> Void) {
        self.token = token
        self.sink = sink
    }

    public func callAsFunction(_ value: Bool) {
        sink(value)
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.token == b.token
    }
}

extension EnvironmentValues {
    var clashRegularRootScrollsContent: Bool {
        get { self[ClashRegularRootScrollsContentKey.self] }
        set { self[ClashRegularRootScrollsContentKey.self] = newValue }
    }

    var clashPageDrawsOwnCards: Bool {
        get { self[ClashPageDrawsOwnCardsKey.self] }
        set { self[ClashPageDrawsOwnCardsKey.self] = newValue }
    }

    public var clashRegularRootIsActive: Bool {
        get { self[ClashRegularRootIsActiveKey.self] }
        set { self[ClashRegularRootIsActiveKey.self] = newValue }
    }

    public var clashLatencyPulseGate: ClashLatencyPulseGate? {
        get { self[ClashLatencyPulseGateKey.self] }
        set { self[ClashLatencyPulseGateKey.self] = newValue }
    }

    public var clashRegularRootOpenGroup: ClashRootOpenGroupSignal {
        get { self[ClashRegularRootOpenGroupKey.self] }
        set { self[ClashRegularRootOpenGroupKey.self] = newValue }
    }

    public var clashRegularRootDisplayPreferences: ClashRootDisplaySignal {
        get { self[ClashRegularRootDisplayKey.self] }
        set { self[ClashRegularRootDisplayKey.self] = newValue }
    }

    public var clashHostedInRootPool: Bool {
        get { self[ClashHostedInRootPoolKey.self] }
        set { self[ClashHostedInRootPoolKey.self] = newValue }
    }

    public var clashRegularRootSearchText: String? {
        get { self[ClashRegularRootSearchTextKey.self] }
        set { self[ClashRegularRootSearchTextKey.self] = newValue }
    }

    public var clashRegularRootEditsInPlace: Bool? {
        get { self[ClashRegularRootEditsInPlaceKey.self] }
        set { self[ClashRegularRootEditsInPlaceKey.self] = newValue }
    }

    public var clashRegularRootFoldCommand: Int {
        get { self[ClashRegularRootFoldCommandKey.self] }
        set { self[ClashRegularRootFoldCommandKey.self] = newValue }
    }

    public var clashRegularRootFoldStateSink: ClashBoolSink? {
        get { self[ClashRegularRootFoldStateSinkKey.self] }
        set { self[ClashRegularRootFoldStateSinkKey.self] = newValue }
    }

    var clashRegularRootLargeTitle: ClashRootLargeTitle.Value? {
        get { self[ClashRegularRootLargeTitleKey.self] }
        set { self[ClashRegularRootLargeTitleKey.self] = newValue }
    }

     
     
     
     
     
     
    var clashShellDrawsRootHeading: Bool {
        get { self[ClashShellDrawsRootHeadingKey.self] }
        set { self[ClashShellDrawsRootHeadingKey.self] = newValue }
    }

    var clashRegularShellOwnsCanvas: Bool {
        get { self[ClashRegularShellOwnsCanvasKey.self] }
        set { self[ClashRegularShellOwnsCanvasKey.self] = newValue }
    }
}

 
 
 
 
 
 
 
public struct ClashRegularRootTopVisibilityPreferenceKey: PreferenceKey {
    public static let defaultValue = true

    public static func reduce(
        value: inout Bool,
        nextValue: () -> Bool
    ) {
        value = value && nextValue()
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
public struct ClashProductDestinationPresentation: Equatable, Sendable {
    public let title: ClashDisplayText
    public let subtitle: ClashDisplayText
    public let badge: ClashDisplayText?

    public init(
        title: ClashDisplayText,
        subtitle: ClashDisplayText,
        badge: ClashDisplayText? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
    }
}

 
 
 
 
 
struct ClashProductRootPage<Content: View>: View {
    @Environment(\.clashRegularRootScrollsContent)
    private var regularShellScrollsContent
    @Environment(\.clashRegularRootLargeTitle)
    private var regularRootLargeTitle
    @Environment(\.clashRegularShellOwnsCanvas)
    private var regularShellOwnsCanvas
    @State private var isScrollTopVisible = true
     
    @State private var scrollRequestToken = UUID()

    let palette: ClashProductPalette
    let accessibilityIdentifier: String
     
     
     
     
     
     
     
     
     
     
     
    let hostsSelfDrawnCards: Bool
     
     
    let maximumContentWidth: CGFloat?
    let content: Content

    init(
        palette: ClashProductPalette,
        accessibilityIdentifier: String,
        hostsSelfDrawnCards: Bool = false,
        maximumContentWidth: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.palette = palette
        self.accessibilityIdentifier = accessibilityIdentifier
        self.hostsSelfDrawnCards = hostsSelfDrawnCards
        self.maximumContentWidth = maximumContentWidth
        self.content = content()
    }

    var body: some View {
        let _ = ClashPerf.count("root.page.body")
        Group {
            if regularShellScrollsContent {
                productContent
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(accessibilityIdentifier)
            } else {
                internallyScrollingContent
            }
        }
         
         
        .environment(\.clashPageDrawsOwnCards, hostsSelfDrawnCards)
        .background(rootCanvas)
    }

    @ViewBuilder
    private var productContent: some View {
         
         
         
         
        if ClashPlatformLayout.pageUsesSystemSettingsIdiom,
           !hostsSelfDrawnCards,
           #available(iOS 16.0, macOS 13.0, *) {
            VStack(alignment: .leading, spacing: 0) {
                alignedLargeTitle
                    .padding(.horizontal, ClashTheme.Spacing.standard)
                    .padding(.top, ClashTheme.Spacing.section)
                Form { content }
                    .formStyle(.grouped)
                    .environment(\.defaultMinListRowHeight, 0)
                     
                     
                     
                    .scrollContentBackground(.hidden)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: ClashTheme.Spacing.section) {
                alignedLargeTitle
                content
            }
            .frame(maxWidth: maximumContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, ClashTheme.Layout.cardHorizontalInset)
            .padding(.vertical, ClashTheme.Spacing.section)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var internallyScrollingContent: some View {
        ScrollViewReader { proxy in
            scrollingBody
                .environment(
                    \.clashScrollToID,
                    ClashScrollRequest(token: scrollRequestToken) { id, anchor in
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(id, anchor: anchor)
                        }
                    }
                )
        }
    }

    @ViewBuilder
    private var scrollingBody: some View {
        if ClashPlatformLayout.pageUsesSystemSettingsIdiom,
           !hostsSelfDrawnCards {
             
             
             
             
             
            productContent
        } else if #available(iOS 18.0, macOS 15.0, tvOS 18.0, *) {
            ScrollView {
                productContent
            }
            .onScrollGeometryChange(for: String.self) { geo in
                "content=\(Int(geo.contentSize.height)) off=\(Int(geo.contentOffset.y)) view=\(Int(geo.containerSize.height))"
            } action: { old, new in
                guard old != new else { return }
                ClashScrollGeoProbe.emit(new, id: accessibilityIdentifier)
            }
            .onScrollPhaseChange { _, newPhase in
                if newPhase.isScrolling {
                    isScrollTopVisible = false
                }
            }
            .accessibilityIdentifier(accessibilityIdentifier)
            .preference(
                key: ClashRegularRootTopVisibilityPreferenceKey.self,
                value: isScrollTopVisible
            )
        } else {
            ScrollView {
                productContent
            }
            .accessibilityIdentifier(accessibilityIdentifier)
            .preference(
                key: ClashRegularRootTopVisibilityPreferenceKey.self,
                value: isScrollTopVisible
            )
        }
    }

    @ViewBuilder
    private var alignedLargeTitle: some View {
        if let title = regularRootLargeTitle {
            largeTitle(title)
        }
    }

    private func largeTitle(_ title: ClashRootLargeTitle.Value) -> some View {
         
         
         
        Text(clash: ClashRootLargeTitle.drawn(title))
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("regular.detail.title")
    }

    @ViewBuilder
    private var rootCanvas: some View {
        if regularShellOwnsCanvas {
            Color.clear
        } else {
            palette.canvas.ignoresSafeArea()
        }
    }
}

public extension View {
     
     
     
     
     
     
     
     
    func clashOwnsProductCanvas() -> some View {
        environment(\.clashRegularShellOwnsCanvas, false)
    }
}

 
 
 
 
 
 
 
struct ClashProductPageSection<Content: View>: View {
    let heading: String?
    let content: Content

    init(heading: String?, @ViewBuilder content: () -> Content) {
        self.heading = heading
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ClashTheme.Spacing.compact) {
            if let heading {
                Text(clash: .copy(heading))
                    .font(Metrics.headingFont)
                    .foregroundStyle(Metrics.headingColor)
                    .padding(.horizontal, Metrics.headingInset)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: ClashTheme.Spacing.cardGap) {
                content
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private typealias Metrics = ClashProductCardMetrics
}

 
 
struct ClashProductCard<Content: View>: View {
    let palette: ClashProductPalette
    let presentationClass: ClashPresentationClass
     
     
     
    let isInteractive: Bool
    let content: Content

    init(
        palette: ClashProductPalette,
        presentationClass: ClashPresentationClass,
        isInteractive: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.palette = palette
        self.presentationClass = presentationClass
        self.isInteractive = isInteractive
        self.content = content()
    }

     
     
     
    var body: AnyView {
        if Self.wearsSystemMaterial(for: presentationClass),
           #available(iOS 26.0, macOS 26.0, tvOS 26.0, *) {
             
             
             
             
            let clipped = content
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: ClashTheme.Radius.liquidGlassCard,
                        style: .continuous
                    )
                )
             
             
             
             
             
            if isInteractive {
                 
                 
                return AnyView(
                    clipped
                        .glassEffect(
                            .regular.interactive(),
                            in: .rect(
                                cornerRadius: ClashTheme.Radius.liquidGlassCard
                            )
                        )
                        .clashGlassFollowsColorScheme()
                )
            }
             
             
            return AnyView(
                clipped.background {
                    Color.clear
                        .glassEffect(
                            .regular,
                            in: .rect(
                                cornerRadius: ClashTheme.Radius.liquidGlassCard
                            )
                        )
                        .clashGlassFollowsColorScheme()
                }
            )
        }
        return AnyView(
            ClashCardSurface(
                fill: palette.card,
                separator: palette.separator,
                cornerRadius: Self.cornerRadius
            ) {
                content
            }
        )
    }

     
     
     
     
     
     
     
     
    static func wearsSystemMaterial(
        for presentationClass: ClashPresentationClass
    ) -> Bool {
        presentationClass != .desktop
            && !ClashPlatformLayout.pageUsesSystemSettingsIdiom
            && ClashPlatformLayout.touchCardWearsSystemMaterial
    }

    static var cornerRadius: CGFloat {
        ClashPlatformLayout.pageUsesSystemSettingsIdiom
            ? ClashTheme.MacOS.settingsCardCornerRadius
            : ClashTheme.Radius.groupedSection
    }
}

 
 
 
enum ClashProductCardMetrics {
     
    static var pageMaximumWidth: CGFloat? {
        isMac ? ClashTheme.MacOS.settingsContentMaximumWidth : nil
    }

    private static var isMac: Bool { ClashPlatformLayout.pageUsesSystemSettingsIdiom }

    static var headingFont: Font { isMac ? .headline : .footnote.weight(.semibold) }
    static var headingColor: Color { isMac ? .primary : .secondary }
    static var headingInset: CGFloat { isMac ? ClashTheme.Spacing.cardGap : ClashTheme.Layout.cardHorizontalInset }

     
     
    static var rowInset: CGFloat { isMac ? ClashTheme.Spacing.cardGap : ClashTheme.Spacing.standard }
     
     
    static func dividerInset(for size: DynamicTypeSize) -> CGFloat {
         
         
        if isMac || size.isAccessibilitySize { return rowInset }
        let grown = ClashTheme.Layout.resolvedDestinationRowIconSize * (ClashProductIconWell<EmptyView>.scale(for: size) - 1)
        return rowInset + ClashTheme.Layout.destinationRowDividerInset + grown
    }

     
    static func rowHeight(for presentationClass: ClashPresentationClass) -> CGFloat {
        if isMac { return 44 }
        return presentationClass == .compactTouch ? 52 : 56
    }

    static var cardPadding: EdgeInsets {
        isMac
            ? EdgeInsets(top: 11, leading: 12, bottom: 10, trailing: 12)
            : EdgeInsets(top: 14, leading: 16, bottom: 13, trailing: 16)
    }
    static var cardHeight: CGFloat { isMac ? 78 : 88 }
}

 
 
 
 
struct ClashProductIconWell<Icon: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let tint: Color
    let icon: Icon

    init(tint: Color, @ViewBuilder icon: () -> Icon) {
        self.tint = tint
        self.icon = icon()
    }

    var body: some View {
        let scale = Self.scale(for: dynamicTypeSize)
        ClashIconWell(tint: tint, size: ClashTheme.Layout.resolvedDestinationRowIconSize * scale,
                      cornerRadius: ClashTheme.Radius.icon * scale) {
            icon.dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

     
     
    nonisolated static func scale(for size: DynamicTypeSize) -> CGFloat {
        let body: CGFloat
        switch size {
        case .xSmall, .small, .medium, .large: body = 17
        case .xLarge: body = 19
        case .xxLarge: body = 21
        case .xxxLarge: body = 23
        default: body = 28
        }
        return body / 17
    }
}

 
 
 
struct ClashProductDestinationRow<Icon: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: ClashDisplayText
    let value: ClashDisplayText?
    let symbol: ClashSymbol
    let tint: Color
    let presentationClass: ClashPresentationClass
    let icon: (ClashSymbol) -> Icon

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: ClashTheme.Spacing.compact) {
                    HStack {
                        well
                        Spacer(minLength: ClashTheme.Spacing.standard)
                        chevron
                    }
                    name
                    valueText
                }
            } else {
                HStack(spacing: ClashTheme.Spacing.row) {
                    well
                    name
                    Spacer(minLength: 0)
                    valueText.multilineTextAlignment(.trailing)
                    chevron
                }
            }
        }
        .padding(.vertical, ClashTheme.Spacing.compact)
        .padding(.horizontal, ClashProductCardMetrics.rowInset)
        .frame(
            maxWidth: .infinity,
            minHeight: ClashProductCardMetrics.rowHeight(for: presentationClass),
            alignment: .leading
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var well: some View {
        ClashProductIconWell(tint: tint) {
            icon(symbol).font(.body.weight(.semibold))
        }
    }

    private var name: some View {
        Text(clash: title)
            .font(.body)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var valueText: some View {
        if let value {
            Text(clash: value)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chevron: some View {
        icon(.chevronForward)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

 
 
struct ClashProductDestinationCard<Icon: View>: View {
    let title: ClashDisplayText
    let symbol: ClashSymbol
    let tint: Color
    let icon: (ClashSymbol) -> Icon

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ClashProductIconWell(tint: tint) {
                icon(symbol).font(.body.weight(.semibold))
            }
             
             
            Spacer(minLength: ClashTheme.Spacing.compact)
            Text(clash: title)
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(ClashProductCardMetrics.cardPadding)
        .frame(
            maxWidth: .infinity,
            minHeight: ClashProductCardMetrics.cardHeight,
            maxHeight: .infinity,
            alignment: .topLeading
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

 
 
@MainActor
enum ClashScrollGeoProbe {
    private static var last = Date.distantPast
    static func emit(_ line: String, id: String) {
        let now = Date()
        guard now.timeIntervalSince(last) > 1 else { return }
        last = now
        ClashPerf.emit("scrollgeo \(id) \(line)")
    }
}
