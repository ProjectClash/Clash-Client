#if os(iOS)
import ClashClientUI
import SwiftUI

 
 
 
 
 
struct EgressRoutesPage: View {
    @ObservedObject var model: EgressRoutesModel
     
     
    let groupName: (String) -> String
    let nodeName: (String) -> String
     
     
    let close: () -> Void

     
     
     
    @State private var unfolded: Set<String> = []

    var body: some View {
        List {
            ForEach(model.cards) { card in
                Section {
                    if card.state != .reject {
                        header(card)
                    }
                    if !card.folds || unfolded.contains(unfoldKey(card)) {
                        ForEach(card.routes) { route in
                            row(route)
                        }
                    } else {
                        Text(clash: .verbatim(card.routes.map(routeName).joined(separator: " · ")))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .clashInsetGroupedListStyle()
        .clashPageTitle(.copy("External IP"))
        .clashToolbarUnlessInPanel {
            ToolbarItem(placement: .primaryAction) {
                 
                 
                ControlGroup {
                    Button {
                        model.refresh()
                    } label: {
                        Label("Refresh", systemImage: ClashSymbol.arrowClockwise.name)
                    }
                }
                .clashReaderControlGroupStyle()
                .accessibilityIdentifier("egressRoutes.refresh")
            }
        }
        .refreshable { model.refresh() }
         
         
        .clashOnScreen { onScreen in
            if onScreen { model.appear() } else { model.disappear() }
        }
        .onChange(of: model.shouldClose) { shouldClose in
            if shouldClose { close() }
        }
        .accessibilityIdentifier("egressRoutes.page")
    }

     

    @ViewBuilder
    private func header(_ card: EgressExitCard) -> some View {
        if card.folds {
            Button {
                if unfolded.contains(unfoldKey(card)) {
                    unfolded.remove(unfoldKey(card))
                } else {
                    unfolded.insert(unfoldKey(card))
                }
            } label: {
                HStack(spacing: ClashTheme.Spacing.row) {
                    headerContent(card)
                    Spacer(minLength: ClashTheme.Spacing.compact)
                    Text(clash: .verbatim(String(card.routes.count)))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                    ClashSymbolImage(symbol: unfolded.contains(unfoldKey(card)) ? .chevronDown : .chevronForward)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(clash: .verbatim(headerSpeech(card))))
            .accessibilityValue(Text(ClashCopy.key(unfolded.contains(unfoldKey(card)) ? "Expanded" : "Collapsed")))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("egressRoutes.card.header")
        } else {
            headerContent(card)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("egressRoutes.card.header")
        }
    }

    @ViewBuilder
    private func headerContent(_ card: EgressExitCard) -> some View {
        switch card.state {
        case .found(let result):
            VStack(alignment: .leading, spacing: ClashTheme.Spacing.compact) {
                HStack(spacing: ClashTheme.Spacing.compact) {
                    let flag = EgressLookupResult.flagEmoji(countryCode: result.countryCode)
                    if !flag.isEmpty {
                        ClashRegionalFlag.label(flag, pointSize: 20, relativeTo: .title3).font(.title3)
                    }
                    Text(clash: .verbatim(result.address))
                        .font(.title3.weight(.semibold).monospaced())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .textSelection(.enabled)
                }
                if !result.regionAndProvider(in: locale).isEmpty {
                    Text(clash: .verbatim(result.regionAndProvider(in: locale)))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        case .checking:
            Text(ClashCopy.key("Checking…"))
                .foregroundStyle(.secondary)
        case .failed:
            Text(ClashCopy.key("Couldn’t Check the External IP"))
                .foregroundStyle(.secondary)
        case .loadBalance:
            Text(ClashCopy.key("Each connection may use a different route"))
                .foregroundStyle(.secondary)
        case .reject:
            EmptyView()
        }
    }

    private func unfoldKey(_ card: EgressExitCard) -> String {
        card.routes.first?.name ?? ""
    }

     

    private func row(_ route: EgressRoute) -> some View {
        HStack(spacing: ClashTheme.Spacing.row) {
            Text(clash: .verbatim(routeName(route)))
                .lineLimit(1)
            Spacer(minLength: ClashTheme.Spacing.compact)
            trailing(route.trailing)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("egressRoutes.route")
    }

    @ViewBuilder
    private func trailing(_ trailing: EgressRouteTrailing) -> some View {
        switch trailing {
        case .none: EmptyView()
        case .node(let node): Text(clash: .verbatim(nodeName(node)))
        case .direct: Text(ClashCopy.key("Direct"))
        case .reject: Text(ClashCopy.key("Reject"))
        }
    }

     
     
    private func routeName(_ route: EgressRoute) -> String {
        switch route.kind {
        case .group, .loadBalance: return groupName(route.name)
        case .node: return nodeName(route.name)
        case .direct: return ClashCopy.string("Direct", locale: locale)
        case .reject:
             
            return route.terminal == nil ? ClashCopy.string("Reject", locale: locale) : groupName(route.name)
        }
    }

    @Environment(\.locale) private var locale

     
     
    private func headerSpeech(_ card: EgressExitCard) -> String {
        let said: String
        switch card.state {
        case .found(let result):
            let region = result.regionAndProvider(in: locale)
            said = region.isEmpty ? result.address : "\(result.address), \(region)"
        case .checking: said = ClashCopy.string("Checking…", locale: locale)
        case .failed: said = ClashCopy.string("Couldn’t Check the External IP", locale: locale)
        case .loadBalance: said = ClashCopy.string("Each connection may use a different route", locale: locale)
        case .reject: said = ClashCopy.string("Reject", locale: locale)
        }
        return "\(said), \(card.routes.count)"
    }
}
#endif
