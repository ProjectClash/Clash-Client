import SwiftUI
import ClashClientUI

private enum ProfileRoutingDestination: String, Identifiable {
    case coverage
    case rules
    case chains

    var id: String { rawValue }
}

 
 

 
 
 
struct ProfileRouteFocus: Equatable {
    enum Door: Equatable {
        case excludedRoutes, ruleSetRoutes, tunnelAddresses, behavior

         
        var tunKeys: [String] {
            switch self {
            case .excludedRoutes: ["route-exclude-address"]
            case .ruleSetRoutes: ["route-address-set", "route-exclude-address-set"]
            case .tunnelAddresses: ["inet6-address", "loopback-address"].filter { !ConfigurationSectionKeys.isHiddenOnThisPlatform("tun." + $0) }
            case .behavior: ["strict-route", "endpoint-independent-nat", "udp-timeout", "icmp-timeout"]
            }
        }
    }
     
    let door: Door?
    let key: String

    init(door: Door?, key: String) { self.door = door; self.key = key }

    init?(tunKey key: String) {
        guard !ConfigurationSectionKeys.isHiddenOnThisPlatform("tun." + key) else { return nil }
        switch key {
        case "route-address": door = nil
        case "route-exclude-address": door = .excludedRoutes
        case "route-address-set", "route-exclude-address-set": door = .ruleSetRoutes
        case "inet6-address", "loopback-address": door = .tunnelAddresses
        case "strict-route", "endpoint-independent-nat", "udp-timeout", "icmp-timeout": door = .behavior
        default: return nil
        }
        self.key = key
    }
}

 
 
 
private struct ProfileRouteMark: ViewModifier {
    let active: Bool
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .listRowBackground(lit ? Rectangle().fill(.tint.opacity(0.18)) : nil)
            .task {
                guard active else { return }
                lit = true
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                withAnimation(.easeOut(duration: 0.6)) { lit = false }
            }
    }
}

 
 
 
struct ProfileRouteDoorNote {
     
    let scopeFooter: ClashDisplayText?
    let module: String?
     
     
    var deviations: ConfigDeviationReport? = nil
    var deviationFields: [String] = []
    var scope: ClashDisplayText { scopeFooter ?? .copy("These settings apply to every profile.") }
}

private struct ProfileRouteSaveNote: View {
    let note: ProfileRouteDoorNote

    var body: some View {
        Section {
            Label {
                Text(clash: .copy(note.scopeFooter == nil
                    ? "Applies to all your profiles. You may be reconnected."
                    : "Saving may restart the tunnel."))
                    .font(ClashPlatformLayout.pageUsesSystemSettingsIdiom ? ClashMacSettingsType.footnote : .footnote)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: ClashSymbol.checkmarkShieldFill.name)
                    .foregroundStyle(.green)
            }
            .accessibilityIdentifier("profile-route-preset.restart-note")
        } footer: {
            if let module = note.module {
                Text(clash: .format("Module “%@” changes settings in here.", [module]))
                    .accessibilityIdentifier("profile-route-preset.module-note")
            }
        }
        if !note.deviationFields.isEmpty {
            ConfigDeviationSection(report: note.deviations, fields: note.deviationFields,
                                   identifierPrefix: "profile-route-preset.deviation")
        }
    }
}

private enum ProfileRouteCoverageMode: Hashable {
    case profileDefault
    case bypassPrivate
    case custom
}

struct ProfileRoutePresetView: View {
    @Environment(\.clashInsideProductModalPresentation)
    private var insideProductModal
     
     
     
     
     
     
     
     
     
     
    @State private var routingDoor: ClashDoorPayload?

    let profile: Profile
    var ownsNavigationContainer: Bool
     
     
     
    var focus: ProfileRouteFocus? = nil
     
     
    var scopeFooter: ClashDisplayText?
    @State private var isSaving = false
    let save: (ProfileRoutePresetDraft) async throws -> Void

    @Environment(\.locale) private var locale
     
     
     
    @StateObject private var dismiss = ClashDismissHandle()
    @State private var draft: ProfileRoutePresetDraft
     
     
     
    @State private var openedWith: ProfileRoutePresetDraft
    @State private var error = ""
     
     
     
    @State private var deviations: ConfigDeviationReport?
     
     
    @State private var modules: ModuleGlobalManifest?
     
    @State private var markShown = false
     
    private var marked: String? { markShown ? nil : focus?.key }
     
     
    private func doorNote(_ door: ProfileRouteFocus.Door) -> ProfileRouteDoorNote {
        ProfileRouteDoorNote(scopeFooter: scopeFooter, module: routeModule(among: door.tunKeys),
                             deviations: deviations,
                              
                             deviationFields: door.tunKeys.flatMap { ["tun." + $0, "tun." + $0 + "."] })
    }

