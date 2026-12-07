import ClashClientKit
import ClashClientUI
import Combine
import SwiftUI

 
public enum ClashMacConfigurationCenterItem: Hashable, Sendable {
    case configuration(Profile.ID)
    case source(String)
    case scheme(String)
     
    case collection(ConfigurationCollection.ID)
     
     
    case script(String)
}

 
 
public enum ClashMacConfigurationRowMenuItem: Equatable, Sendable {
    case openPage, use, update, copyLink, editSource, runtimeConfiguration, duplicate, export, moveUp, moveDown, delete
}

 
 
 
 
 
enum ClashMacConfigurationRowWords {
    static func line(_ profileID: String, in snapshot: ConfigurationLibrarySnapshot, note: ClashDisplayText?,
                     locale: Locale, now: Date) -> ClashDisplayText? {
        guard let recipe = snapshot.recipes.first(where: { $0.id == profileID }) else { return nil }
        let records = recipe.sources.compactMap { pin in snapshot.sources.first { $0.id == pin.id } }
        guard let latest = records.max(by: { $0.updatedAt < $1.updatedAt }) else { return nil }
        var parts = [ConfigurationValueWords.listJoined(records.map { $0.displayLabel(locale: locale) }, locale: locale)]
        if let note { parts.append(ClashCopy.string(for: note, locale: locale)) }
        parts.append(ClashConfigurationSourceCopy.lastUpdated(latest, locale: locale, now: now))
        return .verbatim(parts.joined(separator: " · "))
    }
}

 
public enum ClashMacConfigurationRowMenu {
     
    public struct Facts: Equatable, Sendable {
        public var isCurrent: Bool
         
        public var hasProfileURL: Bool
         
        public var canEditSource: Bool
         
        public var canOpenRuntimePreview: Bool
         
        public var canDuplicate: Bool
         
        public var configurationCount: Int

        public init(isCurrent: Bool, hasProfileURL: Bool, canEditSource: Bool, canOpenRuntimePreview: Bool,
                    canDuplicate: Bool, configurationCount: Int) {
            self.isCurrent = isCurrent
            self.hasProfileURL = hasProfileURL
            self.canEditSource = canEditSource
            self.canOpenRuntimePreview = canOpenRuntimePreview
            self.canDuplicate = canDuplicate
            self.configurationCount = configurationCount
        }

        public init(profile: ClashProfileSnapshot, hasProfileURL: Bool, configurationCount: Int) {
            self.init(isCurrent: profile.isCurrent, hasProfileURL: hasProfileURL, canEditSource: profile.canEditSource,
                      canOpenRuntimePreview: profile.canOpenRuntimePreview, canDuplicate: profile.canDuplicate,
                      configurationCount: configurationCount)
        }
    }

     
     
     
     
    public static func items(for facts: Facts) -> [ClashMacConfigurationRowMenuItem] {
        var items: [ClashMacConfigurationRowMenuItem] = [.openPage]
        if !facts.isCurrent { items.append(.use) }
        if facts.hasProfileURL { items += [.update, .copyLink] }
        if facts.canEditSource { items.append(.editSource) }
        if facts.canOpenRuntimePreview { items.append(.runtimeConfiguration) }
        if facts.canDuplicate { items.append(.duplicate) }
        items.append(.export)
        if facts.configurationCount > 1 { items += [.moveUp, .moveDown] }
        items.append(.delete)
        return items
    }

     
    static func group(_ item: ClashMacConfigurationRowMenuItem) -> Int {
        switch item {
        case .openPage, .use: 0
        case .update, .copyLink: 1
        case .editSource, .runtimeConfiguration, .duplicate, .export: 2
        case .moveUp, .moveDown: 3
        case .delete: 4
        }
    }
}

 
public struct ClashMacConfigurationCenterListActions {
     
     
     
    public var addConfiguration: @MainActor () -> Void
    public var addSource: @MainActor (ClashMacSourceImportSheet.Tab) -> Void
    public var addScheme: @MainActor (ClashMacSourceImportSheet.Tab) -> Void
     
    public var addChain: @MainActor () -> Void = {}
     
     
     
    public var createNode: @MainActor () -> Void = {}
     
    public var backupPage: (@MainActor () -> AnyView)? = nil
     
    public var modulesPage: (@MainActor () -> AnyView)? = nil
     
    public var modulesValue: ClashDisplayText = "Off"
     
     
     
    public var libraryPage: (@MainActor (ClashMacConfigurationCenterSegment) -> AnyView)? = nil
     
     
    public var overrideScriptCount: (@MainActor () async -> Int)? = nil
    public var overrideScriptChanges: [Notification.Name] = []
     
     
     
     
    public var listReadFailure: ClashDisplayText? = nil
    public var retryListRead: @MainActor () -> Void = {}
     
     
    public var addCardLeads = false
     
     
     
     
     
    public var adoptsListPush: (@MainActor (@escaping @MainActor (ClashMacConfigurationCenterSegment?, ClashMacConfigurationCenterItem?) -> Void) -> Void)? = nil
    public var activate: @MainActor (Profile.ID) -> Void
    public var delete: @MainActor (ClashMacConfigurationCenterItem) -> Void
     
    public var reorder: (@MainActor ([Profile.ID]) -> Void)? = nil
     
     
    public var updateConfiguration: (@MainActor (Profile.ID) -> Void)? = nil
    public var copyProfileURL: (@MainActor (Profile.ID) -> Void)? = nil
     
     
     
    public var copySourceLink: (@MainActor (String) -> Void)? = nil
    public var hasProfileURL: @MainActor (Profile.ID) -> Bool = { _ in false }
     
    public var hasLegacyProfileURLs: Bool = false
     
    public var statusMessage: ClashDisplayText? = nil
     
    public var failure: (message: ClashDisplayText, canRetry: Bool)? = nil
    public var retryFailure: @MainActor () -> Void = {}
     
     
     
    public var editScheme: (@MainActor (String) -> Void)? = nil
     
     
     
     
    public var editSource: (@MainActor (Profile.ID) -> Void)? = nil
    public var openRuntimeConfiguration: (@MainActor (Profile.ID) -> Void)? = nil
    public var duplicate: (@MainActor (Profile.ID) async throws -> String)? = nil
    public var export: (@MainActor (Profile.ID) -> Void)? = nil

    public init(
        addConfiguration: @escaping @MainActor () -> Void,
        addSource: @escaping @MainActor (ClashMacSourceImportSheet.Tab) -> Void,
        addScheme: @escaping @MainActor (ClashMacSourceImportSheet.Tab) -> Void,
        activate: @escaping @MainActor (Profile.ID) -> Void,
        delete: @escaping @MainActor (ClashMacConfigurationCenterItem) -> Void
    ) {
        self.addConfiguration = addConfiguration
        self.addSource = addSource
        self.addScheme = addScheme
        self.activate = activate
        self.delete = delete
    }

    public static var unavailable: Self {
        Self(addConfiguration: {}, addSource: { _ in }, addScheme: { _ in }, activate: { _ in }, delete: { _ in })
    }
}

 
 
 
 
 
 
 
public struct ClashMacConfigurationCenterListPage<Detail: View>: View {
    private let segment: ClashMacConfigurationCenterSegment
    @ObservedObject private var model: ClashMacConfigurationLibraryModel
    private let profiles: [ClashProfileSnapshot]
    @Binding private var pendingDelete: ClashMacConfigurationCenterItem?
    private let actions: ClashMacConfigurationCenterListActions
     
     
     
     
    private let quickAdd: ((ClashMacConfigurationCenterSegment) -> AnyView)?
    private let detail: (ClashMacConfigurationCenterItem) -> Detail
     
     
     
    @Binding private var pendingPush: ClashMacConfigurationCenterItem?
     
     
    @Binding private var pendingModules: Bool
     
     
     
    @Binding private var pendingLibrary: ClashMacConfigurationCenterSegment?
    @Environment(\.clashPushRoute) private var pushRoute

