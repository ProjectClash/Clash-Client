#if os(macOS)
import ClashClientUI
import ClashMacClient
import SwiftUI

 
 
 
 
 
 
 

 
 
 
struct ClashMacEgressNaming {
    var group: (String) -> String
    var node: (String) -> String

    static let asWritten = ClashMacEgressNaming(group: { $0 }, node: { $0 })
}

 
enum ClashMacEgressStop: Hashable {
    case card(EgressCardID)
    case route(String)
}

enum ClashMacEgressStops {
     
     
    static func hasHeader(_ card: EgressExitCard) -> Bool {
        card.state != .reject
    }

     
    static func shows(_ card: EgressExitCard, expanded: Set<EgressCardID>) -> Bool {
         
        !hasHeader(card) || !card.folds || expanded.contains(card.id)
    }

     
     
    static func order(_ cards: [EgressExitCard], expanded: Set<EgressCardID>) -> [ClashMacEgressStop] {
        cards.flatMap { card -> [ClashMacEgressStop] in
            (hasHeader(card) ? [.card(card.id)] : [])
                + (shows(card, expanded: expanded) ? card.routes.map { .route($0.name) } : [])
        }
    }

     
     
     
    static func successor(of stop: ClashMacEgressStop, remembered: [ClashMacEgressStop: [String]],
                          in cards: [EgressExitCard], expanded: Set<EgressCardID>) -> ClashMacEgressStop? {
        guard let first = remembered[stop]?.first,
              let card = cards.first(where: { $0.routes.contains { $0.name == first } }) else { return nil }
        if case .route(let name) = stop, shows(card, expanded: expanded) { return .route(name) }
        if hasHeader(card) { return .card(card.id) }
        return card.routes.first.map { .route($0.name) }
    }

     
     
    static func detail(_ result: EgressLookupResult, in locale: Locale) -> String {
        result.regionAndProvider(in: locale)
    }

     
    static func texts(_ route: EgressRoute, naming: ClashMacEgressNaming) -> (title: ClashDisplayText, trailing: ClashDisplayText?) {
         
        let trailing: ClashDisplayText?
        switch route.trailing {
        case .none: trailing = nil
        case .node(let node): trailing = .verbatim(naming.node(node))
        case .direct: trailing = .copy("Direct")
        case .reject: trailing = .copy("Reject")
        }
        switch route.kind {
        case .group, .loadBalance:
            return (.verbatim(naming.group(route.name)), trailing)
        case .node:
            return (.verbatim(naming.node(route.name)), trailing)
        case .direct:
            return (.copy("Direct"), trailing)
        case .reject:
             
             
            return (route.terminal == nil ? .copy("Reject") : .verbatim(naming.group(route.name)), trailing)
        }
    }
}

 
 
final class ClashMacEgressStopMemory {
    private(set) var routes: [ClashMacEgressStop: [String]] = [:]

    func remember(_ cards: [EgressExitCard]) {
        for card in cards {
            routes[.card(card.id)] = card.routes.map(\.name)
            for route in card.routes { routes[.route(route.name)] = [route.name] }
        }
    }
}
 
 
 
struct ClashMacExternalIPRoutesPage: View {
    @ObservedObject var model: EgressRoutesModel
    var naming: ClashMacEgressNaming = .asWritten
     
     
     
    var onScreen: (@MainActor (Bool) -> Void)? = nil
     
     
    @State private var expanded: Set<EgressCardID> = []
    @State private var memory = ClashMacEgressStopMemory()
    @Environment(\.locale) private var locale