    init(
        profile: Profile,
        sourceYAML: String? = nil,
        ownsNavigationContainer: Bool = true,
        scopeFooter: ClashDisplayText? = nil,
        focus: ProfileRouteFocus? = nil,
        save: @escaping (ProfileRoutePresetDraft) async throws -> Void
    ) {
        self.profile = profile
        self.ownsNavigationContainer = ownsNavigationContainer
        self.focus = focus
        self.scopeFooter = scopeFooter
        self.save = save
        let seed = ProfileRoutePresetDraft(profile: profile, sourceYAML: sourceYAML)
        _draft = State(initialValue: seed)
        _openedWith = State(initialValue: seed)
    }

     
     
    private var routeModule: String? {
        routeModule(among: ["route-exclude-address", "route-address", "inet6-address", "route-address-set", "route-exclude-address-set"])
    }

     
    private func routeModule(among keys: [String]) -> String? {
        guard let modules else { return nil }
        for key in keys {
            if let note = modules.settingNote(at: ["tun", key], in: .object([("tun", .object([(key, .array([]))]))])) {
                return note.module
            }
        }
        return nil
    }

    var body: some View {
        Group {
            if ownsNavigationContainer {
                ClashFeatureNavigationContainer {
                    content
                        .clashSheetPresentation()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { closePage() }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                 
                                 
                                 
                                 
                                if !insideProductModal { saveButton }
                            }
                        }
                }
                .clashStackNavigationViewStyle()
            } else {
                content
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                             
                            if !insideProductModal { saveButton }
                        }
                    }
            }
        }
        .clashCapturesDismiss(dismiss)
    }

     
     
     
     
    @ViewBuilder
    private var page: some View {
        switch focus?.door {
        case .excludedRoutes?:
            ProfileRouteExcludedRoutesView(routes: $draft.excludedRoutes,
                                           inheritedRoutes: draft.inheritedListBase("tun.route-exclude-address"),
                                           note: doorNote(.excludedRoutes))
        case .ruleSetRoutes?:
            ProfileRouteRuleSetsView(
                included: $draft.includedRouteSets,
                excluded: $draft.excludedRouteSets,
                inheritedIncluded: draft.inheritedListBase("tun.route-address-set"),
                inheritedExcluded: draft.inheritedListBase("tun.route-exclude-address-set"),
                note: doorNote(.ruleSetRoutes)
            )
        case .tunnelAddresses?:
            ProfileTunnelAddressesView(
                ipv6Addresses: $draft.ipv6Addresses,
                loopbackAddresses: $draft.loopbackAddresses,
                inheritedIPv6: draft.inheritedListBase("tun.inet6-address"),
                inheritedLoopback: draft.inheritedListBase("tun.loopback-address"),
                marked: marked,
                note: doorNote(.tunnelAddresses)
            )
        case .behavior?:
            ProfileRouteBehaviorView(draft: $draft, marked: marked, note: doorNote(.behavior))
        case nil:
            overview
        }
    }

    private var overview: some View {
         
         
         
        ClashMacSettingsFormContainer(
            restoreDefaults: restoreDefaults,
            scopeFooter: scopeFooter ?? .copy("These settings apply to every profile.")
        ) {
            Section {
                DNSFieldRows.menuRow(
                    title: "Coverage",
                    value: coverageTitle(coverageMode.wrappedValue),
                    subtitle: coverageSource.sourceLine,
                    identifier: "profile-route-preset.choice"
                ) {
                    Picker("Coverage", selection: coverageMode) {
                        Text(clash: coverageSource.followTitle).tag(ProfileRouteCoverageMode.profileDefault)
                        Text("Bypass Private Networks").tag(ProfileRouteCoverageMode.bypassPrivate)
                        Text("Custom").tag(ProfileRouteCoverageMode.custom)
                    }
                }
                .modifier(ProfileRouteMark(active: marked == "route-address"))

                if coverageMode.wrappedValue == .custom {
                    StringListEditor(
                        items: $draft.customIncludedRoutes,
                        itemTitle: "Address",
                        placeholder: "0.0.0.0/0",
                        validate: routePrefixError,
                        identifier: "profile-route-preset.included-route.add"
                    )
                    .onChange(of: draft.customIncludedRoutes) { routes in
                        draft.preset = .custom(count: routes.count)
                    }
                }
            } footer: {
                Text(clash: .copy(routeFooter))
            }

            Section {
                routeDestination(
                    title: "Excluded Routes",
                    summary: excludedRoutesSummary,
                    identifier: "profile-route-preset.exclusions"
                ) {
                    ProfileRouteExcludedRoutesView(routes: $draft.excludedRoutes, inheritedRoutes: draft.inheritedListBase("tun.route-exclude-address"))
                }

                routeDestination(
                    title: "Rule-Set Routes",
                    summary: ruleSetSummary,
                    identifier: "profile-route-preset.rule-sets"
                ) {
                    ProfileRouteRuleSetsView(
                        included: $draft.includedRouteSets,
                        excluded: $draft.excludedRouteSets,
                        inheritedIncluded: draft.inheritedListBase("tun.route-address-set"),
                        inheritedExcluded: draft.inheritedListBase("tun.route-exclude-address-set")
                    )
                }

                routeDestination(
                    title: "VPN Addresses",
                    summary: addressSummary,
                    identifier: "profile-route-preset.addresses"
                ) {
                    ProfileTunnelAddressesView(
                        ipv6Addresses: $draft.ipv6Addresses,
                        loopbackAddresses: $draft.loopbackAddresses,
                        inheritedIPv6: draft.inheritedListBase("tun.inet6-address"),
                        inheritedLoopback: draft.inheritedListBase("tun.loopback-address")
                    )
                }

                routeDestination(
                    title: "Routing Behavior",
                    summary: behaviorSummary,
                    identifier: "profile-route-preset.behavior"
                ) {
                    ProfileRouteBehaviorView(draft: $draft)
                }
            } header: {
                Text("Advanced")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("These overrides apply to the generated runtime only. The imported profile remains unchanged.")
                    if let module = routeModule {
                        Text(clash: .format("Module “%@” changes settings in here.", [module]))
                            .accessibilityIdentifier("profile-route-preset.module-note")
                    }
                }
            }

            ProfileRouteSaveNote(note: ProfileRouteDoorNote(scopeFooter: scopeFooter, module: nil))

            ConfigDeviationSection(
                report: deviations,
                fields: RunningCoreDeviations.fields(for: [.tunnelAndAddressing]),
                identifierPrefix: "profile-route-preset.deviation"
            )

            if !error.isEmpty {
                Section {
                    ClashStatusMessage(text: .copy(error), kind: .error)
                }
            }
        }
        .clashPageTitle("Tunnel & Routes")
    }

    private var content: some View {
        page
            .task {
                guard focus != nil else { return }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                markShown = true
            }
             
            .safeAreaInset(edge: .bottom) {
                if focus?.door != nil, !error.isEmpty {
                    ClashStatusMessage(text: .copy(error), kind: .error)
                        .padding()
                }
            }
        .task { modules = await ModuleGlobalManifest.published() }
        .task(id: RunningCoreDeviations.taskKey(for: profile)) {
            let profile = profile
            let locale = locale
            deviations = await Task.detached(priority: .userInitiated) {
                RunningCoreDeviations.report(
                    profile: profile,
                    sidecarYAML: RunningCoreDeviations.sidecarYAML(for: profile),
                    locale: locale
                )
            }.value
        }
         
         
        .clashDoorPresenter(
            payload: $routingDoor,
            saving: ClashDoorSaving(
                isDirty: { draft != openedWith },
                save: { completion in Task { completion(await commit()) } },
                discard: { draft = openedWith }
            )
        )
        .clashMacProductModalBar {
            if insideProductModal {
                ClashModalActionBar(
                    primaryTitle: "Save",
                    primaryDisabled: draft == openedWith,
                     
                     
                     
                    primaryHint: draft == openedWith
                        ? "Change something to save it."
                        : nil,
                    onPrimary: persist
                )
            }
        }
         
         
         
         
         
        .clashRegistersDeparture(
            isDirty: draft != openedWith,
            save: { completion in
                Task { completion(await commit()) }
            },
            discard: { draft = openedWith }
        )
        .clashPageProbe("profile-route-preset")
        .accessibilityIdentifier("profile-route-preset.screen")
    }

    private var saveButton: some View {
        ClashSaveButton { persist() }
             
             
             
             
            .disabled(draft == openedWith)
            .accessibilityIdentifier("profile-route-preset.save")
    }

    private var coverageMode: Binding<ProfileRouteCoverageMode> {
        Binding {
            switch draft.preset {
            case .subscription: return .profileDefault
            case .bypassPrivate: return .bypassPrivate
            case .custom: return .custom
            }
        } set: { mode in
            switch mode {
            case .profileDefault:
                draft.preset = .subscription
            case .bypassPrivate:
                draft.preset = .bypassPrivate
            case .custom:
                draft.preset = .custom(count: draft.customIncludedRoutes.count)
            }
        }
    }

     
     
     
     
    private var coverageSource: InheritedList {
        InheritedList(
            base: draft.inheritedListBase("tun.route-address"),
            override: draft.listOverrideState(for: "tun.route-address").isOverridden
                ? draft.customIncludedRoutes : nil,
            upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-address")
        )
    }

    private func coverageTitle(
        _ mode: ProfileRouteCoverageMode
    ) -> ClashDisplayText {
        switch mode {
        case .profileDefault: return "Source default"
        case .bypassPrivate: return "Bypass Private Networks"
        case .custom: return "Custom"
        }
    }

    private func routeDestination<Destination: View>(
        title: String,
        summary: ClashDisplayText,
        identifier: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
         
         
         
         
        let destination = destination()
        return ClashPayloadDoorLink(
            id: identifier,
            title: title,
            selection: $routingDoor
        ) {
            destination
        } label: {
             
             
             
            if ClashPlatformLayout.pageUsesSystemSettingsIdiom {
                ClashMacNavigationRowLabel(
                    .copy(title),
                    subtitle: summary
                )
            } else {
                VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                    Text(clash: .copy(title))
                        .foregroundStyle(.primary)
                    Text(clash: summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier(identifier)
    }

     
     
    private var excludedRoutesSummary: ClashDisplayText {
        let routes = draft.excludedRoutes
        guard routes.isOverridden else { return .copy("Source default") }
        return .format("Override · %@ routes", [ClashCopy.count(routes.values.count, locale: locale)])
    }

    private var ruleSetSummary: ClashDisplayText {
        let overrides = [draft.includedRouteSets, draft.excludedRouteSets]
            .filter(\.isOverridden)
        guard !overrides.isEmpty else { return .copy("Source default") }
        return .format("%@ lists customized · %@ providers", [
            ClashCopy.count(overrides.count, locale: locale),
            ClashCopy.count(overrides.reduce(0) { $0 + $1.values.count }, locale: locale),
        ])
    }

    private var addressSummary: ClashDisplayText {
        #if os(iOS)
        let overrides = [draft.ipv6Addresses]
            .filter(\.isOverridden)
        #else
        let overrides = [draft.ipv6Addresses, draft.loopbackAddresses]
            .filter(\.isOverridden)
        #endif
        guard !overrides.isEmpty else { return .copy("Source default") }
        return .format("%@ lists customized · %@ addresses", [
            ClashCopy.count(overrides.count, locale: locale),
            ClashCopy.count(overrides.reduce(0) { $0 + $1.values.count }, locale: locale),
        ])
    }

    private var behaviorSummary: ClashDisplayText {
        var count = [draft.strictRoute, draft.endpointIndependentNAT]
            .filter { $0 != .profileDefault }.count
        if !draft.udpTimeoutSeconds.isEmpty { count += 1 }
        if !draft.icmpTimeoutSeconds.isEmpty { count += 1 }
        return count == 0
            ? .copy("Source default")
            : .format("%@ settings customized", [ClashCopy.count(count, locale: locale)])
    }

    private var routeFooter: String {
        switch draft.preset {
        case .subscription:
            return "Follow what the profile says."
        case .bypassPrivate:
            return "Everything goes through Clash except your local network."
        case .custom:
            return "Only the addresses you add here go through Clash. Swipe left to delete one."
        }
    }

    private func routePrefixError(_ value: String) -> String? {
        ProfileRoutePresetDraft.isValidRoutePrefix(value)
            ? nil
            : "Enter an IP range, like 192.168.0.0/16."
    }

     
     
     
     
     
    private var restoreDefaults: (() -> Void)? {
        let booleans = ProfileRoutePresetDraft.inheritedKeyPaths
        let lists = ProfileRoutePresetDraft.inheritedListKeyPaths.filter { !ConfigurationSectionKeys.isHiddenOnThisPlatform($0) }
        guard draft.hasOverrides(keyPaths: booleans) || draft.hasListOverrides(keyPaths: lists) else {
            return nil
        }
        return {
            draft = draft.clearingOverrides(keyPaths: booleans)
                .clearingListOverrides(keyPaths: lists)
        }
    }

     
     
     
     
     
    private func persist() { Task { if await commit() { closePage() } } }

     
     
    @discardableResult
    private func commit() async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await save(draft)
            return true
        } catch let bounded as ProfileRoutingDraftError {
            error = bounded.localizedDescription
        } catch {
            self.error = "Couldn’t save. Your earlier settings are still in use."
        }
        return false
    }

     
     
    private func closePage() {
        dismiss.closeModalOrDismiss()
    }
}