    public init(
        segment: ClashMacConfigurationCenterSegment,
        model: ClashMacConfigurationLibraryModel,
        profiles: [ClashProfileSnapshot],
        pendingDelete: Binding<ClashMacConfigurationCenterItem?> = .constant(nil),
        pendingPush: Binding<ClashMacConfigurationCenterItem?> = .constant(nil),
        pendingModules: Binding<Bool> = .constant(false),
        pendingLibrary: Binding<ClashMacConfigurationCenterSegment?> = .constant(nil),
        actions: ClashMacConfigurationCenterListActions,
        quickAdd: ((ClashMacConfigurationCenterSegment) -> AnyView)? = nil,
        @ViewBuilder detail: @escaping (ClashMacConfigurationCenterItem) -> Detail
    ) {
        self.segment = segment
        self.model = model
        self.profiles = profiles
        _pendingDelete = pendingDelete
        _pendingPush = pendingPush
        _pendingModules = pendingModules
        _pendingLibrary = pendingLibrary
        self.actions = actions
        self.quickAdd = quickAdd
        self.detail = detail
    }

     
     
     
    private func pushFromTheWindow(_ library: ClashMacConfigurationCenterSegment?, _ item: ClashMacConfigurationCenterItem?) {
        guard let pushRoute else { return }
        let detail = self.detail
        let pushItem = {
            guard let item else { return }
            let token = UUID()
            ClashViewRouteRegistry.set(token, ownership: .oneShot, onReturn: {}) { AnyView(detail(item)) }
            pushRoute(ClashViewRoute(id: token))
        }
        guard let library, library != .configurations, let libraryPage = actions.libraryPage else { return pushItem() }
        let token = UUID()
        ClashViewRouteRegistry.set(token, ownership: .oneShot, onReturn: {}) { libraryPage(library) }
        pushRoute(ClashViewRoute(id: token))
        DispatchQueue.main.async { MainActor.assumeIsolated { pushItem() } }
    }

     
     
     
     
     
    private func pushPendingSoon() {
        DispatchQueue.main.async { MainActor.assumeIsolated { pushPending() } }
    }

     
    private func pushPending() {
        pushPendingModules()
        if pushPendingLibrary() {
             
             
             
             
             
             
             
            libraryPushInFlight = true
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    libraryPushInFlight = false
                    pushPendingItem()
                }
            }
        } else if !libraryPushInFlight {
            pushPendingItem()
        }
    }

    private func pushPendingItem() {
        guard let item = pendingPush, let pushRoute else { return }
        pendingPush = nil
        let token = UUID()
        let detail = self.detail
        ClashViewRouteRegistry.set(token, ownership: .oneShot, onReturn: {}) { AnyView(detail(item)) }
        pushRoute(ClashViewRoute(id: token))
    }

     
    private func pushPendingModules() {
        guard pendingModules, segment == .configurations, let pushRoute else { return }
        pendingModules = false
        guard let modulesPage = actions.modulesPage else { return }
        let token = UUID()
        ClashViewRouteRegistry.set(token, ownership: .oneShot, onReturn: {}) { modulesPage() }
        pushRoute(ClashViewRoute(id: token))
    }

     
    private func pushPendingLibrary() -> Bool {
        guard let library = pendingLibrary, segment == .configurations, let pushRoute else { return false }
        pendingLibrary = nil
        guard library != .configurations, let libraryPage = actions.libraryPage else { return false }
        let token = UUID()
        ClashViewRouteRegistry.set(token, ownership: .oneShot, onReturn: {}) { libraryPage(library) }
        pushRoute(ClashViewRoute(id: token))
        return true
    }

     
     
    private var rowsShownAtOnce: Int { 24 }
    @State private var expandedShelves: Set<String> = []
    @State private var expandedNodeSets: Set<String> = []
    @State private var expandedRuleSets: Set<String> = []
     
     
    @State private var duplicating = false
     
    @State private var overrideScripts = 0
     
     
    @State private var libraryPushInFlight = false
    @Environment(\.locale) private var locale
    @Environment(\.clashFeedback) private var feedback

    public var body: some View {
         
         
         
         
         
         
         
         
        ScrollViewReader { scroller in
            List {
                 
                Color.clear
                    .frame(height: ClashTheme.Spacing.standard)
                    .clashMacPlainRow()
                switch segment {
                case .configurations: configurationRows
                 
                 
                 
                case .nodes: if let failure = model.readFailure { readFailureRow(failure) } else { sourceRows }
                case .rules: if let failure = model.readFailure { readFailureRow(failure) } else { schemeRows }
                 
                 
                 
                case .scripts: EmptyView()
                }
                Color.clear
                    .frame(height: ClashTheme.Spacing.section)
                    .clashMacPlainRow()
            }
             
             
             
             
             
             
             
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .environment(\.clashMacGroupedList, true)
            .modifier(ClashMacHardTopEdge())
             
             
             
            .clashListRetainsRowSelection()
             
             
            .clashKeyboardCursor(order: { cursorOrder }) { scroller.scrollTo(Self.cursorRow(of: $0)) }
             
             
             
            .modifier(ClashMacCenterListIdentifier(segment: segment))
             
             
             
             
        }
        .alert(
            Text(clash: .copy("Update Conflict")),
            isPresented: Binding(get: { model.ruleConflictSourceID != nil }, set: { if !$0 { model.dismissRuleConflict() } }),
             
             
             
             
            presenting: model.ruleConflictSourceID
        ) { id in
             
             
            Button(role: .destructive) {
                model.dismissRuleConflict()
                Task { _ = await model.updateSourceSaying(id, replacingRules: true) }
            } label: {
                Text(clash: .copy("Use Profile URL Rules"))
            }
            .accessibilityIdentifier("configuration-center.update-conflict.replace")
            Button(role: .cancel) { model.dismissRuleConflict() } label: { Text(clash: .copy("Cancel")) }
                .accessibilityIdentifier("configuration-center.update-conflict.cancel")
        } message: { _ in
            Text(clash: .copy("Your rule edits conflict with this update. Use the profile URL rules to replace your edits, or cancel to keep the current profile. You can copy your rule scheme before updating."))
        }
         
         
         
         
        .onAppear {
            if segment == .configurations { actions.adoptsListPush?(pushFromTheWindow) }
            pushPendingSoon()
        }
        .onChange(of: pendingPush) { _ in pushPendingSoon() }
        .onChange(of: pendingModules) { _ in pushPendingSoon() }
        .onChange(of: pendingLibrary) { _ in pushPendingSoon() }
    }

     
     
     
     
    private var updateIssuesLine: String? {
        let issues = model.snapshot.updateIssues ?? []
        guard !issues.isEmpty else { return nil }
        let names = issues.map { issue in
            model.snapshot.recipes.first { $0.id == issue.itemID }?.label
                ?? model.snapshot.sources.first { $0.id == issue.itemID }.map { $0.displayLabel(locale: locale) } ?? issue.itemID
        }
        return ClashCopy.string("Some references are unavailable. Previous versions were kept:", locale: locale) + " " + names.joined(separator: ", ")
    }

     
     
    private var listHasLine: Bool {
        if actions.failure != nil { return true }
        guard let status = actions.statusMessage else { return false }
        return !ClashCopy.string(for: status, locale: locale).isEmpty
    }

    @ViewBuilder
    private var listStatusLines: some View {
        if let failure = actions.failure {
            HStack(spacing: ClashTheme.Spacing.compact) {
                Text(clash: failure.message).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                if failure.canRetry {
                    Button { actions.retryFailure() } label: { Text(clash: .copy("Try Again")) }
                        .accessibilityIdentifier("configuration-center.configurations.retry")
                }
                Spacer()
            }
            .accessibilityIdentifier("configuration-center.configurations.failure")
             
             
            .clashFeedbackClaim(["profiles.failure"])
        } else if let status = actions.statusMessage, !ClashCopy.string(for: status, locale: locale).isEmpty {
            Text(clash: status).foregroundStyle(.secondary)
                .accessibilityIdentifier("configuration-center.configurations.status")
        }
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
    private func libraryNote(_ text: ClashDisplayText, identifier: String) -> some View {
        Text(clash: text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, ClashTheme.Spacing.row)
            .padding(.horizontal, ClashTheme.Spacing.tight)
            .accessibilityIdentifier(identifier)
            .clashMacPlainRow()
    }

     
    @ViewBuilder
    private var updateStatusLines: some View {
         
         
        let batchReports = model.updateProgress != nil
        let failures = model.updateProgress == nil ? model.updateError : nil
         
         
         
         
         
        let showsList = segment == .configurations && listHasLine && (actions.failure != nil || !batchReports)
        let issues = segment == .nodes || segment == .rules ? updateIssuesLine : nil
        if showsList || issues != nil || failures != nil {
            Group {
                if showsList { listStatusLines }
                if let issues {
                    let line = Text(verbatim: issues).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                    switch segment {
                    case .configurations, .scripts: line.accessibilityIdentifier("configuration-center.configurations.update-issues")
                    case .nodes: line.accessibilityIdentifier("configuration-center.nodes.update-issues")
                    case .rules: line.accessibilityIdentifier("configuration-center.rules.update-issues")
                    }
                }
                if let failures {
                    let line = Text(verbatim: failures).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .id(Self.updateFailuresAnchor)
                    switch segment {
                    case .configurations, .scripts: line.accessibilityIdentifier("configuration-center.configurations.update-failures")
                    case .nodes: line.accessibilityIdentifier("configuration-center.nodes.update-failures")
                    case .rules: line.accessibilityIdentifier("configuration-center.rules.update-failures")
                    }
                }
            }
            .padding(.top, ClashTheme.Spacing.row)
            .padding(.horizontal, ClashTheme.Spacing.tight)
            .clashMacPlainRow()
        }
    }

    private static var updateFailuresAnchor: String { "configuration-center.update-failures" }


     
     
    private var updatesAreBusy: Bool {
        model.isBusy || !model.updatingSourceIDs.isEmpty || !model.updatingCollectionIDs.isEmpty || model.isUpdatingAll
    }

     
    private func expansion(_ set: Binding<Set<String>>, _ id: String) -> Binding<Bool> {
        Binding(
            get: { set.wrappedValue.contains(id) },
            set: { open in if open { set.wrappedValue.insert(id) } else { set.wrappedValue.remove(id) } }
        )
    }

     
     
    private func collectionsBySource(_ kind: ConfigurationCollection.Kind) -> [String: [ConfigurationCollectionEntry]] {
        Dictionary(grouping: model.collections.filter { $0.id.kind == kind }, by: \.source.id)
    }

     

     
     
     
    @ViewBuilder
    private func configurationMenu(_ profile: ClashProfileSnapshot) -> some View {
        let index = profiles.firstIndex { $0.id == profile.id } ?? 0
        let items = ClashMacConfigurationRowMenu.items(for: .init(
            profile: profile, hasProfileURL: actions.hasProfileURL(profile.id), configurationCount: profiles.count
        )).filter(offers)
        ForEach(Array(items.enumerated()), id: \.offset) { position, item in
            if position > 0, ClashMacConfigurationRowMenu.group(items[position - 1]) != ClashMacConfigurationRowMenu.group(item) {
                Divider()
            }
            menuItem(item, profile, index: index)
        }
    }

     
    private func offers(_ item: ClashMacConfigurationRowMenuItem) -> Bool {
        switch item {
        case .openPage: pushRoute != nil
        case .use, .delete: true
        case .update: actions.updateConfiguration != nil
        case .copyLink: actions.copyProfileURL != nil
        case .editSource: actions.editSource != nil
        case .runtimeConfiguration: actions.openRuntimeConfiguration != nil
        case .duplicate: actions.duplicate != nil
        case .export: actions.export != nil
        case .moveUp, .moveDown: actions.reorder != nil
        }
    }

    @ViewBuilder
    private func menuItem(_ item: ClashMacConfigurationRowMenuItem, _ profile: ClashProfileSnapshot, index: Int) -> some View {
        switch item {
        case .openPage:
             
            Button { open(profile) } label: { Text(clash: .copy("View Details")) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.open")
        case .use:
            Button { actions.activate(profile.id) } label: { Text(clash: .copy("Use This Profile")) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.use")
        case .update:
            Button { actions.updateConfiguration?(profile.id) } label: { Text(clash: .copy("Update")) }
                .disabled(profile.isBusy)
                .accessibilityIdentifier("configuration-center.configurations.row-menu.update")
        case .copyLink:
            Button { actions.copyProfileURL?(profile.id) } label: { Text(clash: .copy("Copy Link")) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.copy-link")
        case .editSource:
            Button { actions.editSource?(profile.id) } label: { Text(clash: .copy("Edit Source…")) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.edit-source")
        case .runtimeConfiguration:
            Button { actions.openRuntimeConfiguration?(profile.id) } label: { Text(clash: .copy("View Runtime Configuration")) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.runtime")
        case .duplicate:
            Button { duplicate(profile) } label: { Text(clash: .copy("Duplicate")) }
                .disabled(duplicating)
                .accessibilityIdentifier("configuration-center.configurations.row-menu.duplicate")
        case .export:
            Button { actions.export?(profile.id) } label: { Text(clash: .copy("Export…")) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.export")
        case .moveUp:
            Button { actions.reorder?(Self.order(profiles, moving: profile.id, by: -1)) } label: { Text(clash: .copy("Move Up")) }
                .disabled(index == 0)
                .accessibilityIdentifier("configuration-center.configurations.row-menu.move-up")
        case .moveDown:
            Button { actions.reorder?(Self.order(profiles, moving: profile.id, by: 1)) } label: { Text(clash: .copy("Move Down")) }
                .disabled(index == profiles.count - 1)
                .accessibilityIdentifier("configuration-center.configurations.row-menu.move-down")
        case .delete:
             
            Button(role: .destructive) { pendingDelete = .configuration(profile.id) } label: { Text(clash: .opens("Delete", locale: locale)) }
                .accessibilityIdentifier("configuration-center.configurations.row-menu.delete")
        }
    }

     
    private func open(_ profile: ClashProfileSnapshot) {
        guard let pushRoute else { return }
        let token = UUID()
        let detail = self.detail
        ClashViewRouteRegistry.set(token, ownership: .oneShot, onReturn: {}) { AnyView(detail(.configuration(profile.id))) }
        pushRoute(ClashViewRoute(id: token))
    }

     
     
     
    private func duplicate(_ profile: ClashProfileSnapshot) {
        guard let duplicate = actions.duplicate, !duplicating else { return }
        duplicating = true
        Task { @MainActor in
            defer { duplicating = false }
            do {
                let label = try await duplicate(profile.id)
                feedback?.say(ClashMacConfigurationInspector.duplicateResult(label), operation: "configuration.duplicate")
            } catch is CancellationError {
            } catch {
                feedback?.say(ClashMacFeedbackSentences.couldNotSave(reason: ClashErrorCopy.message(error, locale: locale),
                                                                       id: "configuration.duplicate"),
                               operation: "configuration.duplicate")
            }
        }
    }

     
    private var dragsTheOrder: ((IndexSet, Int) -> Void)? {
        guard let reorder = actions.reorder, profiles.count > 1 else { return nil }
        let profiles = self.profiles
        return { offsets, destination in reorder(Self.order(profiles, moving: offsets, to: destination)) }
    }

     
     
     
     
     
     
    @ViewBuilder
    private var configurationRows: some View {
        if let failure = actions.listReadFailure {
             
             
             
            ClashConfigurationReadFailureView(reason: failure) { actions.retryListRead() }
                .clashMacPlainRow()
            dataRows
        } else {
            if actions.addCardLeads, let quickAdd { quickAdd(.configurations) }
             
             
            if !profiles.isEmpty || quickAdd == nil { configurationList }
             
             
             
            updateStatusLines
            modulesRows
            libraryRows
            if !actions.addCardLeads, let quickAdd { quickAdd(.configurations) }
            dataRows
        }
    }

     
     
    @ViewBuilder
    private var configurationList: some View {
         
        let now = Date()
        ForEach(Array(profiles.enumerated()), id: \.element.id) { index, profile in
                HStack(spacing: ClashTheme.Spacing.compact) {
                     
                     
                    Button {
                        actions.activate(profile.id)
                    } label: {
                        ClashSymbolImage(symbol: profile.isCurrent ? .checkmarkCircleFill : .circle)
                            .foregroundStyle(profile.isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                             
                            .frame(width: ClashTheme.Control.pointerRowTarget, height: ClashTheme.Control.pointerRowTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(profile.isCurrent || profile.isBusy)
                    .help(Text(clash: .copy("Use This Profile")))
                    .accessibilityLabel(Text(clash: .copy("Use This Profile")))
                    .accessibilityAddTraits(profile.isCurrent ? .isSelected : [])
                    .accessibilityIdentifier("configuration-center.configurations.select.\(profile.id.rawValue)")
                    ClashRoutedViewLink {
                        detail(.configuration(profile.id))
                    } label: {
                         
                         
                         
                         
                         
                         
                         
                         
                         
                         
                        let line = ClashMacConfigurationRowWords.line(profile.id.rawValue, in: model.snapshot, note: profile.note,
                                                                      locale: locale, now: now)
                        ClashMacLibraryRowLabel(
                            title: .verbatim(profile.label),
                            subtitle: line,
                            badges: profile.badges,
                            note: line == nil ? profile.note : nil,
                            usage: ClashMacConfigurationUsageFacts.usage(configurationID: profile.id.rawValue, fetched: profile.subscription, in: model.snapshot),
                            busy: profile.isBusy
                        )
                    }
                    .accessibilityIdentifier("configuration-center.configurations.row.\(profile.id.rawValue)")
                     
                     
                     
                    Menu { configurationMenu(profile) } label: {
                        ClashSymbolImage(symbol: .ellipsisCircle)
                            .foregroundStyle(.secondary)
                            .frame(width: ClashTheme.Control.pointerRowTarget)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(Text(clash: .copy("More")))
                    .accessibilityLabel(Text(clash: .copy("More")))
                    .accessibilityIdentifier("configuration-center.configurations.menu.\(profile.id.rawValue)")
                }
                .contextMenu { configurationMenu(profile) }
                 
                 
                .accessibilityElement(children: .contain)
                .clashKeyboardCursorRow(AnyHashable(profile.id))
                .clashMacGroupRow(first: index == 0, last: index == profiles.count - 1, margin: 0)
        }
         
        .onMove(perform: dragsTheOrder)
        if profiles.isEmpty {
            Text(clash: .copy("None")).foregroundStyle(.secondary)
                .clashMacGroupRow(first: true, last: true, margin: 0)
        }
    }

     
     
     
     
    @ViewBuilder
    private var modulesRows: some View {
        if let modulesPage = actions.modulesPage {
            Text(clash: .copy("Modules"))
                .clashMacGroupHeader(margin: 0)
            ClashRoutedViewLink {
                modulesPage()
            } label: {
                Text(clash: actions.modulesValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("configuration-center.configurations.modules")
            .clashKeyboardCursorRow(Self.modulesStop)
            .id(Self.modulesStop)
            .clashMacGroupRow(first: true, last: true, margin: 0)
             
            libraryNote(.copy("Modules you turn on apply to every configuration."),
                        identifier: "configuration-center.configurations.modules.footer")
        }
    }

     
     
     
     
     
     
     
    @ViewBuilder
    private var libraryRows: some View {
        if let libraryPage = actions.libraryPage {
             
             
            Color.clear.frame(height: ClashMacGroupMetrics.groupGap).clashMacPlainRow()
            if let failure = model.readFailure {
                readFailureRow(failure)
            } else {
                libraryRow(.nodes, page: libraryPage, first: true, last: false)
                libraryRow(.rules, page: libraryPage, first: false, last: false)
            }
            libraryRow(.scripts, page: libraryPage, first: model.readFailure != nil, last: true)
                .task { await countOverrideScripts() }
                .onReceive(overrideScriptChanges) { _ in Task { await countOverrideScripts() } }
        }
    }

    private func libraryRow(_ library: ClashMacConfigurationCenterSegment,
                            page: @escaping @MainActor (ClashMacConfigurationCenterSegment) -> AnyView,
                            first: Bool, last: Bool) -> some View {
        ClashRoutedViewLink {
            page(library)
        } label: {
            HStack(spacing: ClashTheme.Spacing.compact) {
                Text(clash: .copy(library.title))
                Spacer(minLength: ClashTheme.Spacing.compact)
                Text(clash: libraryValue(library)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("configuration-center.library.\(library.identifier)")
        .clashKeyboardCursorRow(Self.libraryStop(library))
        .id(Self.libraryStop(library))
        .clashMacGroupRow(first: first, last: last, margin: 0)
    }

     
     
    private func libraryValue(_ library: ClashMacConfigurationCenterSegment) -> ClashDisplayText {
        switch library {
        case .nodes: .format("%@ in the Node Library", ["\(model.snapshot.availableSources.filter(\.suppliesNodes).count)"])
        case .rules: .format("%@ in the Rule Library", ["\(model.snapshot.visibleRuleSchemes.count)"])
        case .scripts, .configurations: .format("%@ in the Override Library", ["\(overrideScripts)"])
        }
    }

    private func countOverrideScripts() async {
        guard let count = actions.overrideScriptCount else { return }
        overrideScripts = await count()
    }

     
    private var overrideScriptChanges: AnyPublisher<Notification, Never> {
        Publishers.MergeMany(actions.overrideScriptChanges.map { NotificationCenter.default.publisher(for: $0) })
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }

    @ViewBuilder
    private var dataRows: some View {
        if let backupPage = actions.backupPage {
            Text(clash: .copy("Data"))
                .clashMacGroupHeader(margin: 0)
            ClashRoutedViewLink {
                backupPage()
            } label: {
                Text(clash: .copy("iCloud Backup & Restore"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("configuration-center.configurations.backup")
            .clashKeyboardCursorRow(Self.backupStop)
            .id(Self.backupStop)
            .clashMacGroupRow(first: true, last: true, margin: 0)
        }
    }

     
     
    enum NodeEntry: Identifiable {
        case source(ConfigurationSourceRecord, folds: Bool)
        case collection(ConfigurationCollectionEntry)
        case allSources(shelf: String)

        var id: String {
            switch self {
            case .source(let source, _): return "source." + source.id
            case .collection(let entry): return "collection." + String(describing: entry.id)
            case .allSources(let shelf): return "all." + shelf
            }
        }
    }

    static func nodeEntries(_ shown: [ConfigurationSourceRecord], nodeSets: [String: [ConfigurationCollectionEntry]],
                            expanded: Set<String>, shelf: String, more: Bool) -> [NodeEntry] {
        var entries: [NodeEntry] = []
        for source in shown {
            let collections = nodeSets[source.id] ?? []
            entries.append(.source(source, folds: !collections.isEmpty))
            if expanded.contains(source.id) { entries += collections.map { .collection($0) } }
        }
        if more { entries.append(.allSources(shelf: shelf)) }
        return entries
    }

     

    static var modulesStop: AnyHashable { "cursor.modules" }
    static var backupStop: AnyHashable { "cursor.backup" }
    static var nodesUpdateAllStop: AnyHashable { "cursor.nodes.update-all" }
    static var nodesCreateStop: AnyHashable { "cursor.nodes.create" }
    static var nodesChainStop: AnyHashable { "cursor.nodes.chain" }
    static var rulesUpdateAllStop: AnyHashable { "cursor.rules.update-all" }
     
    static var nodesButtonsRow: AnyHashable { "cursor.nodes.buttons" }

     
    static func cursorRow(of stop: AnyHashable) -> AnyHashable {
        [nodesUpdateAllStop, nodesCreateStop, nodesChainStop].contains(stop) ? nodesButtonsRow : stop
    }
    static func libraryStop(_ library: ClashMacConfigurationCenterSegment) -> AnyHashable {
        "cursor.library." + library.identifier
    }

     
     
     
     
    private var cursorOrder: [AnyHashable] {
        switch segment {
        case .configurations:
            var order: [AnyHashable] = []
            if actions.listReadFailure == nil {
                if !profiles.isEmpty || quickAdd == nil { order += profiles.map { AnyHashable($0.id) } }
                if actions.modulesPage != nil { order.append(Self.modulesStop) }
                if actions.libraryPage != nil {
                    if model.readFailure == nil { order += [Self.libraryStop(.nodes), Self.libraryStop(.rules)] }
                    order.append(Self.libraryStop(.scripts))
                }
            }
            if actions.backupPage != nil { order.append(Self.backupStop) }
            return order
        case .nodes:
            guard model.readFailure == nil else { return [] }
            let nodeSets = collectionsBySource(.nodes)
            var order: [AnyHashable] = []
            for shelf in model.nodeShelves {
                let showsAll = expandedShelves.contains(shelf.id) || shelf.sources.count <= rowsShownAtOnce
                let shown = showsAll ? shelf.sources : Array(shelf.sources.prefix(rowsShownAtOnce))
                order += Self.nodeEntries(shown, nodeSets: nodeSets, expanded: expandedNodeSets,
                                          shelf: shelf.id, more: !showsAll).map { AnyHashable($0.id) }
            }
            if model.hasLinkedNodes { order.append(Self.nodesUpdateAllStop) }
            return order + [Self.nodesCreateStop, Self.nodesChainStop]
        case .rules:
            guard model.readFailure == nil else { return [] }
            let ruleSets = collectionsBySource(.rules)
            let sections = ClashMacConfigurationLibraryModel.ruleLibrarySections(
                model.snapshot, shelves: model.ruleShelves, collections: model.collections)
            var order: [AnyHashable] = sections.flatMap {
                Self.ruleEntries($0, ruleSets: ruleSets, expanded: expandedRuleSets).map { AnyHashable($0.id) }
            }
            if model.hasLinkedRuleSets { order.append(Self.rulesUpdateAllStop) }
            return order
        case .scripts:
            return []
        }
    }

     
    private func keyboardOpen(_ entry: NodeEntry) -> (() -> Void)? {
        guard case .allSources(let shelf) = entry else { return nil }
        return { expandedShelves.insert(shelf) }
    }

     
    private func keyboardFold(_ entry: NodeEntry) -> ((Bool) -> Void)? {
        guard case .source(let source, true) = entry else { return nil }
        let expanded = expansion($expandedNodeSets, source.id)
        return { expanded.wrappedValue = $0 }
    }

     
    private func keyboardOpen(_ entry: RuleEntry) -> (() -> Void)? {
        guard case .ruleSetSource(let source) = entry else { return nil }
        let expanded = expansion($expandedRuleSets, source.id)
        return { expanded.wrappedValue.toggle() }
    }

    private func keyboardFold(_ entry: RuleEntry) -> ((Bool) -> Void)? {
        let id: String
        switch entry {
        case .scheme(let scheme, true): id = scheme.id
        case .ruleSetSource(let source): id = source.id
        default: return nil
        }
        let expanded = expansion($expandedRuleSets, id)
        return { expanded.wrappedValue = $0 }
    }

     
    private func readFailureRow(_ reason: ClashDisplayText) -> some View {
        ClashConfigurationReadFailureView(reason: reason) { Task { await model.reload() } }
            .clashMacPlainRow()
    }

     
     
    @ViewBuilder
    private var sourceRows: some View {
        let nodeSets = collectionsBySource(.nodes)
         
         
        let configurations = profiles.map { LibraryUsage.Configuration(id: $0.id.rawValue, name: $0.label) }
        let now = Date()
        ForEach(Array(model.nodeShelves.enumerated()), id: \.element.id) { shelfIndex, shelf in
            let showsAll = expandedShelves.contains(shelf.id) || shelf.sources.count <= rowsShownAtOnce
            let shown = showsAll ? shelf.sources : Array(shelf.sources.prefix(rowsShownAtOnce))
            let entries = Self.nodeEntries(shown, nodeSets: nodeSets, expanded: expandedNodeSets, shelf: shelf.id, more: !showsAll)
            Text(clash: .copy(shelf.group.title))
                .clashMacGroupHeader(first: shelfIndex == 0, margin: 0)
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                nodeRow(entry, configurations: configurations, now: now)
                    .clashKeyboardCursorRow(entry.id, open: keyboardOpen(entry), fold: keyboardFold(entry))
                    .clashMacGroupRow(first: index == 0, last: index == entries.count - 1, margin: 0)
            }
        }
        if model.nodeShelves.isEmpty {
            Text(clash: .copy("None")).foregroundStyle(.secondary)
                .clashMacGroupRow(first: true, last: true, margin: 0)
        }
         
         
         
        HStack(spacing: ClashTheme.Spacing.compact) {
            Spacer(minLength: 0)
             
             
             
             
            if model.hasLinkedNodes {
                Button { Task { await model.updateAllSources() } } label: { Text(clash: .copy("Update All")) }
                    .disabled(updatesAreBusy)
                    .accessibilityIdentifier("configuration-center.nodes.update-all")
                    .clashKeyboardCursorRow(Self.nodesUpdateAllStop, open: updatesAreBusy ? {} : { Task { await model.updateAllSources() } })
            }
             
             
             
             
             
             
             
             
             
            Button { actions.createNode() } label: {
                 
                Text(clash: .copy("New Node…"))
            }
            .fixedSize()
            .accessibilityIdentifier("configuration-center.nodes.create")
            .clashKeyboardCursorRow(Self.nodesCreateStop, open: { actions.createNode() })
            Button { actions.addChain() } label: {
                Text(clash: .copy("New Proxy Chain…"))
            }
            .fixedSize()
            .accessibilityIdentifier("configuration-center.nodes.chain")
            .clashKeyboardCursorRow(Self.nodesChainStop, open: { actions.addChain() })
        }
        .clashMacFormActionChrome()
        .padding(.top, ClashTheme.Spacing.row)
        .clashMacPlainRow()
        .id(Self.nodesButtonsRow)
        if let quickAdd { quickAdd(.nodes) }
         
         
         
         
         
         
         
        libraryNote(
            .copy("These nodes are a source of their own. A configuration uses them once it turns this source on in its Proxies chapter."),
            identifier: "configuration.library.sources.what-this-is"
        )
        updateStatusLines
    }

    @ViewBuilder
    private func nodeRow(_ entry: NodeEntry, configurations: [LibraryUsage.Configuration], now: Date) -> some View {
        switch entry {
        case .source(let source, let folds):
            HStack(spacing: 0) {
                if folds {
                    ClashMacFoldButton(isExpanded: expansion($expandedNodeSets, source.id), title: source.displayLabel(locale: locale))
                        .accessibilityIdentifier("configuration-center.nodes.node-sets.\(source.id)")
                }
                 
                 
                 
                let linked = ClashMacConfigurationLibraryModel.link(of: source) != nil
                let usage = model.snapshot.usage(ofSource: source.id, profiles: configurations,
                                                 downloadedBy: model.downloaders[source.id] ?? [])
                ClashMacNodeSourceRow(
                    source: source, usage: usage, now: now,
                    isUpdating: model.updatingSourceIDs.contains(source.id), detail: detail,
                    update: linked && source.isRetainedSnapshot != true ? { Task { _ = await model.updateSourceSaying(source.id) } } : nil,
                    copyLink: linked ? actions.copySourceLink.map { copy in { copy(source.id) } } : nil
                ) {
                    pendingDelete = .source(source.id)
                }
            }
        case .collection(let entry):
            ClashMacNodeCollectionRow(entry: entry, detail: detail)
                .padding(.leading, ClashMacFoldButton.indent)
        case .allSources(let shelf):
            Button { expandedShelves.insert(shelf) } label: { Text(clash: .copy("All Sources")) }
                .buttonStyle(.link)
                .accessibilityIdentifier("configuration-center.nodes.show-all")
        }
    }

     
     
     
     
    enum RuleEntry: Identifiable {
        case scheme(ConfigurationRuleScheme, folds: Bool)
        case ruleSetSource(ConfigurationSourceRecord)
        case collection(ConfigurationCollectionEntry)

        var id: String {
            switch self {
            case .scheme(let scheme, _): return "scheme." + scheme.id
            case .ruleSetSource(let source): return "source." + source.id
            case .collection(let entry): return "collection." + String(describing: entry.id)
            }
        }
    }

     
     
     
    static func ruleEntries(_ shelf: ClashMacRuleLibrarySection,
                            ruleSets: [String: [ConfigurationCollectionEntry]], expanded: Set<String>) -> [RuleEntry] {
        var entries: [RuleEntry] = []
        for scheme in shelf.schemes {
            let folded = ClashMacConfigurationLibraryModel.foldedRuleSets(of: scheme, ruleSets) ?? []
            entries.append(.scheme(scheme, folds: !folded.isEmpty))
            if expanded.contains(scheme.id) { entries += folded.map { .collection($0) } }
        }
        for source in shelf.ruleSetSources {
            entries.append(.ruleSetSource(source))
            if expanded.contains(source.id) { entries += (ruleSets[source.id] ?? []).map { .collection($0) } }
        }
        return entries
    }

     
     
    @ViewBuilder
    private var schemeRows: some View {
         
         
         
        let linked = linkedSourceIDs
        let ruleSets = collectionsBySource(.rules)
         
         
         
        let names = Dictionary(profiles.map { ($0.id.rawValue, $0.label) }, uniquingKeysWith: { first, _ in first })
        let records = Dictionary(model.snapshot.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let sections = ClashMacConfigurationLibraryModel.ruleLibrarySections(
            model.snapshot, shelves: model.ruleShelves, collections: model.collections)
        ForEach(Array(sections.enumerated()), id: \.element.id) { shelfIndex, shelf in
            let entries = Self.ruleEntries(shelf, ruleSets: ruleSets, expanded: expandedRuleSets)
            Text(clash: .copy(shelf.section.title))
                .clashMacGroupHeader(first: shelfIndex == 0, margin: 0)
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                ruleRow(entry, linked: linked, names: names, records: records, ruleSets: ruleSets)
                    .clashKeyboardCursorRow(entry.id, open: keyboardOpen(entry), fold: keyboardFold(entry))
                    .clashMacGroupRow(first: index == 0, last: index == entries.count - 1, margin: 0)
            }
        }
         
         
         
        if model.hasLinkedRuleSets {
            HStack {
                Spacer(minLength: 0)
                Button { Task { await model.updateAllRuleSets() } } label: { Text(clash: .copy("Update All")) }
                    .disabled(updatesAreBusy)
                    .accessibilityIdentifier("configuration-center.rules.update-all")
                    .clashKeyboardCursorRow(Self.rulesUpdateAllStop, open: updatesAreBusy ? {} : { Task { await model.updateAllRuleSets() } })
            }
            .clashMacFormActionChrome()
            .padding(.top, ClashTheme.Spacing.row)
            .clashMacPlainRow()
            .id(Self.rulesUpdateAllStop)
        }
        if let quickAdd { quickAdd(.rules) }
        libraryNote(
            .copy("This is a library. A configuration uses a rule scheme from here once that configuration is set to use it."),
            identifier: "configuration.library.rules.what-this-is"
        )
        updateStatusLines
    }

    @ViewBuilder
    private func ruleRow(_ entry: RuleEntry, linked: Set<String>, names: [String: String],
                         records: [String: ConfigurationSourceRecord],
                         ruleSets: [String: [ConfigurationCollectionEntry]]) -> some View {
        switch entry {
        case .scheme(let scheme, let folds):
            HStack(spacing: 0) {
                if folds {
                    ClashMacFoldButton(isExpanded: expansion($expandedRuleSets, scheme.id), title: scheme.displayLabel)
                        .accessibilityIdentifier("configuration-center.rules.rule-sets.\(scheme.id)")
                }
                ClashMacSchemeRow(
                    scheme: scheme,
                    status: ClashMacRuleLibraryRowWords.line(
                        ClashMacRuleLibraryRowWords.record(of: scheme, records: records),
                        usage: LibraryUsage(names: (model.schemeReaders[scheme.id] ?? []).compactMap { names[$0] }), locale: locale),
                    isUpdating: model.updatingSourceIDs.contains(scheme.sourceID), detail: detail
                ) {
                    schemeMenu(scheme, linked: linked)
                }
            }
        case .ruleSetSource(let source):
            HStack(spacing: 0) {
                ClashMacFoldButton(isExpanded: expansion($expandedRuleSets, source.id), title: source.displayLabel(locale: locale))
                ClashMacRuleSetSourceRow(
                    source: source, collections: ruleSets[source.id] ?? [],
                    isUpdating: model.updatingSourceIDs.contains(source.id),
                    copyLink: linked.contains(source.id) ? actions.copySourceLink.map { copy in { copy(source.id) } } : nil,
                    delete: ClashMacConfigurationLibraryModel.canDeleteSource(source) ? { pendingDelete = .source(source.id) } : nil
                )
            }
            .accessibilityIdentifier("configuration-center.rules.source.\(source.id)")
        case .collection(let collection):
            ClashMacRuleSetRow(
                entry: collection, updating: model.updatingCollectionIDs.contains(collection.id),
                updateCollection: model.canUpdateCollections ? { entry in Task { await model.updateCollection(entry) } } : nil,
                updatesHeld: model.isUpdatingAll, detail: detail
            )
            .padding(.leading, ClashMacFoldButton.indent)
        }
    }

     
     
     
     
     
    @ViewBuilder
    private func schemeMenu(_ scheme: ConfigurationRuleScheme, linked: Set<String>) -> some View {
         
        if linked.contains(scheme.sourceID) {
            Button { Task { _ = await model.updateSourceSaying(scheme.sourceID, label: scheme.label) } } label: { Text(clash: .copy("Update")) }
                .accessibilityIdentifier("configuration-center.rules.row.update")
            if let copy = actions.copySourceLink {
                Button { copy(scheme.sourceID) } label: { Text(clash: .copy("Copy Link")) }
                    .accessibilityIdentifier("configuration-center.rules.row.copy-link")
            }
        }
        if scheme.isRetainedSnapshot != true, let editScheme = actions.editScheme {
            if linked.contains(scheme.sourceID) { Divider() }
            Button { editScheme(scheme.id) } label: { Text(clash: .copy("Edit")) }
        }
        if scheme.canBeDeleted {
            Divider()
            Button(role: .destructive) { pendingDelete = .scheme(scheme.id) } label: { Text(clash: .copy("Delete")) }
        }
    }

     
    private var linkedSourceIDs: Set<String> {
        Set(model.snapshot.sources.compactMap { source in ClashMacConfigurationLibraryModel.link(of: source) == nil ? nil : source.id })
    }

     

     
     
    static func order(_ profiles: [ClashProfileSnapshot], moving offsets: IndexSet, to destination: Int) -> [Profile.ID] {
        var ids = profiles.map(\.id)
        ids.move(fromOffsets: offsets, toOffset: destination)
        return ids
    }

     
    static func order(_ profiles: [ClashProfileSnapshot], moving id: Profile.ID, by offset: Int) -> [Profile.ID] {
        var ids = profiles.map(\.id)
        guard let index = ids.firstIndex(of: id), ids.indices.contains(index + offset) else { return ids }
        ids.swapAt(index, index + offset)
        return ids
    }
}

 
 
 
 
 
public enum ClashMacDeleteCopy {
    public static func title(_ item: ClashMacConfigurationCenterItem, isChain: Bool, locale: Locale) -> String {
        switch item {
        case .source: ClashCopy.string(isChain ? "Delete Proxy Chain" : "Delete Source", locale: locale)
        case .scheme: ClashCopy.string("Delete Rule Scheme", locale: locale)
        case .configuration, .collection: ClashCopy.string("Delete Profile", locale: locale)
         
         
        case .script: ClashCopy.string("Delete Override Script", locale: locale)
        }
    }

     
     
    public static func message(_ item: ClashMacConfigurationCenterItem, isChain: Bool,
                               suppliesNodes: Bool = false, locale: Locale) -> String {
        switch item {
         
        case .source: ClashCopy.string(isChain
            ? "Saved profiles keep this chain. Its original nodes remain in the library."
            : suppliesNodes
            ? "Configurations that use this source lose its nodes."
            : "Saved profiles keep their current content and stop following this source.", locale: locale)
        case .scheme: ClashCopy.string("Saved profiles keep their current rules and stop following this scheme.", locale: locale)
        case .configuration: ClashCopy.string("This profile will be deleted. Sources and rule schemes in the library will remain.", locale: locale)
        case .collection, .script: ""
        }
    }
}

 
 
 
 
 
 
public struct ClashMacObservedLibraryPage<Content: View>: View {
    @ObservedObject private var model: ClashMacConfigurationLibraryModel
    private let content: (ClashMacConfigurationLibraryModel) -> Content

    public init(model: ClashMacConfigurationLibraryModel, @ViewBuilder content: @escaping (ClashMacConfigurationLibraryModel) -> Content) {
        self.model = model
        self.content = content
    }

    public var body: some View { content(model) }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
public struct ClashMacFollowsLibraryPage<Others: Publisher, Content: View>: View where Others.Failure == Never {
    private let others: Others
    private let content: () -> Content
    @State private var generation = 0
    @State private var libraryChanges: AnyPublisher<Void, Never>

     
     
    public init(library: ClashMacConfigurationLibraryModel, and others: Others, @ViewBuilder content: @escaping () -> Content) {
        self.others = others
        self.content = content
        _libraryChanges = State(initialValue: Self.changes(of: library))
    }

    public var body: some View {
        let _ = generation
        content()
            .onReceive(others.dropFirst()) { _ in generation &+= 1 }
            .onReceive(libraryChanges) { generation &+= 1 }
    }

     
    static func changes(of library: ClashMacConfigurationLibraryModel) -> AnyPublisher<Void, Never> {
        Publishers.MergeMany(
            library.$snapshot.map(\.generation).removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher(),
            library.$collections.removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher(),
            library.$collectionsRead.removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher(),
            library.$phase.removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher(),
            library.$updatingSourceIDs.removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher(),
            library.$updateFailures.removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher()
        )
        .eraseToAnyPublisher()
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
struct ClashMacPopsWhenGone: ViewModifier {
    let gone: Bool
     
    let read: Bool?
     
     
    var kind = ""
    @StateObject private var dismiss = ClashDismissHandle()

     
    @MainActor private static var lastLeft: [String: ContinuousClock.Instant] = [:]
     
     
    private static let rebuildWindow: Duration = .milliseconds(400)

    func body(content: Content) -> some View {
        content
            .clashCapturesDismiss(dismiss)
             
             
             
             
            .onChange(of: read.map { gone && $0 } ?? gone) { leaves in if leaves { leave() } }
            .onAppear {
                guard gone, read == true else { return }
                if let left = Self.lastLeft[kind], ContinuousClock.now - left < Self.rebuildWindow { return }
                leave()
            }
    }

    @MainActor private func leave() {
        Self.lastLeft[kind] = ContinuousClock.now
        dismiss()
    }
}

public extension View {
     
     
     
     
    func clashMacPopsWhenGone(_ gone: Bool, read: Bool? = nil, kind: String = "") -> some View {
        modifier(ClashMacPopsWhenGone(gone: gone, read: read, kind: kind))
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
public struct ClashMacItemPage<Content: View>: View {
    private let isGone: Bool
    private let content: Content?
     
     
    private let read: Bool
     
     
    private let kind: String

    public init<Item>(_ item: Item?, read: Bool = true, @ViewBuilder content: (Item) -> Content) {
        isGone = item == nil
        self.read = read
        kind = String(reflecting: Item.self)
        self.content = item.map(content)
    }

    public var body: some View {
        ZStack {
            if let content {
                content
            } else {
                Color.clear
            }
        }
        .clashMacPopsWhenGone(isGone, read: read, kind: kind)
    }
}

 
 
 
 
 
 
 
public struct ClashMacRelatedPage {
    public var title: ClashDisplayText
    public var open: @MainActor () -> AnyView

    public init(title: ClashDisplayText, open: @escaping @MainActor () -> AnyView) {
        self.title = title
        self.open = open
    }
}

 
 
 
 
private struct ClashMacCenterListIdentifier: ViewModifier {
    let segment: ClashMacConfigurationCenterSegment

    @ViewBuilder
    func body(content: Content) -> some View {
        switch segment {
        case .configurations: content.accessibilityIdentifier("configuration-center.configurations")
        case .nodes: content.accessibilityIdentifier("configuration-center.nodes")
        case .rules: content.accessibilityIdentifier("configuration-center.rules")
         
        case .scripts: content
        }
    }
}

 
 
 
 
struct ClashMacLibraryRowLabel: View {
    let title: ClashDisplayText
    var subtitle: ClashDisplayText? = nil
     
     
     
     
     
    var badges: [ClashDisplayText] = []
     
     
     
    var note: ClashDisplayText? = nil
     
     
    var usage: ConfigurationSubscriptionUsage? = nil
    var busy = false
    @Environment(\.locale) private var locale

    var body: some View {
        LabeledContent {
            if busy {
                ProgressView().controlSize(.small)
            }
        } label: {
            if badges.isEmpty {
                Text(clash: title).lineLimit(1)
            } else {
                HStack(spacing: 5) {
                     
                     
                     
                     
                     
                     
                    Text(clash: title).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                    ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                        ClashMacRowBadge(text: badge).fixedSize()
                    }
                }
            }
            if let subtitle {
                Text(clash: subtitle).lineLimit(1)
            }
            if let usage {
                Text(verbatim: trafficLine(usage)).lineLimit(1)
                if let fraction = usage.fraction {
                    ProgressView(value: min(1, max(0, fraction)))
                        .frame(maxWidth: 240)
                        .accessibilityLabel(Text(clash: .copy("Used")))
                }
                if let expiry = ClashMacSubscriptionUsageCopy.expiry(usage, locale: locale) {
                     
                    Text(clash: expiry)
                        .foregroundStyle(usage.expire < Int64(Date().timeIntervalSince1970) ? Color.red : Color.secondary)
                }
            } else if let note {
                Text(clash: note).lineLimit(1)
            }
        }
         
         
        .accessibilityValue(usage.map { Text(verbatim: trafficLine($0)) } ?? Text(verbatim: ""))
    }

    private func trafficLine(_ usage: ConfigurationSubscriptionUsage) -> String {
        let traffic = ClashCopy.string(for: ClashMacSubscriptionUsageCopy.traffic(usage), locale: locale)
        guard let note else { return traffic }
        return traffic + " · " + ClashCopy.string(for: note, locale: locale)
    }
}

 
 
 
 
 
struct ClashMacListRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: ClashTheme.Spacing.compact) { content() }
    }
}

 
 
 
 
enum ClashMacNodeLibraryRowWords {
    static func line(_ source: ConfigurationSourceRecord, usage: LibraryUsage, locale: Locale, now: Date) -> ClashDisplayText {
         
        guard source.isRetainedSnapshot != true else { return .copy("Saved Copy") }
        return .verbatim([
            ClashCopy.string(for: ClashLibraryUsageCopy.text(usage), locale: locale),
            ClashCopy.string(for: .count(source.nodeCount, one: "%@ node", other: "%@ nodes"), locale: locale),
            ClashConfigurationSourceCopy.lastUpdated(source, locale: locale, now: now),
        ].joined(separator: " · "))
    }
}

 
 
 
 
 
 
enum ClashMacRuleLibraryRowWords {
     
     
     
    static func record(of scheme: ConfigurationRuleScheme, in snapshot: ConfigurationLibrarySnapshot) -> ConfigurationSourceRecord? {
        record(of: scheme, records: Dictionary(snapshot.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }))
    }

     
    static func record(of scheme: ConfigurationRuleScheme, records: [String: ConfigurationSourceRecord]) -> ConfigurationSourceRecord? {
        if ConfigurationBuiltins.isNative(scheme.id) {
            return ConfigurationBuiltins.records.first { $0.id == scheme.sourceID }
        }
        return records[scheme.sourceID] ?? ConfigurationBuiltins.records.first { $0.id == scheme.sourceID }
    }

    static func line(_ record: ConfigurationSourceRecord?, usage: LibraryUsage, locale: Locale) -> ClashDisplayText {
        let rules = record?.ruleCount ?? 0, sets = record?.ruleProviderCount ?? 0
        func counted(_ count: Int, _ one: String, _ other: String) -> String {
            ClashCopy.string(count == 1 ? one : other, locale: locale).replacingOccurrences(of: "%@", with: ClashCopy.count(count, locale: locale))
        }
        var parts = [ClashCopy.string(for: ClashLibraryUsageCopy.text(usage), locale: locale)]
        if sets == 0 || rules > 0 { parts.append(counted(rules, "%@ rule", "%@ rules")) }
        if sets > 0 { parts.append(counted(sets, "%@ collection", "%@ collections")) }
        return .verbatim(parts.joined(separator: " · "))
    }
}

 
 
 
struct ClashMacNodeSourceRow<Detail: View>: View {
    let source: ConfigurationSourceRecord
     
    let usage: LibraryUsage
    let now: Date
    let isUpdating: Bool
    let detail: (ClashMacConfigurationCenterItem) -> Detail
    let update: (() -> Void)?
    let copyLink: (() -> Void)?
    let delete: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        ClashMacListRow {
            ClashRoutedViewLink {
                detail(.source(source.id))
            } label: {
                ClashMacLibraryRowLabel(
                    title: ClashConfigurationSourceCopy.name(source),
                    subtitle: ClashMacNodeLibraryRowWords.line(source, usage: usage, locale: locale, now: now),
                    usage: source.subscriptionUsage,
                    busy: isUpdating
                )
            }
            .contextMenu {
                if let update {
                    Button(action: update) { Text(clash: .copy("Update")) }
                        .accessibilityIdentifier("configuration-center.nodes.row.update")
                }
                if let copyLink {
                    Button(action: copyLink) { Text(clash: .copy("Copy Link")) }
                        .accessibilityIdentifier("configuration-center.nodes.row.copy-link")
                }
                if update != nil || copyLink != nil { Divider() }
                Button(role: .destructive, action: delete) { Text(clash: .copy("Delete")) }
            }
            .accessibilityIdentifier("configuration-center.nodes.row.\(source.id)")
        }
    }
}

 
 
struct ClashMacNodeCollectionRow<Detail: View>: View {
    let entry: ConfigurationCollectionEntry
    let detail: (ClashMacConfigurationCenterItem) -> Detail

    var body: some View {
        ClashMacListRow {
            ClashRoutedViewLink {
                detail(.collection(entry.id))
            } label: {
                ClashMacLibraryRowLabel(
                    title: .verbatim(entry.collection.name),
                    subtitle: entry.memberCount.map { .count($0, one: "%@ node", other: "%@ nodes") } ?? .verbatim(entry.collection.type),
                    usage: entry.subscriptionUsage
                )
            }
            .accessibilityIdentifier("configuration-center.nodes.collection.\(entry.source.id).\(entry.collection.name)")
        }
    }
}

 
 
 
 
 
public struct ClashMacFoldButton: View {
    @Binding var isExpanded: Bool
    let title: String

     
    static let indent: CGFloat = 16

     
    public init(isExpanded: Binding<Bool>, title: String) {
        _isExpanded = isExpanded
        self.title = title
    }

    public var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
        } label: {
            Image(systemName: ClashSymbol.chevronForward.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .frame(width: ClashMacGroupMetrics.inset, height: ClashMacGroupMetrics.inset * 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, -ClashMacGroupMetrics.inset)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(clash: .copy(isExpanded ? "Expanded" : "Collapsed")))
    }
}

 
 
 
 
struct ClashMacRowBadge: View {
    let text: ClashDisplayText

    var body: some View {
        Text(clash: text)
            .font(.caption2)
            .lineLimit(1)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(.secondary.opacity(0.55), lineWidth: 1)
            )
    }
}

 
struct ClashMacSchemeRow<Detail: View, Menu: View>: View {
    let scheme: ConfigurationRuleScheme
    let status: ClashDisplayText
    let isUpdating: Bool
    let detail: (ClashMacConfigurationCenterItem) -> Detail
    @ViewBuilder let menu: () -> Menu

    var body: some View {
        ClashMacListRow {
            ClashRoutedViewLink {
                detail(.scheme(scheme.id))
            } label: {
                ClashMacLibraryRowLabel(title: .verbatim(scheme.displayLabel), subtitle: status, busy: isUpdating)
            }
            .contextMenu { menu() }
            .accessibilityIdentifier("configuration-center.rules.row.\(scheme.id)")
        }
    }
}

 
 
struct ClashMacRuleSetRow<Detail: View>: View {
    let entry: ConfigurationCollectionEntry
    let updating: Bool
    let updateCollection: ((ConfigurationCollectionEntry) -> Void)?
    let updatesHeld: Bool
    let detail: (ClashMacConfigurationCenterItem) -> Detail

    var body: some View {
        ClashMacListRow {
            ClashRoutedViewLink {
                detail(.collection(entry.id))
            } label: {
                ClashMacLibraryRowLabel(
                    title: .verbatim(entry.collection.name),
                    subtitle: entry.memberCount.map { .count($0, one: "%@ rule", other: "%@ rules") } ?? .verbatim(entry.collection.type),
                    busy: updating
                )
            }
            .contextMenu {
                if entry.collection.type == "http", entry.source.isRetainedSnapshot != true, let updateCollection {
                    Button { updateCollection(entry) } label: { Text(clash: .copy("Update")) }
                        .disabled(updating || updatesHeld)
                        .accessibilityIdentifier("configuration-center.rules.collection.update")
                }
            }
            .accessibilityIdentifier("configuration-center.rules.collection.\(entry.source.id).\(entry.collection.name)")
        }
    }
}

 
 
 
 
struct ClashMacRuleSetSourceRow: View {
    let source: ConfigurationSourceRecord
    let collections: [ConfigurationCollectionEntry]
    let isUpdating: Bool
    let copyLink: (() -> Void)?
    let delete: (() -> Void)?

    var body: some View {
        ClashMacListRow {
            ClashMacLibraryRowLabel(
                title: ClashConfigurationSourceCopy.name(source),
                subtitle: .count(collections.count, one: "%@ collection", other: "%@ collections"),
                busy: isUpdating
            )
            .contextMenu {
                if let copyLink {
                    Button(action: copyLink) { Text(clash: .copy("Copy Link")) }
                        .accessibilityIdentifier("configuration-center.rules.source.copy-link")
                    if delete != nil { Divider() }
                }
                if let delete {
                    Button(role: .destructive, action: delete) { Text(clash: .copy("Delete")) }
                        .accessibilityIdentifier("configuration-center.rules.source.delete")
                }
            }
        }
    }
}

 
 
 
 
 
public struct ClashMacUnchangedPage<Key: Equatable, Content: View>: View, Equatable {
    let key: Key
    @ViewBuilder let content: () -> Content

    public init(key: Key, @ViewBuilder content: @escaping () -> Content) {
        self.key = key
        self.content = content
    }

    public var body: some View { content() }

    public nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.key == rhs.key }
}