    var body: some View {
        let cards = model.cards
        let stops = ClashMacEgressStops.order(cards, expanded: expanded)
        ScrollViewReader { scroller in
            List {
                 
                Color.clear
                    .frame(height: ClashTheme.Spacing.standard)
                    .clashMacPlainRow()
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    if index > 0 {
                        Color.clear
                            .frame(height: ClashTheme.Spacing.standard)
                            .clashMacPlainRow()
                    }
                    box(card)
                }
                Color.clear
                    .frame(height: ClashTheme.Spacing.section)
                    .clashMacPlainRow()
            }
             
             
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .environment(\.clashMacGroupedList, true)
            .modifier(ClashMacHardTopEdge())
             
             
             
             
            .clashKeyboardCursor(
                order: { ClashMacEgressStops.order(model.cards, expanded: expanded).map(AnyHashable.init) },
                follows: AnyHashable(stops),
                successor: { stop in
                    (stop.base as? ClashMacEgressStop).flatMap {
                        ClashMacEgressStops.successor(of: $0, remembered: memory.routes, in: model.cards, expanded: expanded)
                    }.map(AnyHashable.init)
                },
                scrollTo: { scroller.scrollTo($0) }
            )
            .accessibilityIdentifier("externalIP.routes")
        }
        .navigationTitle(Text(clash: .copy("External IP")))
        .clashToolbarUnlessInPanel {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.refresh()
                } label: {
                    Label {
                        Text(clash: .copy("Refresh"))
                    } icon: {
                        Image(systemName: ClashSymbol.arrowClockwise.rawValue)
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
                .help(Text(clash: .copy("Refresh")))
                .accessibilityIdentifier("externalIP.routes.refresh")
            }
        }
         
         
        .clashOnScreen { onScreen in
            if onScreen { memory.remember(model.cards) }
             
             
            if self.onScreen != nil {
                self.onScreen?(onScreen)
            } else if onScreen {
                model.appear()
            } else {
                model.disappear()
            }
        }
        .onChange(of: cards) { memory.remember($0) }
         
         
         
         
        .clashMacPopsWhenGone(model.shouldClose, read: true, kind: "externalIP.routes")
    }

     
    @ViewBuilder
    private func box(_ card: EgressExitCard) -> some View {
        let hasHeader = ClashMacEgressStops.hasHeader(card)
        let routes = ClashMacEgressStops.shows(card, expanded: expanded) ? card.routes : []
        if hasHeader {
            header(card, open: !routes.isEmpty)
                .id(ClashMacEgressStop.card(card.id))
                .clashKeyboardCursorRow(
                    AnyHashable(ClashMacEgressStop.card(card.id)),
                    open: card.folds ? { toggle(card.id) } : nil,
                    fold: card.folds ? { open in setExpanded(card.id, open) } : nil
                )
                .clashMacGroupRow(first: true, last: routes.isEmpty)
        }
        ForEach(Array(routes.enumerated()), id: \.element.id) { index, route in
            row(route)
                .id(ClashMacEgressStop.route(route.name))
                .clashKeyboardCursorRow(AnyHashable(ClashMacEgressStop.route(route.name)))
                .clashMacGroupRow(first: !hasHeader && index == 0, last: index == routes.count - 1)
        }
    }

     
     
    private func header(_ card: EgressExitCard, open: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: ClashTheme.Spacing.tight) {
                if card.folds {
                    ClashMacFoldButton(isExpanded: expansion(card.id), title: Self.headerLabel(card))
                }
                headline(card)
                Spacer(minLength: ClashTheme.Spacing.standard)
                if card.folds {
                    Text(verbatim: "\(card.routes.count)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            if card.folds, !open {
                 
                Text(verbatim: card.routes.map { ClashMacEgressStops.texts($0, naming: naming).title.resolved(locale: locale) }.joined(separator: " · "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if card.folds { toggle(card.id) } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(card.folds ? .isButton : [])
        .accessibilityValue(card.folds ? Text(clash: .copy(open ? "Expanded" : "Collapsed")) : Text(verbatim: ""))
    }

    @ViewBuilder
    private func headline(_ card: EgressExitCard) -> some View {
        switch card.state {
        case .checking:
            Text(clash: .copy("Checking…")).foregroundStyle(.secondary)
        case .found(let result):
            HStack(spacing: ClashTheme.Spacing.tight) {
                let flag = EgressLookupResult.flagEmoji(countryCode: result.countryCode)
                if !flag.isEmpty { Text(verbatim: flag) }
                 
                Text(verbatim: result.address)
                    .font(.body.monospaced())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                let detail = ClashMacEgressStops.detail(result, in: locale)
                if !detail.isEmpty {
                    Text(verbatim: detail)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        case .failed:
            Text(clash: ClashFeedbackCopy.couldNotCheckExternalIP).foregroundStyle(.secondary)
        case .loadBalance:
            Text(clash: .copy("Each connection may use a different route")).foregroundStyle(.secondary)
        case .reject:
            EmptyView()
        }
    }

     
    private static func headerLabel(_ card: EgressExitCard) -> String {
        if case .found(let result) = card.state { return result.address }
        return ""
    }

    private func row(_ route: EgressRoute) -> some View {
        let texts = ClashMacEgressStops.texts(route, naming: naming)
        return HStack(spacing: ClashTheme.Spacing.standard) {
            Text(clash: texts.title)
                .lineLimit(1)
            Spacer(minLength: ClashTheme.Spacing.standard)
            if let trailing = texts.trailing {
                Text(clash: trailing)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func expansion(_ id: EgressCardID) -> Binding<Bool> {
        Binding(get: { expanded.contains(id) }, set: { setExpanded(id, $0) })
    }

    private func toggle(_ id: EgressCardID) {
        setExpanded(id, !expanded.contains(id))
    }

    private func setExpanded(_ id: EgressCardID, _ open: Bool) {
        withAnimation(.easeInOut(duration: 0.15)) {
            if open { expanded.insert(id) } else { expanded.remove(id) }
        }
    }
}
#endif