private struct ProfileRouteExcludedRoutesView: View {
    @Binding var routes: ProfileStringListOverride
    let inheritedRoutes: InheritedListBase

     
    var note: ProfileRouteDoorNote? = nil

    var body: some View {
        ClashMacSettingsFormContainer(scopeFooter: note?.scope) {
            Section {
                sourcePicker("Excluded Routes", value: $routes, inherited: inheritedRoutes, upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-exclude-address"))
            } footer: {
                Text("Save it empty to exclude nothing.")
            }

            InheritedEntriesSection(
                title: "Excluded Routes",
                state: listState($routes.wrappedValue, inherited: inheritedRoutes,
                                 upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-exclude-address")),
                identifier: "profile-route-inherited.route-exclude-address"
            )

            if routes.isOverridden {
                Section {
                    StringListEditor(
                        items: $routes.values,
                        itemTitle: "Address",
                        placeholder: "192.168.0.0/16",
                        validate: routePrefixError,
                        identifier: "profile-route-preset.excluded-route.add"
                    )
                } header: {
                    Text("Routes Kept Outside Clash")
                }
            }
            if let note { ProfileRouteSaveNote(note: note) }
        }
        
        .clashPageTitle("Excluded Routes")
    }

    private func routePrefixError(_ value: String) -> String? {
        ProfileRoutePresetDraft.isValidRoutePrefix(value)
            ? nil
            : "Enter an IP range, like 192.168.0.0/16."
    }
}

private struct ProfileRouteRuleSetsView: View {
    @Binding var included: ProfileStringListOverride
    @Binding var excluded: ProfileStringListOverride
    let inheritedIncluded: InheritedListBase
    let inheritedExcluded: InheritedListBase

     
    var note: ProfileRouteDoorNote? = nil

    var body: some View {
        ClashMacSettingsFormContainer(scopeFooter: note?.scope) {
            Section {
                sourcePicker("Included Rule Sets", value: $included, inherited: inheritedIncluded, upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-address-set"))
                if included.isOverridden {
                    StringListEditor(
                        items: $included.values,
                        itemTitle: "Rule Set",
                        placeholder: "private-ipcidr",
                        validate: ruleSetError,
                        identifier: "profile-route-preset.included-rule-set.add"
                    )
                }
                InheritedEntriesSection(
                    title: "Included Rule Sets",
                    state: listState($included.wrappedValue, inherited: inheritedIncluded,
                                     upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-address-set")),
                    identifier: "profile-route-inherited.route-address-set"
                )

            } header: {
                Text("Routes Entering Clash")
            }

            Section {
                sourcePicker("Excluded Rule Sets", value: $excluded, inherited: inheritedExcluded, upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-exclude-address-set"))
                if excluded.isOverridden {
                    StringListEditor(
                        items: $excluded.values,
                        itemTitle: "Rule Set",
                        placeholder: "local-ipcidr",
                        validate: ruleSetError,
                        identifier: "profile-route-preset.excluded-rule-set.add"
                    )
                }
                InheritedEntriesSection(
                    title: "Excluded Rule Sets",
                    state: listState($excluded.wrappedValue, inherited: inheritedExcluded,
                                     upstreamDefault: UpstreamListDefault.pinned(for: "tun.route-exclude-address-set")),
                    identifier: "profile-route-inherited.route-exclude-address-set"
                )
            } header: {
                Text("Routes Kept Outside Clash")
            } footer: {
                Text("Enter the names of IP rule sets in this profile. Takes effect when you connect.")
            }
            if let note { ProfileRouteSaveNote(note: note) }
        }
        
        .clashPageTitle("Rule-Set Routes")
    }

    private func ruleSetError(_ value: String) -> String? {
        ProfileRoutePresetDraft.isValidRouteSetName(value)
            ? nil
            : "Enter the name of an IP rule set in this profile."
    }
}

private struct ProfileTunnelAddressesView: View {
    @Binding var ipv6Addresses: ProfileStringListOverride
    @Binding var loopbackAddresses: ProfileStringListOverride
    let inheritedIPv6: InheritedListBase
    let inheritedLoopback: InheritedListBase
     
    var marked: String? = nil

     
    var note: ProfileRouteDoorNote? = nil

    var body: some View {
        ScrollViewReader { proxy in
            ClashMacSettingsFormContainer(scopeFooter: note?.scope) {
                Section {
                    sourcePicker("VPN IPv6 Addresses", value: $ipv6Addresses, inherited: inheritedIPv6, upstreamDefault: UpstreamListDefault.pinned(for: "tun.inet6-address"))
                        .modifier(ProfileRouteMark(active: marked == "inet6-address"))
                        .id("inet6-address")
                    if ipv6Addresses.isOverridden {
                        StringListEditor(
                            items: $ipv6Addresses.values,
                            itemTitle: "Address",
                            placeholder: "fdfe:dcba:9876::1/126",
                            validate: ipv6PrefixError,
                            identifier: "profile-route-preset.ipv6-address.add"
                        )
                    }
                    InheritedEntriesSection(
                        title: "VPN IPv6 Addresses",
                        state: listState($ipv6Addresses.wrappedValue, inherited: inheritedIPv6,
                                         upstreamDefault: UpstreamListDefault.pinned(for: "tun.inet6-address")),
                        identifier: "profile-route-inherited.inet6-address"
                    )
                } footer: {
                    Text("You can usually leave this alone. Fill it in only if your profile says you need to.")
                }

                #if !os(iOS)
                Section {
                    sourcePicker("Loopback Addresses", value: $loopbackAddresses, inherited: inheritedLoopback, upstreamDefault: UpstreamListDefault.pinned(for: "tun.loopback-address"))
                        .modifier(ProfileRouteMark(active: marked == "loopback-address"))
                        .id("loopback-address")
                     
                     
                     
                    if loopbackAddresses.isOverridden {
                        StringListEditor(
                            items: $loopbackAddresses.values,
                            itemTitle: "Address",
                            placeholder: "10.0.0.1",
                            validate: ipAddressError,
                            identifier: "profile-route-preset.loopback-address.add"
                        )
                    }
                    InheritedEntriesSection(
                        title: "Loopback Addresses",
                        state: listState($loopbackAddresses.wrappedValue, inherited: inheritedLoopback,
                                         upstreamDefault: UpstreamListDefault.pinned(for: "tun.loopback-address")),
                        identifier: "profile-route-inherited.loopback-address"
                    )
                } footer: {
                    Text("Enter an IP address, like 192.168.1.1.")
                }
                #endif
                if let note { ProfileRouteSaveNote(note: note) }
            }
             
            .task {
                guard let marked else { return }
                try? await Task.sleep(nanoseconds: 300_000_000)
                withAnimation { proxy.scrollTo(marked, anchor: .center) }
            }
        }
        
        .clashPageTitle("VPN Addresses")
    }

    private func ipv6PrefixError(_ value: String) -> String? {
        ProfileRoutePresetDraft.isValidIPv6Prefix(value)
            ? nil
            : "Enter an IPv6 range, like fd00::1/126."
    }

    private func ipAddressError(_ value: String) -> String? {
        ProfileRoutePresetDraft.isValidIPAddress(value)
            ? nil
            : "Enter an IP address, like 192.168.1.1."
    }
}

private struct ProfileRouteBehaviorView: View {
    @Binding var draft: ProfileRoutePresetDraft
     
    var marked: String? = nil

     
    var note: ProfileRouteDoorNote? = nil

    var body: some View {
        ScrollViewReader { proxy in
            ClashMacSettingsFormContainer(scopeFooter: note?.scope) {
                Section {
                    DNSFieldRows.overrideMenuRow(
                        "Strict Route Enforcement",
                        $draft.strictRoute,
                        inherited: draft.inheritedBase("tun.strict-route"),
                        upstreamDefault: UpstreamBoolDefault.value(for: "tun.strict-route"),
                        identifier: "profile-route-preset.strict-route"
                    )
                    .modifier(ProfileRouteMark(active: marked == "strict-route"))
                        .id("strict-route")
                    DNSFieldRows.overrideMenuRow(
                        "Endpoint-Independent NAT",
                        $draft.endpointIndependentNAT,
                        inherited: draft.inheritedBase("tun.endpoint-independent-nat"),
                        upstreamDefault: UpstreamBoolDefault.value(for: "tun.endpoint-independent-nat"),
                        identifier: "profile-route-preset.endpoint-independent-nat"
                    )
                    .modifier(ProfileRouteMark(active: marked == "endpoint-independent-nat"))
                        .id("endpoint-independent-nat")
                } header: {
                    Text("Routing")
                } footer: {
                    Text("Strict routing keeps traffic from going around Clash. If you’re not sure, leave both as they are.")
                }

                Section {
                    timeoutField(
                        "UDP Session Timeout",
                        text: $draft.udpTimeoutSeconds,
                        inherited: draft.inheritedNumberBase("tun.udp-timeout"),
                        upstreamDefault: UpstreamNumberDefault.pinned(for: "tun.udp-timeout"),
                        identifier: "profile-route-preset.udp-timeout"
                    )
                    .modifier(ProfileRouteMark(active: marked == "udp-timeout"))
                        .id("udp-timeout")
                     
                     
                     
                     
                     
                     
                     
                     
                    OverviewValueRow(title: "ICMP Session Timeout", value: "Answered in the tunnel")
                        .accessibilityIdentifier("profile-route-preset.icmp-timeout")
                        .modifier(ProfileRouteMark(active: marked == "icmp-timeout"))
                        .id("icmp-timeout")
                } header: {
                    Text("Session Timeouts")
                } footer: {
                    Text("Enter seconds, or leave it empty to follow the profile. 0 means the default, not 0 seconds.")
                }
                if let note { ProfileRouteSaveNote(note: note) }
            }
             
            .task {
                guard let marked else { return }
                try? await Task.sleep(nanoseconds: 300_000_000)
                withAnimation { proxy.scrollTo(marked, anchor: .center) }
            }
        }
        
        .clashPageTitle("Routing Behavior")
    }


    private func timeoutField(
        _ title: String,
        text: Binding<String>,
        inherited: InheritedNumberBase,
        upstreamDefault: PinnedDefault<Int>,
        identifier: String
    ) -> some View {
         
         
         
         
        let state = InheritedNumber(
            base: inherited,
            override: Int(text.wrappedValue.trimmingCharacters(in: .whitespaces)),
            upstreamDefault: upstreamDefault
        )
        return VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .firstTextBaseline) {
            Text(clash: .copy(title))
            Spacer(minLength: ClashTheme.Spacing.standard)
             
             
            clashPromptField(state.emptyHint, text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 130)
                .accessibilityIdentifier(identifier)
            if !text.wrappedValue.isEmpty {
                Text("sec")
                    .foregroundStyle(.secondary)
            }
        }
        Text(clash: state.sourceLine)
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

 
 
 
private func listState(
    _ value: ProfileStringListOverride,
    inherited: InheritedListBase,
    upstreamDefault: PinnedDefault<[String]>
) -> InheritedList {
    listState(override: value.isOverridden ? value.values : nil,
              inherited: inherited, upstreamDefault: upstreamDefault)
}

 
 
 
private func sourcePicker(
    _ title: String,
    value: Binding<ProfileStringListOverride>,
    inherited: InheritedListBase,
    upstreamDefault: PinnedDefault<[String]>
) -> some View {
    let state = listState(value.wrappedValue, inherited: inherited, upstreamDefault: upstreamDefault)
    return DNSFieldRows.menuRow(
        title: title,
        value: state.primaryTitle,
        subtitle: state.sourceLine,
        identifier: "profile-route-source.\(title)"
    ) {
        Picker(title, selection: value.isOverridden) {
            Text(clash: state.followTitle).tag(false)
            Text("Override").tag(true)
        }
    }
}

struct ProfileProxyChainsView: View {
    @Environment(\.clashInsideProductModalPresentation)
    private var insideProductModal
     
     
     
     
     
     
     
     
    let profile: Profile
    let ownsNavigationContainer: Bool
    let save: (ProfileProxyChainDraft) throws -> Void
    let savePayloadDialers: (([ProxyPayloadDialerEdit]) throws -> Void)?
     
     
     
    var openCustomNodes: (() -> Void)?
     
     
     
    let measure: ((String) async -> Int?)?

     
    @StateObject private var dismiss = ClashDismissHandle()
    @State private var draft: ProfileProxyChainDraft
    @State private var error = ""
     
     
    @State private var openedWith: ProfileProxyChainDraft?

    @State private var payloadEdits: [ProxyPayloadDialerEdit] = []
    @State private var preparation: ProfileProxyChainPreparation?
    private let rawYAML: String?

    init(
        profile: Profile,
        rawYAML: String?,
        ownsNavigationContainer: Bool = true,
        save: @escaping (ProfileProxyChainDraft) throws -> Void,
        measure: ((String) async -> Int?)? = nil,
        savePayloadDialers: (([ProxyPayloadDialerEdit]) throws -> Void)? = nil,
        openCustomNodes: (() -> Void)? = nil
    ) {
        self.profile = profile
        self.ownsNavigationContainer = ownsNavigationContainer
        self.save = save
        self.savePayloadDialers = savePayloadDialers
        self.measure = measure
        self.openCustomNodes = openCustomNodes
        self.rawYAML = rawYAML
        _draft = State(initialValue: ProfileProxyChainDraft(profile: profile))
        _preparation = State(initialValue: nil)
    }

    var body: some View {
        ClashFeatureNavigationContainer(
            ownsNavigationContainer: ownsNavigationContainer
        ) {
            Group {
                if let preparation {
                    ProfileProxyChainEditor(
                        preparation: preparation,
                        spec: $draft.proxyChain,
                        legacyRelayMigrations: $draft.legacyRelayMigrations,
                        saveError: error,
                        payloadEdits: $payloadEdits,
                        measure: measure,
                        openCustomNodes: openCustomNodes,
                        profileName: profile.label
                    )
                } else {
                    ClashAsyncLoadingView()
                }
            }
            .clashFeaturePresentation(
                ownsNavigationContainer: ownsNavigationContainer
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if ownsNavigationContainer {
                        Button("Cancel") { closePage() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if !insideProductModal {
                        ClashSaveButton { persist() }
                            .accessibilityIdentifier("profile-proxy-chains.save")
                    }
                }
            }
        }
        .task(id: PreparationKey(profile: profile, rawYAML: rawYAML)) {
            await prepare()
        }
        .clashMacProductModalBar {
            if insideProductModal {
                ClashModalActionBar(
                    primaryTitle: "Save",
                    primaryDisabled: draft == (openedWith ?? draft) && payloadEdits.isEmpty,
                    primaryHint: draft == (openedWith ?? draft) && payloadEdits.isEmpty
                        ? "Change something to save it."
                        : nil,
                    onPrimary: persist
                )
            }
        }
         
         
         
         
         
        .clashRegistersDeparture(
             
             
             
             
            isDirty: openedWith.map { draft != $0 } ?? false
                || !payloadEdits.isEmpty,
            save: { completion in
                completion(commit())
            },
            discard: {
                if let openedWith { draft = openedWith }
                payloadEdits = []
            }
        )
        .clashPageProbe("profile-proxy-chains")
        .accessibilityIdentifier("profile-proxy-chains.screen")
        .clashCapturesDismiss(dismiss)
        .onAppear { if openedWith == nil { openedWith = draft } }
    }

    struct PreparationKey: Equatable {
        let profile: Profile
        let rawYAML: String?
         
         
         
        var scripts: ScriptEngine.Caller = .silent
    }

     
     
     
     
     
     
    @MainActor
    static let lastPreparation =
        ClashLastPreparation<PreparationKey, ProfileProxyChainPreparation>()

     
    typealias Maker = @Sendable (Profile, String?, ScriptEngine.Caller) -> ProfileProxyChainPreparation

    @MainActor
    static func prewarm(
        profile: Profile, rawYAML: String?,
        make: @escaping Maker = { ProfileProxyChainPreparation.make(profile: $0, rawYAML: $1, scripts: $2) }
    ) async {
         
         
        guard lastPreparation.value(for: readersKey(profile: profile, rawYAML: rawYAML)) == nil else { return }
        _ = await prepared(PreparationKey(profile: profile, rawYAML: rawYAML), make: make)
    }

    private static func readersKey(profile: Profile, rawYAML: String?) -> PreparationKey {
        PreparationKey(profile: profile, rawYAML: rawYAML, scripts: .surfaced)
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
    @MainActor
    static func preparedForTheReader(
        profile: Profile, rawYAML: String?,
        make: @escaping Maker = { ProfileProxyChainPreparation.make(profile: $0, rawYAML: $1, scripts: $2) }
    ) async -> ProfileProxyChainPreparation {
        let own = readersKey(profile: profile, rawYAML: rawYAML)
        if let settled = lastPreparation.value(for: own) { return settled }
        let quiet = await prepared(PreparationKey(profile: profile, rawYAML: rawYAML), make: make)
        guard quiet.scriptTimedOut else { return quiet }
        if let asking = readersAsk, asking.key == own { return await asking.answer.value }
        let answer = Task { @MainActor in await built(own, make: make) }
        readersAsk = (own, answer)
        let mine = await answer.value
        if readersAsk?.key == own { readersAsk = nil }
        if !mine.scriptTimedOut { lastPreparation.store(mine, for: own) }
        return mine
    }

     
     
    @MainActor
    private static var readersAsk: (key: PreparationKey, answer: Task<ProfileProxyChainPreparation, Never>)?

    @MainActor
    private static func prepared(
        _ key: PreparationKey, make: @escaping Maker
    ) async -> ProfileProxyChainPreparation {
        await lastPreparation.value(for: key) { await built(key, make: make) }
    }

     
    @MainActor
    private static func built(
        _ key: PreparationKey, make: @escaping Maker
    ) async -> ProfileProxyChainPreparation {
        let (profile, rawYAML, scripts) = (key.profile, key.rawYAML, key.scripts)
        let began = DispatchTime.now().uptimeNanoseconds
        let made = await Task.detached(priority: .userInitiated) {
            make(profile, rawYAML, scripts)
        }.value
        ClashPerf.span(
            "chains.prepare",
            milliseconds: Double(
                DispatchTime.now().uptimeNanoseconds - began
            ) / 1_000_000,
            detail: "yamlBytes=\(rawYAML?.utf8.count ?? 0)"
        )
        return made
    }

    @MainActor
    private func prepare() async {
        guard preparation == nil else { return }
        preparation = await Self.preparedForTheReader(profile: profile, rawYAML: rawYAML)
    }

     
     
     
     
     
    private func persist() { if commit() { closePage() } }

    @discardableResult
    private func commit() -> Bool {
        do {
             
             
            if !payloadEdits.isEmpty {
                guard let savePayloadDialers else {
                    throw ProfileProviderDefinitionError.missingDefinition
                }
                try savePayloadDialers(payloadEdits)
                payloadEdits = []
            }
            try save(draft)
            return true
        } catch let bounded as ProfileRoutingDraftError {
            error = bounded.localizedDescription
        } catch let bounded as ProxyChainError {
            error = bounded.localizedDescription
        } catch let bounded as LegacyRelayMigrationError {
            error = bounded.localizedDescription
        } catch let bounded as PipelineError {
            error = bounded.localizedDescription
        } catch {
            self.error = "Couldn’t save. Your earlier settings are still in use."
        }
        return false
    }

     
     
    private func closePage() {
        dismiss.closeModalOrDismiss()
    }
}
