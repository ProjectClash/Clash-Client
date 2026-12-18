import ClashClientKit
import ClashClientUI
import Combine
import SwiftUI

 
 
public struct ClashMacRuleEditorState: Equatable, Sendable {
    public var draft: ConfigurationRuleDraft
    public var localSets: [ConfigurationLocalRuleSet]
    public var resetDocument: String
     
     
     
     
     
    public var keptRuleCount: Int?

    public init(draft: ConfigurationRuleDraft, localSets: [ConfigurationLocalRuleSet], resetDocument: String,
                keptRuleCount: Int? = nil) {
        self.draft = draft
        self.localSets = localSets
        self.resetDocument = resetDocument
        self.keptRuleCount = keptRuleCount
    }
}

 
 
public struct ClashMacRuleEditorActions {
     
    public var load: @MainActor () async throws -> ClashMacRuleEditorState
     
     
    public var save: @MainActor (ConfigurationRuleDraft) async throws -> ConfigurationRuleDraft
     
    public var saveLocal: @MainActor (ConfigurationLocalRuleSet) async throws -> ClashMacRuleEditorState
     
    public var deleteLocal: @MainActor (String) async throws -> ClashMacRuleEditorState
     
    public var copy: @MainActor (ConfigurationRuleDraft, String) async throws -> Void
     
     
     
     
     
     
    public var download: @MainActor (String) async throws -> ConfigurationRuleSetContent
     
     
     
     
     
     
    public var candidates: (@MainActor () async throws -> ConfigurationRuleTargetCandidates)? = nil
     
     
     
    public var targetSearch: ClashRuleTargetSearchHook? = nil
     
     
     
    public var geoValues: ClashMacGeoValueLoader? = nil
    public var documentText: (@Sendable (String) throws -> String)? = nil
     
     
     
    public var rulesHaveSwitches = true
     
     
     
     
    public var deleted: (@MainActor (String, @escaping @MainActor () async -> Bool) -> Void)? = nil
     
     
     
     
     
    public var deleteLocalRestorably: (@MainActor (String) async throws -> ClashMacLocalRuleSetDeletion)? = nil
    public var documentFromText: (@Sendable (String) throws -> String)? = nil
     
     
     
     
     
    public var checkSourceText: ClashMacRuleSourceCheck? = nil
     
     
    public var sourceEditor: (@MainActor (Binding<String>, ClashMacSourceMark?) -> AnyView)? = nil
     
     
     
     
    public var keptRulesPane: (@MainActor () -> AnyView)? = nil
     
     
    public var keptRulesNote: ClashDisplayText? = nil
     
     
     
    public var groupExcludes: ClashMacGroupExcludesHook? = nil
     
     
     
    public var groupDeleted: (@MainActor (ConfigurationRuleGroupDeletion) -> Void)? = nil
     
     
     
     
     
    public var changeNote: (@MainActor () -> String?)? = nil
     
     
     
    public var libraryGeneration: (@MainActor () -> UInt64)? = nil

    public init(
        load: @escaping @MainActor () async throws -> ClashMacRuleEditorState,
        save: @escaping @MainActor (ConfigurationRuleDraft) async throws -> ConfigurationRuleDraft,
        saveLocal: @escaping @MainActor (ConfigurationLocalRuleSet) async throws -> ClashMacRuleEditorState,
        deleteLocal: @escaping @MainActor (String) async throws -> ClashMacRuleEditorState,
        copy: @escaping @MainActor (ConfigurationRuleDraft, String) async throws -> Void,
        download: @escaping @MainActor (String) async throws -> ConfigurationRuleSetContent
    ) {
        self.load = load
        self.save = save
        self.saveLocal = saveLocal
        self.deleteLocal = deleteLocal
        self.copy = copy
        self.download = download
    }

    public static var unavailable: ClashMacRuleEditorActions {
        ClashMacRuleEditorActions(
            load: { throw ConfigurationLibraryError.unreadable },
            save: { _ in throw ConfigurationLibraryError.unreadable },
            saveLocal: { _ in throw ConfigurationLibraryError.unreadable },
            deleteLocal: { _ in throw ConfigurationLibraryError.unreadable },
            copy: { _, _ in throw ConfigurationLibraryError.unreadable },
            download: { _ in throw ConfigurationLibraryError.unreadable }
        )
    }
}

 
 
public struct ClashMacLocalRuleSetDeletion {
     
     
    public let state: ClashMacRuleEditorState?
    public let undo: @MainActor () async -> Bool

    public init(state: ClashMacRuleEditorState?, undo: @escaping @MainActor () async -> Bool) {
        self.state = state
        self.undo = undo
    }

     
     
     
     
     
    @MainActor
    public static func done(reading read: @MainActor () async throws -> ClashMacRuleEditorState,
                            undo: @escaping @MainActor () async -> Bool) async throws -> ClashMacLocalRuleSetDeletion {
        ClashMacLocalRuleSetDeletion(state: try? await read(), undo: undo)
    }
}

 
 
 
@MainActor
final class ClashMacRuleEditorUndone: ObservableObject {
    @Published private(set) var count = 0

    func restored() { count += 1 }
}

 
 
 
 
 
 
 
@MainActor
final class ClashMacRuleEditorFollowing: ObservableObject {
    private var running = false
    private var owed = false
     
    private var caughtUp: UInt64?

     
     
    func ask(at generation: UInt64?, forced: Bool) -> Bool {
        if !forced, let generation, generation == caughtUp { return false }
        guard !running else {
            owed = true
            return false
        }
        running = true
        return true
    }

     
    func done(at generation: UInt64?) -> Bool {
        if let generation { caughtUp = generation }
        if owed {
            owed = false
            return true
        }
        running = false
        return false
    }

     
    func wrote(at generation: UInt64?) {
        if let generation { caughtUp = generation }
    }
}

 
 
 
public enum ClashMacRuleSetKey {
    public static func catalog(_ entry: ConfigurationRuleCatalogEntry) -> String { "catalog-" + entry.id }
    public static func local(_ set: ConfigurationLocalRuleSet) -> String { "local-" + set.id }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
public struct ClashMacRuleEditorSheet: View {
    private enum Sheet: Identifiable {
        case rule(UUID?)
         
        case subRuleRow(UUID, UUID?)
         
        case subRuleName(UUID?)
        case group(UUID?)
        case ruleSet(String?)
        case duplicate
        var id: String {
            switch self {
            case .rule(let id): "rule-\(id?.uuidString ?? "new")"
            case .subRuleRow(let subRule, let id): "sub-rule-\(subRule.uuidString)-\(id?.uuidString ?? "new")"
            case .subRuleName(let id): "sub-rule-name-\(id?.uuidString ?? "new")"
            case .group(let id): "group-\(id?.uuidString ?? "new")"
            case .ruleSet(let id): "rule-set-\(id ?? "new")"
            case .duplicate: "duplicate"
            }
        }
    }

     
     
     
    public enum Pane: String, CaseIterable, Identifiable {
        case rules, groups, ruleSets, subRules, source
        public var id: String { rawValue }
        var title: ClashDisplayText {
            switch self {
            case .rules: .copy("Rules")
            case .groups: .copy("Policy Groups")
            case .ruleSets: .copy("Rule Sets")
            case .subRules: .copy("Sub-rules")
            case .source: .copy("Source")
            }
        }
    }

     
     
    public enum Presentation: Equatable, Sendable { case sheet, page }

     
     
     
     
     
     
     
    public struct RulesPage {
         
        public var leading: AnyView
         
        public var title: ClashDisplayText?
         
        public var addRequests: Int
         
        public var saveAsScheme: (@MainActor (String) -> Void)?
         
        public var schemeName: String
         
        public var offersRestore: Bool

        public init(leading: AnyView, title: ClashDisplayText?, addRequests: Int,
                    saveAsScheme: (@MainActor (String) -> Void)?, schemeName: String, offersRestore: Bool) {
            self.leading = leading
            self.title = title
            self.addRequests = addRequests
            self.saveAsScheme = saveAsScheme
            self.schemeName = schemeName
            self.offersRestore = offersRestore
        }
    }

    private let actions: ClashMacRuleEditorActions
    private let presentation: Presentation
    private let saved: () -> Void
     
     
     
     
    @StateObject private var dismiss = ClashDismissHandle()
     
    @StateObject private var undone = ClashMacRuleEditorUndone()
     
    @StateObject private var following = ClashMacRuleEditorFollowing()
    @Environment(\.locale) private var locale
    @Environment(\.configurationFieldCopy) private var copy
    @State private var state: ClashMacRuleEditorState?
    @State private var baseline: ConfigurationRuleDraft?
     
     
    @State private var edited = false
     
     
     
    @State private var installedRuleSets: Set<String> = []
     
     
     
     
     
     
     
    @State private var catalogSwitches = ClashStoredSwitch<String>()
    @State private var loadError: String?
    @State private var error: String?
    @State private var busy = false
    @State private var sheet: Sheet?
    @State private var confirmsDiscard = false
    @State private var confirmsReset = false
    @State private var pane: Pane = .rules
     
     
    @State private var groupPageReverts = 0
     
     
    @State private var sheetFormLeaving = ClashMacSheetFormLeaving()
     
     
    @State private var singleGroupID: UUID?
     
     
     
    @State private var ruleSelection = Set<ConfigurationRuleDraft.Row.ID>()
    @State private var nodeCandidates = ConfigurationRuleTargetCandidates(sections: [])
    @State private var sourceText = ""
     
    @State private var shownSourceText = ""
     
    @State private var sourceMark: ClashMacSourceMark?
     
     
    @State private var sourceReload = 0

     
    @State private var savesAgain = false
    @State private var saving = false
     
    @State private var resetPending = false
     
    @Environment(\.clashFeedback) private var feedback

     
     
    public enum Focus: Equatable, Sendable {
        case group(named: String)
        case ruleSet(named: String)
    }

     
    @State private var focus: Focus?

     
     
    private let singleGroup: String?
     
    private let rulesPage: RulesPage?
     
     
     
    private let relatedPage: ClashMacRelatedPage?
     
    @Environment(\.clashRulesEditQuery) private var rulesPageQuery
     
    @State private var rulesPageMatched: (query: String, raws: Set<String>)?
    @State private var confirmsRestoreInitialRules = false
    @State private var namesScheme = false
    @State private var schemeName = ""

     
     
     
     
    private let libraryGeneration: UInt64?

    public init(
        actions: ClashMacRuleEditorActions, initialPane: Pane = .rules,
        presentation: Presentation = .sheet, focus: Focus? = nil, singleGroup: String? = nil,
        rulesPage: RulesPage? = nil, relatedPage: ClashMacRelatedPage? = nil, libraryGeneration: UInt64? = nil,
        saved: @escaping () -> Void = {}
    ) {
        self.singleGroup = singleGroup
        self.rulesPage = rulesPage
        self.relatedPage = relatedPage
        self.libraryGeneration = libraryGeneration
        self.actions = actions
         
        self.presentation = rulesPage == nil ? presentation : .page
        self.saved = saved
        _pane = State(initialValue: rulesPage == nil ? initialPane : .rules)
        _focus = State(initialValue: focus)
    }

    private var dirty: Bool { edited && state != nil && baseline != nil }

    public var body: some View {
         
         
         
        let candidates = nodeCandidates
        frame
        .environment(\.clashRuleTargetSearch, actions.targetSearch)
         
         
         
        .task {
            if state == nil { await load() }
            await loadCandidates()
        }
         
         
        .onReceive(undone.$count.dropFirst()) { _ in Task { await readAgainAfterUndo() } }
         
         
        .onChange(of: libraryGeneration) { generation in Task { await followLibrary(at: generation, forced: false) } }
         
         
        .onChange(of: rulesPage?.addRequests ?? 0) { _ in
            if rulesPage != nil, state != nil, !busy { sheet = .rule(nil) }
        }
        .task(id: rulesPageSearchKey) {
            guard rulesPage != nil else { return }
            let raws = state?.draft.rows.map(\.raw) ?? []
            rulesPageMatched = await ClashMacRulesPageSearch.search(rulesPageQuery.trimmingCharacters(in: .whitespacesAndNewlines),
                                                                     in: raws, locale: locale, copy: copy, names: ruleSetNames)
        }
        .alert(Text(clash: .copy("Restore Initial Rules?")), isPresented: $confirmsRestoreInitialRules) {
            Button(role: .destructive) { reset() } label: { Text(clash: .copy("Restore Initial Rules")) }
            Button(role: .cancel) {} label: { Text(clash: .copy("Cancel")) }
        } message: {
            Text(clash: .copy("Removes the rules, renames and reordering added after the scheme was created. My Rule Sets stay."))
        }
         
        .alert(Text(clash: .copy("Save as Rule Scheme")), isPresented: $namesScheme) {
            TextField(text: $schemeName) { Text(clash: .copy("Name")) }
                .accessibilityIdentifier("rules.overview.edit.save-as-scheme.name")
            Button(role: .cancel) {} label: { Text(clash: .copy("Cancel")) }
            Button {
                let name = schemeName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { rulesPage?.saveAsScheme?(name) }
            } label: { Text(clash: .copy("Save")) }
        }
        .sheet(item: $sheet) { item in
            Group {
            if let state {
                switch item {
                case .rule(let id):
                    ClashMacRuleRowEditor(
                        draft: state.draft, rowID: id, hasSwitches: actions.rulesHaveSwitches,
                        judgesRuleSets: actions.rulesHaveSwitches,
                        nodeCandidates: candidates,
                        createGroup: { document in try mutateThrowing { draft in try draft.setGroup(document, groupID: nil) } },
                        geoValues: actions.geoValues,
                        commit: { raw, enabled, note in mutate { draft in
                            if let id {
                                draft.setRule(raw, enabled: enabled, note: note, rowID: id)
                            } else {
                                draft.insertRuleFirst(raw)
                                if let first = draft.rows.first { draft.setRule(raw, enabled: enabled, note: note, rowID: first.id) }
                            }
                        } },
                        close: { sheet = nil },
                         
                        leaving: presentation == .page ? sheetFormLeaving : nil
                    )
                case .subRuleRow(let subRuleID, let id):
                     
                     
                     
                    ClashMacRuleRowEditor(
                        draft: state.draft, rowID: id, subRuleID: subRuleID,
                        judgesRuleSets: actions.rulesHaveSwitches,
                        nodeCandidates: candidates,
                        createGroup: { document in try mutateThrowing { draft in try draft.setGroup(document, groupID: nil) } },
                        geoValues: actions.geoValues,
                        commit: { raw, _, _ in
                            do {
                                try mutateThrowing { draft in try draft.setSubRuleRow(raw, rowID: id, in: subRuleID) }
                            } catch {
                                 
                                 
                                 
                                sheetFormLeaving.sayIfGone((error as? ClashMacEditRefusal)?.message ?? ClashErrorCopy.message(error, locale: locale),
                                                           id: Self.pageOperation)
                            }
                        },
                        close: { sheet = nil },
                        leaving: presentation == .page ? sheetFormLeaving : nil
                    )
                case .subRuleName(let id):
                    ClashMacNamePrompt(
                        title: id == nil ? .copy("Add Sub-rule") : .copy("Rename Sub-rule"),
                        initial: id.flatMap { subRuleID in state.draft.subRules.first { $0.id == subRuleID }?.name } ?? "",
                        nameIdentifier: "configuration-center.rule-editor.sub-rule.name",
                        cancelIdentifier: "configuration-center.rule-editor.sub-rule.name.cancel",
                        saveIdentifier: "configuration-center.rule-editor.sub-rule.name.save",
                        commit: { name in
                            try mutateThrowing { draft in
                                if let id { try draft.renameSubRule(id, to: name) } else { try draft.addSubRule(named: name) }
                            }
                        },
                        close: { sheet = nil }
                    )
                case .group(let id):
                    ClashMacRuleGroupEditor(
                        group: id.flatMap { gid in state.draft.groups.first { $0.id == gid } },
                        all: state.draft.groups, nodeCandidates: candidates,
                        commit: { document in try mutateThrowing { draft in try draft.setGroup(document, groupID: id) } },
                        close: { sheet = nil },
                         
                        leaving: presentation == .page ? sheetFormLeaving : nil
                    )
                case .ruleSet(let id):
                    let value = id.flatMap { setID in state.localSets.first { $0.id == setID } }
                    ClashMacLocalRuleSetEditor(
                        value: value,
                        policy: value.flatMap { state.draft.ruleSetPolicy(ClashMacRuleSetKey.local($0)) }
                            ?? state.draft.groups.first?.name ?? "DIRECT",
                        candidates: Self.policyCandidates(groups: state.draft.groups, nodes: candidates),
                        geoValues: actions.geoValues,
                        download: actions.download,
                        save: { set, policy in
                             
                             
                             
                             
                             
                            try await runThrowing {
                                let next = try await actions.saveLocal(set)
                                adopt(next, keepDraft: true)
                                try mutateThrowing { draft in
                                    try draft.attachRuleSet(
                                        key: ClashMacRuleSetKey.local(set), name: set.name, rules: set.rules, policy: policy,
                                        link: set.link, behavior: set.behavior
                                    )
                                }
                            }
                        },
                        close: { sheet = nil }
                    )
                case .duplicate:
                    ClashMacNamePrompt(
                        title: .copy("Duplicate"),
                        initial: ClashCopy.string("My Rules", locale: locale),
                        nameIdentifier: "configuration-center.rule-editor.duplicate.name",
                        cancelIdentifier: "configuration-center.rule-editor.duplicate.cancel",
                        saveIdentifier: "configuration-center.rule-editor.duplicate.save",
                        commit: { name in try await runThrowing { try await actions.copy(state.draft, name); saved(); dismiss() } },
                        close: { sheet = nil }
                    )
                }
            }
            }
            .clashModalPresentation(.fitted)
             
             
            .environment(\.clashRuleTargetSearch, actions.targetSearch)
        }
        .alert(Text(clash: .copy("Discard Changes")), isPresented: $confirmsDiscard) {
            Button(role: .destructive) { dismiss() } label: { Text(clash: .copy("Discard Changes")) }
            Button(role: .cancel) {} label: { Text(clash: .copy("Cancel")) }
        } message: {
            Text(clash: .copy("Changes you don’t save are lost."))
        }
        .alert(Text(clash: .copy("Reset")), isPresented: $confirmsReset) {
            Button(role: .destructive) { reset() } label: {
                Text(clash: .copy("Reset"))
            }
            Button(role: .cancel) {} label: { Text(clash: .copy("Cancel")) }
        }
        .clashCapturesDismiss(dismiss)
         
         
         
        .onDisappear { [sheetFormLeaving, feedback] in sheetFormLeaving.pageLeft(saying: feedback) }
        .onAppear { [sheetFormLeaving] in sheetFormLeaving.pageBack() }
    }

    @ViewBuilder private var frame: some View {
        switch presentation {
        case .sheet: sheetFrame
        case .page: pageFrame
        }
    }

    private var sheetFrame: some View {
        ClashMacSheetFrame(
             
            title: .verbatim(state?.draft.labelAsRead(locale: locale) ?? ""),
            subtitle: state.map { ClashDisplayText.count($0.draft.rows.count, one: "%@ rule", other: "%@ rules") },
            width: 680,
            height: 640
        ) {
            if let state {
                content(state)
            } else {
                placeholder
            }
        } leading: {
             
             
            Button { sheet = .duplicate } label: { Text(clash: .copy("Copy Rule Scheme")) }
                .disabled(busy || state == nil)
                .accessibilityIdentifier("configuration-center.rule-editor.save-as")
            if let error {
                Text(verbatim: error).foregroundStyle(.red).font(.subheadline).lineLimit(2)
                    .accessibilityIdentifier("configuration-center.rule-editor.error")
            }
        } trailing: {
            ClashMacSheetButtons(
                closeIdentifier: "configuration-center.rule-editor.cancel",
                 
                primaryTitle: .copy("OK"),
                primaryIdentifier: "configuration-center.rule-editor.save",
                primaryDisabled: !dirty || busy,
                isBusy: busy,
                onClose: { if dirty { confirmsDiscard = true } else { dismiss() } },
                onPrimary: save
            )
        }
    }

    @ViewBuilder private var placeholder: some View {
        if let loadError {
            ClashMacSheetPlaceholder(
                title: .copy("Rule Library"), message: loadError,
                retry: { Task { await load() } },
                retryIdentifier: "configuration-center.rule-editor.retry"
            )
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

     
     
     
     
    @ViewBuilder private var pageFrame: some View {
        if rulesPage != nil {
            pageBody
                .clashFrameWatch("configuration-rule-page")
                .accessibilityIdentifier("rules.overview.edit.list")
        } else {
            pageBody
                .toolbar {
                    if let title = addTitle {
                        ToolbarItem(placement: .primaryAction) {
                            Button(action: add) {
                                Label { Text(clash: title) } icon: { Image(systemName: "plus") }
                            }
                            .help(Text(clash: title))
                            .disabled(busy || state == nil || (pane == .subRules && state?.draft.subRulesEditable == false))
                            .accessibilityIdentifier("configuration-center.rule-editor.add")
                        }
                    }
                }
                .navigationTitle(Text(clash: singleGroup.map { name in
                    .verbatim(state.flatMap { pageGroup(in: $0.draft, named: name)?.name } ?? name)
                } ?? pane.title))
                .clashFrameWatch("configuration-rule-page")
                .accessibilityIdentifier("configuration-center.rule-page.\(pane.rawValue)")
        }
    }

    private var pageBody: some View {
        VStack(spacing: 0) {
            if let error {
                Text(verbatim: error)
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("configuration-center.rule-editor.error")
                Divider()
            }
            if let state {
                paneContent(state)
            } else {
                placeholder
            }
            if rulesPage == nil, let note = Self.changeNote(actions, pane: pane, presentation: presentation) {
                Divider()
                Text(verbatim: note)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("configuration-center.rule-editor.change-note")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

     
     
     
     
     
     
    static func changeNote(_ actions: ClashMacRuleEditorActions, pane: Pane, presentation: Presentation) -> String? {
        guard presentation == .page, [Pane.rules, .ruleSets, .subRules, .groups].contains(pane) else { return nil }
        return actions.changeNote?()
    }

     
     
    private var addTitle: ClashDisplayText? {
        if singleGroup != nil { return nil }
        if state?.keptRuleCount != nil, Self.keptPanes.contains(pane) { return nil }
        return switch pane {
        case .rules: .copy("Add Rule")
        case .groups: .copy("Add Group")
        case .ruleSets: .copy("Add Rule Set")
        case .subRules: .copy("Add Sub-rule")
        case .source: nil
        }
    }

    private func add() {
        switch pane {
        case .rules: sheet = .rule(nil)
        case .groups: sheet = .group(nil)
        case .ruleSets: sheet = .ruleSet(nil)
        case .subRules: sheet = .subRuleName(nil)
        case .source: break
        }
    }

     

     
    @ViewBuilder private func paneContent(_ state: ClashMacRuleEditorState) -> some View {
        if let kept = state.keptRuleCount, Self.keptPanes.contains(pane) {
            keptPane(kept)
        } else {
            editablePane(state)
        }
    }

     
     
     
    static let keptPanes: Set<Pane> = [.rules, .ruleSets, .source]

     
     
    @ViewBuilder private func keptPane(_ count: Int) -> some View {
        let note = actions.keptRulesNote.map { ClashCopy.string(for: $0, locale: locale) }
        if pane == .rules, let list = actions.keptRulesPane {
            list()
        } else {
            ClashMacSheetPlaceholder(title: pane == .rules ? .count(count, one: "%@ rule", other: "%@ rules") : pane.title,
                                     message: note)
                .accessibilityIdentifier("configuration-center.rule-editor.kept")
        }
    }

    @ViewBuilder private func editablePane(_ state: ClashMacRuleEditorState) -> some View {
        if presentation == .page, pane == .groups, let singleGroup {
            singleGroupPage(state, named: singleGroup)
        } else {
            panes(state)
        }
    }

     
     
     
     
     
    private func pageGroup(in draft: ConfigurationRuleDraft, named name: String) -> ConfigurationRuleDraft.Group? {
        singleGroupID.flatMap { id in draft.groups.first { $0.id == id } } ?? draft.groups.first { $0.name == name }
    }

     
     
     
     
     
     
     
     
    @ViewBuilder private func singleGroupPage(_ state: ClashMacRuleEditorState, named name: String) -> some View {
        singleGroupContent(state, named: name)
            .clashMacPopsWhenGone(pageGroup(in: state.draft, named: name) == nil
                                  && baseline.map { pageGroup(in: $0, named: name) == nil } == true)
    }

    @ViewBuilder private func singleGroupContent(_ state: ClashMacRuleEditorState, named name: String) -> some View {
        if let group = pageGroup(in: state.draft, named: name) {
            ClashMacRuleGroupEditor(
                group: group, all: state.draft.groups, nodeCandidates: nodeCandidates,
                commit: { document in
                    try mutateThrowing { try $0 = ClashMacPolicyGroupPage.applying(document, to: group.id, in: $0) }
                },
                close: {},
                presentation: .page,
                groupExcludes: actions.groupExcludes,
                writeKey: { key, value in
                     
                    do {
                        try mutateThrowing { draft in
                            guard let current = draft.groups.first(where: { $0.id == group.id }) else { return }
                            let document = value.map { current.document.settingTopLevel(key, to: $0) } ?? current.document.removingTopLevel(key)
                            draft = try ClashMacPolicyGroupPage.applying(document, to: group.id, in: draft)
                        }
                        return nil
                    } catch {
                        return Self.refusal(error, locale: locale)
                    }
                },
                pageFooter: { AnyView(groupDeletion(group, state: state)) }
            )
             
            .id(groupPageReverts)
            .onAppear { singleGroupID = group.id }
        } else {
            ClashMacSheetPlaceholder(title: .copy("Policy Groups"), message: nil)
        }
    }

     
     
     
     
     
    @ViewBuilder private func groupDeletion(_ group: ConfigurationRuleDraft.Group, state: ClashMacRuleEditorState) -> some View {
        let refusal = ClashMacPolicyGroupPage.refusal(deleting: group.id, in: state.draft, locale: locale)
        Section {
            Button(role: .destructive) {
                var deletion: ConfigurationRuleGroupDeletion?
                try? mutateThrowing { deletion = try $0.deleteRoutingGroupRestorably(group.id) }
                if let deletion { actions.groupDeleted?(deletion) }
            } label: {
                 
                Text(clash: .copy("Delete Policy Group")).clashMacDestructiveLabel()
            }
            .disabled(busy || refusal != nil)
            .accessibilityIdentifier("configuration-center.rule-editor.group.delete")
        } footer: {
            if let refusal {
                Text(verbatim: refusal)
            } else {
                Text(clash: .copy(ClashTowerGroupDeletionCopy.consequence))
            }
        }
    }

    @ViewBuilder private func panes(_ state: ClashMacRuleEditorState) -> some View {
        switch pane {
        case .rules:
            List(selection: $ruleSelection) {
                if let rulesPage { rulesPage.leading }
                rulesSection(state.draft)
                if let rulesPage, rulesPageQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    rulesPageFoot(rulesPage)
                }
                 
                if presentation == .page, rulesPage == nil, let relatedPage {
                    Section {
                        ClashRoutedViewLink(onReturn: { Task { await followLibrary(at: nil, forced: true) } }) { relatedPage.open() } label: {
                            Text(clash: relatedPage.title)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("configuration-center.rule-editor.rules.rules-page")
                    }
                }
            }
                .listStyle(.inset)
                .clashMacRuleListRows()
                 
                 
                .modifier(ClashMacReturnOpens(open: ruleSelection.count == 1 && !busy
                    ? { if let id = ruleSelection.first { sheet = .rule(id) } } : nil))
                 
                 
                 
                .contextMenu(forSelectionType: ConfigurationRuleDraft.Row.ID.self) { ids in
                    if ids.count == 1, let id = ids.first, let row = state.draft.rows.first(where: { $0.id == id }) {
                        ruleMenu(row, draft: state.draft)
                    }
                }
        case .groups:
            ScrollViewReader { scroller in
            List {
                groupsSection(state.draft)
                 
                if presentation == .page, let relatedPage {
                    Section {
                        ClashRoutedViewLink(onReturn: { Task { await followLibrary(at: nil, forced: true) } }) { relatedPage.open() } label: {
                            Text(clash: relatedPage.title)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("configuration-center.rule-editor.groups.proxies-page")
                        .clashKeyboardCursorRow(Self.relatedPageStop)
                        .id(Self.relatedPageStop)
                    }
                }
            }
            .listStyle(.inset)
             
            .clashKeyboardCursor(order: { groupsCursorOrder(state.draft) }) { scroller.scrollTo($0) }
            }
        case .ruleSets:
            ScrollViewReader { scroller in
                List { ruleSetsSection(state) }
                    .listStyle(.inset)
                    .clashKeyboardCursor(order: { ruleSetsCursorOrder(state) }) { scroller.scrollTo($0) }
            }
        case .subRules:
            ScrollViewReader { scroller in
                List { subRulesSections(state.draft) }
                    .listStyle(.inset)
                    .clashKeyboardCursor(order: { subRulesCursorOrder(state.draft) }) { scroller.scrollTo($0) }
            }
        case .source: sourcePane(state)
        }
    }

     

    static var addStop: AnyHashable { "cursor.add" }
    static var relatedPageStop: AnyHashable { "cursor.related-page" }
    static func localSetStop(_ id: String) -> AnyHashable { "cursor.local-set." + id }
    static func addRuleStop(_ subRule: UUID) -> AnyHashable { "cursor.add-rule." + subRule.uuidString }

     
    private func groupsCursorOrder(_ draft: ConfigurationRuleDraft) -> [AnyHashable] {
        var order: [AnyHashable] = presentation == .sheet ? [Self.addStop] : []
        order += draft.groups.map { AnyHashable($0.id) }
        if presentation == .page, relatedPage != nil { order.append(Self.relatedPageStop) }
        return order
    }

     
     
     
    private func ruleSetsCursorOrder(_ state: ClashMacRuleEditorState) -> [AnyHashable] {
        (presentation == .sheet ? [Self.addStop] : []) + state.localSets.map { Self.localSetStop($0.id) }
    }

     
     
    private func subRulesCursorOrder(_ draft: ConfigurationRuleDraft) -> [AnyHashable] {
        guard draft.subRulesEditable else { return [] }
        var order: [AnyHashable] = presentation == .sheet ? [Self.addStop] : []
        for subRule in draft.subRules {
            order += subRule.rows.map { AnyHashable($0.id) }
            order.append(Self.addRuleStop(subRule.id))
        }
        return order
    }

    private func content(_ state: ClashMacRuleEditorState) -> some View {
        HStack(spacing: 0) {
            List(selection: $pane) {
                ForEach(Pane.allCases) { item in
                    Text(clash: item.title).tag(item)
                }
            }
            .listStyle(.sidebar)
            .frame(width: 150)
            .accessibilityIdentifier("configuration-center.rule-editor.pane")
            Divider()
            paneContent(state)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clashFrameWatch("configuration-rule-editor")
        .accessibilityIdentifier("configuration-center.rule-editor")
    }

     
     
     
    private func sourcePane(_ state: ClashMacRuleEditorState) -> some View {
        let currentJSON = Self.sourceText(state)
        return VStack(spacing: 0) {
            Group {
                 
                if let sourceEditor = actions.sourceEditor {
                    sourceEditor($sourceText, sourceMark)
                        .id(sourceReload)
                } else {
                    TextEditor(text: $sourceText)
                        .font(.body.monospaced())
                        .padding(12)
                }
            }
            .accessibilityIdentifier("configuration-center.rule-editor.source.text")
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button(role: .destructive) { confirmsReset = true } label: { Text(clash: .copy("Reset")) }
                        .disabled(busy)
                        .accessibilityIdentifier("configuration-center.rule-editor.source.reset")
                    Spacer()
                    Button { applySourceText() } label: { Text(clash: .copy("Done")) }
                        .disabled(busy || sourceText == shownSourceText)
                        .accessibilityIdentifier("configuration-center.rule-editor.source.done")
                }
                 
                 
                if presentation == .page, let feedback {
                    ClashMacFeedbackSlot(center: feedback, operations: [Self.resetOperation])
                }
            }
            .padding(10)
        }
        .task(id: currentJSON) {
             
            let convert = actions.documentText
            let text = await Task.detached { (try? convert?(currentJSON)) ?? currentJSON }.value
            shownSourceText = text
            sourceText = text
            sourceMark = nil
            sourceReload += 1
        }
    }

     
     
     
    private func applySourceText() {
        let text = sourceText
        let convert = actions.documentFromText
         
         
        let check = actions.checkSourceText
        let previous = state?.draft.currentDocument() ?? .object([])
        let readerLocale = locale
        busy = true
        Task {
            defer { busy = false }
            do {
                let root = try await Task.detached(priority: .userInitiated) {
                    try Self.sourceDocument(text, convert: convert, check: check, previous: previous, locale: readerLocale)
                }.value
                 
                 
                 
                try mutateThrowing { draft in try Self.replaceContents(of: &draft, with: root, text: text, locale: readerLocale) }
                sourceMark = nil
            } catch ClashMacRuleSourceError.foreignKeys {
                error = ClashCopy.string("Only rules and policy groups belong here. Add nodes in Node Library.", locale: locale)
                sourceMark = nil
            } catch let refused as ClashMacRuleSourceRefusal {
                error = refused.message
                 
                sourceMark = sourceText == text ? refused.line.map(ClashMacSourceMark.init(line:)) : nil
            } catch {
                self.error = ClashErrorCopy.message(error, locale: locale)
                 
                sourceMark = nil
            }
        }
    }

     
     
     
    nonisolated static func sourceDocument(_ text: String, convert: (@Sendable (String) throws -> String)?,
                                           check: ClashMacRuleSourceCheck?, previous: OrderedJSON,
                                           locale: Locale) throws -> OrderedJSON {
        let root = try OrderedJSON.parse(try convert?(text) ?? text)
        if case .object(let entries) = root,
           entries.contains(where: { !ConfigurationRuleDocument.keys.contains($0.key) }) {
            throw ClashMacRuleSourceError.foreignKeys
        }
        if let refused = try check?(text, root, previous, locale) { throw refused }
        return root
    }

     
     
     
    nonisolated static func sourceRefusal(_ error: Error, text: String, locale: Locale) -> ClashMacRuleSourceRefusal? {
        guard let refused = error as? ConfigurationRuleGroupError, case .untyped = refused else { return nil }
        let line = refused.line(in: text)
        return ClashMacRuleSourceRefusal(line: line, message: ClashCopy.string(for: refused.sourceText(line: line), locale: locale))
    }

     
     
     
    nonisolated static func replaceContents(of draft: inout ConfigurationRuleDraft, with root: OrderedJSON,
                                            text: String, locale: Locale) throws {
        do {
            try draft.replaceContents(root, requiringGroupTypes: true)
        } catch {
            throw sourceRefusal(error, text: text, locale: locale) ?? error
        }
    }

    private static func sourceText(_ state: ClashMacRuleEditorState) -> String {
        (try? state.draft.document().serialized()) ?? state.draft.originalDocument.serialized()
    }

    private func rulesSection(_ draft: ConfigurationRuleDraft) -> some View {
        Section {
             
             
            if presentation == .sheet {
                Button { sheet = .rule(nil) } label: { Text(clash: .copy("Add Rule")) }
                    .disabled(busy)
                    .accessibilityIdentifier("configuration-center.rule-editor.add-rule")
            }
             
            if draft.rows.isEmpty {
                Text(clash: .copy("No rules yet. Rules decide, top to bottom, where each connection goes."))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("configuration-center.rule-editor.rules.empty")
            }
             
             
             
            let filtering = rulesPageFiltering
             
             
            let shown = filtering ? ClashMacRulesPageSearch.shown(draft.rows.map(\.raw), query: trimmedRulesPageQuery,
                                                                  matched: rulesPageMatched) : nil
            ForEach(shown.map { shown in draft.rows.filter { shown.contains($0.raw) } } ?? draft.rows) { row in
                ruleRow(row, draft: draft)
                     
                     
                    .moveDisabled(row.isFinal || filtering)
            }
             
             
            .onMove { offsets, destination in
                guard !filtering else { return }
                mutate { $0.moveRows(fromOffsets: offsets, toOffset: destination) }
            }
        } header: {
            Text(clash: rulesPage.map { $0.title ?? .copy("Rules") } ?? .copy("Rules"))
        } footer: {
             
            if rulesPage != nil, let note = Self.changeNote(actions, pane: pane, presentation: presentation) {
                Text(verbatim: note)
                    .accessibilityIdentifier("configuration-center.rule-editor.change-note")
            }
        }
    }

    private var trimmedRulesPageQuery: String { rulesPageQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

     
    private var rulesPageFiltering: Bool { rulesPage != nil && !trimmedRulesPageQuery.isEmpty }

     
    private var rulesPageSearchKey: String {
        guard rulesPage != nil else { return "" }
        return ClashMacRulesPageSearch.key(trimmedRulesPageQuery, state?.draft.rows.map(\.raw) ?? [])
    }

     
     
    public static func finalRuleLine(_ raw: String, locale: Locale) -> String {
        ClashCopy.format("All Other Traffic → %@", locale: locale, ClashStructuredRule.parse(raw)?.target ?? "")
    }

     
     
     
    @ViewBuilder private func rulesPageFoot(_ page: RulesPage) -> some View {
        if page.saveAsScheme != nil || page.offersRestore {
            Section {
                if page.saveAsScheme != nil {
                    Button {
                        schemeName = page.schemeName
                        namesScheme = true
                    } label: { Text(clash: .copy("Save as Rule Scheme…")) }
                    .disabled(busy || state == nil)
                    .accessibilityIdentifier("rules.overview.edit.save-as-scheme")
                }
                if page.offersRestore {
                    Button(role: .destructive) { confirmsRestoreInitialRules = true } label: {
                        Text(clash: .copy("Restore Initial Rules…")).clashMacDestructiveLabel()
                    }
                    .disabled(busy || state == nil)
                    .accessibilityIdentifier("rules.overview.edit.restore")
                }
            }
        }
    }

     
     
    private var ruleSetNames: [String: String] {
        Dictionary((state?.localSets ?? []).map { ("local-" + $0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private func ruleRow(_ row: ConfigurationRuleDraft.Row, draft: ConfigurationRuleDraft) -> some View {
        let enabled = draft.isEnabled(row.raw)
        let note = draft.note(for: row.raw)
        return HStack(spacing: ClashTheme.Spacing.compact) {
             
             
             
            if actions.rulesHaveSwitches {
                Toggle(isOn: Binding(
                    get: { enabled },
                    set: { on in mutate { $0.setRule(row.raw, enabled: on, note: note, rowID: row.id) } }
                )) {
                    Text(clash: .copy("Enabled"))
                }
                .toggleStyle(.checkbox)
                .labelsHidden()
                 
                 
                 
                 
                .accessibilityIdentifier("configuration-center.rule-editor.rule-enabled.\(row.id.uuidString)")
            }
             
             
             
             
             
            if presentation == .page {
                 
                 
                ClashRoutedViewLink(showsDisclosureIndicator: false) { ruleDetailPage(row, draft: draft) } label: {
                    ruleLabel(row, enabled: enabled, note: note)
                }
                .accessibilityIdentifier("configuration-center.rule-editor.rule.\(row.id.uuidString)")
            } else {
                Button { sheet = .rule(row.id) } label: { ruleLabel(row, enabled: enabled, note: note) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("configuration-center.rule-editor.rule.\(row.id.uuidString)")
            }
        }
        .disabled(busy)
    }

     
     
    private func ruleLabel(_ row: ConfigurationRuleDraft.Row, enabled: Bool, note: String) -> some View {
        VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
             
            if rulesPage != nil, row.isFinal {
                Text(verbatim: Self.finalRuleLine(row.raw, locale: locale))
                    .opacity(enabled ? 1 : 0.5)
            } else {
                ConfigurationRuleRow(row.raw, ruleSetNames: ruleSetNames)
                    .opacity(enabled ? 1 : 0.5)
            }
            if !note.isEmpty {
                Text(verbatim: note).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

     
    private func ruleDetailPage(_ row: ConfigurationRuleDraft.Row, draft: ConfigurationRuleDraft) -> some View {
        ClashMacRuleRowEditor(
            draft: draft, rowID: row.id, hasSwitches: actions.rulesHaveSwitches,
            judgesRuleSets: actions.rulesHaveSwitches,
            nodeCandidates: nodeCandidates,
            createGroup: { document in try mutateThrowing { draft in try draft.setGroup(document, groupID: nil) } },
            geoValues: actions.geoValues,
            presentation: .page,
            commit: { raw, enabled, note in mutate { $0.setRule(raw, enabled: enabled, note: note, rowID: row.id) } },
            close: {}
        )
        .navigationTitle(Text(clash: .copy("Rule")))
    }

     
    @ViewBuilder
    private func ruleMenu(_ row: ConfigurationRuleDraft.Row, draft: ConfigurationRuleDraft) -> some View {
        let enabled = draft.isEnabled(row.raw)
        let note = draft.note(for: row.raw)
        Button { sheet = .rule(row.id) } label: { Text(clash: .copy("Edit")) }
        if actions.rulesHaveSwitches {
            Button {
                mutate { $0.setRule(row.raw, enabled: !enabled, note: note, rowID: row.id) }
            } label: {
                Text(clash: .copy("Enabled"))
            }
        }
        Divider()
         
         
         
         
        Button { mutate { $0.moveRow(row.id, offset: -1) } } label: { Text(clash: .copy("Move Up")) }
            .disabled(busy || row.isFinal || draft.rows.first?.id == row.id)
             
            .disabled(rulesPageFiltering)
        Button { mutate { $0.moveRow(row.id, offset: 1) } } label: { Text(clash: .copy("Move Down")) }
            .disabled(busy || row.isFinal || Self.isRowAboveFinal(row, in: draft))
            .disabled(rulesPageFiltering)
        Divider()
        Button(role: .destructive) {
            let restore = Self.restoring(rule: row.id, in: draft)
            mutate { $0.remove([row.id]) }
            offerUndo(of: row.raw) { draft in restore(&draft) }
        } label: { Text(clash: .copy("Delete")) }
            .disabled(busy)
    }

     
     
    static let groupIconSize: CGFloat = 22

     
     
    static func routeName(_ route: ConfigurationRuleCatalogDefaultRoute, locale: Locale,
                          copy: ConfigurationFieldCopy = .shared) -> String {
        switch route {
        case .direct: return ConfigurationRuleWords.targetName("DIRECT", locale: locale, copy: copy)
        case .reject: return ConfigurationRuleWords.targetName("REJECT", locale: locale, copy: copy)
        case .proxy: return ClashCopy.string(for: .copy("Proxy"), locale: locale)
        }
    }

    private func groupsSection(_ draft: ConfigurationRuleDraft) -> some View {
         
         
        let typeNames = ClashMacValueWords.valueNames(path: "proxy-groups[*].type", copy: copy, locale: locale)
        return Section {
            if presentation == .sheet {
                Button { sheet = .group(nil) } label: { Text(clash: .copy("Add Group")) }
                    .disabled(busy)
                    .accessibilityIdentifier("configuration-center.rule-editor.add-group")
                    .clashKeyboardCursorRow(Self.addStop) { if !busy { sheet = .group(nil) } }
                    .id(Self.addStop)
            }
            if draft.groups.isEmpty {
                Text(clash: .copy("No policy groups yet. A group chooses which node traffic goes through."))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("configuration-center.rule-editor.groups.empty")
            }
            ForEach(draft.groups) { group in
                 
                Button { sheet = .group(group.id) } label: {
                    HStack(spacing: ClashTheme.Spacing.compact) {
                         
                         
                         
                         
                        ClashTowerGroupIconView(icon: ClashTowerGroupIcon.read(group.document), size: Self.groupIconSize) { EmptyView() }
                        VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                            Text(verbatim: group.name)
                            Text(verbatim: ClashMacValueWords.groupKind(group.type, names: typeNames, locale: locale)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: ClashTheme.Spacing.row)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .contextMenu {
                    Button { sheet = .group(group.id) } label: { Text(clash: .copy("Edit")) }
                    Divider()
                    Button { moveGroup(group.id, up: true, in: draft) } label: { Text(clash: .copy("Move Up")) }
                        .disabled(draft.groups.first?.id == group.id)
                    Button { moveGroup(group.id, up: false, in: draft) } label: { Text(clash: .copy("Move Down")) }
                        .disabled(draft.groups.last?.id == group.id)
                    Divider()
                    Button(role: .destructive) {
                        try? mutateThrowing { try $0.removeGroups([group.id]) }
                    } label: {
                        Text(clash: .copy("Delete"))
                    }
                }
                .accessibilityIdentifier("configuration-center.rule-editor.group.\(group.id.uuidString)")
                .clashKeyboardCursorRow(group.id) { if !busy { sheet = .group(group.id) } }
            }
             
             
            .onMove { offsets, destination in
                mutate { $0.moveGroups(Self.movedGroups(offsets, in: $0.groups), before: Self.groupAfter(destination, moving: offsets, in: $0.groups)) }
            }
        } header: {
            Text(clash: .copy("Policy Groups"))
        }
    }

     
    static func movedGroups(_ offsets: IndexSet, in groups: [ConfigurationRuleDraft.Group]) -> Set<UUID> {
        Set(offsets.filter { groups.indices.contains($0) }.map { groups[$0].id })
    }

     
     
     
    static func groupAfter(_ destination: Int, moving offsets: IndexSet, in groups: [ConfigurationRuleDraft.Group]) -> UUID? {
        guard destination < groups.count else { return nil }
        return groups[destination...].enumerated().first { !offsets.contains(destination + $0.offset) }?.element.id
    }

    private func ruleSetsSection(_ state: ClashMacRuleEditorState) -> some View {
        Group {
            Section {
                if presentation == .sheet {
                    Button { sheet = .ruleSet(nil) } label: { Text(clash: .copy("Add Rule Set")) }
                        .disabled(busy)
                        .accessibilityIdentifier("configuration-center.rule-editor.add-rule-set")
                        .clashKeyboardCursorRow(Self.addStop) { if !busy { sheet = .ruleSet(nil) } }
                        .id(Self.addStop)
                }
                 
                 
                 
                 
                 
                 
                ForEach(state.localSets) { set in
                    let key = ClashMacRuleSetKey.local(set)
                    Toggle(isOn: Binding(
                        get: { installedRuleSets.contains(key) },
                        set: { _ in
                            try? mutateThrowing { value in
                                if value.containsRuleSet(key) { value.removeRuleSet(key) }
                                else { try value.addRuleSet(key: key, name: set.name, rules: set.rules, defaultRoute: "proxy",
                                                            link: set.link, behavior: set.behavior) }
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                            Text(verbatim: set.name)
                            Text(clash: .count(set.ruleCount, one: "%@ rule", other: "%@ rules"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .accessibilityIdentifier("configuration-center.rule-editor.local.\(set.id)")
                     
                    .clashKeyboardCursorRow(Self.localSetStop(set.id)) {
                        try? mutateThrowing { value in
                            if value.containsRuleSet(key) { value.removeRuleSet(key) }
                            else { try value.addRuleSet(key: key, name: set.name, rules: set.rules, defaultRoute: "proxy",
                                                        link: set.link, behavior: set.behavior) }
                        }
                    }
                    .id(Self.localSetStop(set.id))
                    .contextMenu {
                         
                        Button { sheet = .ruleSet(set.id) } label: { Text(clash: .copy("Edit")) }
                        Button(role: .destructive) {
                            Task {
                                await run {
                                     
                                     
                                    if presentation == .page, actions.deleted != nil, let restorably = actions.deleteLocalRestorably {
                                        let deletion = try await restorably(set.id)
                                        adopt(deletion, of: set)
                                        offerUndo(of: set.name, undo: deletion.undo)
                                    } else {
                                        let next = try await actions.deleteLocal(set.id)
                                        adopt(next, keepDraft: true)
                                    }
                                }
                            }
                        } label: {
                            Text(clash: .copy("Delete"))
                        }
                    }
                }
            } header: {
                Text(clash: .copy("My Rules"))
            }
            Section {
                ForEach(ConfigurationRuleCatalog.builtIn.entries) { entry in
                    let key = ClashMacRuleSetKey.catalog(entry)
                    VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                        ClashStoredToggle(catalogSwitches, key: key, stored: installedRuleSets.contains(key),
                                          identifier: "configuration-center.rule-editor.catalog.\(entry.id)",
                                          set: { pressCatalog(entry, key: key, $0) }) {
                            HStack(spacing: ClashTheme.Spacing.compact) {
                                VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                                    Text(verbatim: entry.displayName)
                                    Text(verbatim: Self.routeName(entry.defaultRoute, locale: locale, copy: copy))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                ClashMacStoredWriting(catalogSwitches, key: key)
                            }
                        }
                        .toggleStyle(.checkbox)
                        ClashStoredFailure(catalogSwitches, key: key) { failure in
                            Text(verbatim: failure).font(.subheadline).foregroundStyle(.red)
                                .accessibilityIdentifier("configuration-center.rule-editor.catalog.error")
                        }
                    }
                }
            } header: {
                Text(clash: .copy("Rule Sets"))
            }
        }
    }

     
     
     
    @ViewBuilder private func subRulesSections(_ draft: ConfigurationRuleDraft) -> some View {
        if !draft.subRulesEditable {
            Section {
                Text(clash: .copy("These sub-rules can only be changed in the source."))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("configuration-center.rule-editor.sub-rules.source-only")
            }
        } else {
            if presentation == .sheet {
                Section {
                    Button { sheet = .subRuleName(nil) } label: { Text(clash: .copy("Add Sub-rule")) }
                        .disabled(busy)
                        .accessibilityIdentifier("configuration-center.rule-editor.add-sub-rule")
                        .clashKeyboardCursorRow(Self.addStop) { if !busy { sheet = .subRuleName(nil) } }
                        .id(Self.addStop)
                }
            }
            if draft.subRules.isEmpty {
                Section {
                    Text(clash: .copy("No sub-rules yet. Put a few rules together under one name, and other rules can use them."))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("configuration-center.rule-editor.sub-rules.empty")
                }
            }
            ForEach(draft.subRules) { subRule in
                Section {
                     
                     
                    ForEach(Array(subRule.rows.enumerated()), id: \.element.id) { index, row in
                        subRuleRow(row, at: index, in: subRule)
                            .moveDisabled(row.isFinal && index == subRule.rows.count - 1)
                            .clashKeyboardCursorRow(row.id) { if !busy { sheet = .subRuleRow(subRule.id, row.id) } }
                    }
                    .onMove { offsets, destination in
                        mutate { $0.moveSubRuleRows(fromOffsets: offsets, toOffset: destination, in: subRule.id) }
                    }
                     
                     
                    Button { sheet = .subRuleRow(subRule.id, nil) } label: { Text(clash: .copy("Add Rule")) }
                        .disabled(busy)
                        .accessibilityIdentifier("configuration-center.rule-editor.sub-rule.add-rule")
                        .clashKeyboardCursorRow(Self.addRuleStop(subRule.id)) { if !busy { sheet = .subRuleRow(subRule.id, nil) } }
                        .id(Self.addRuleStop(subRule.id))
                } header: {
                    subRuleHeader(subRule, used: draft.subRuleUses(of: subRule.name) > 0)
                }
            }
        }
    }

    private func subRuleHeader(_ subRule: ConfigurationRuleDraft.SubRule, used: Bool) -> some View {
        HStack(spacing: ClashTheme.Spacing.compact) {
            Text(verbatim: subRule.name)
             
            if !used { Text(clash: .copy("Unused")).foregroundStyle(.secondary) }
            Spacer(minLength: ClashTheme.Spacing.row)
            Menu {
                Button { sheet = .subRuleName(subRule.id) } label: { Text(clash: .copy("Rename…")) }
                Divider()
                Button(role: .destructive) {
                    guard let draft = state?.draft else { return }
                    let restoreSubRule = Self.restoring(subRule: subRule.id, in: draft)
                     
                    guard (try? mutateThrowing { try $0.removeSubRule(subRule.id) }) != nil else { return }
                    offerUndo(of: subRule.name) { draft in try restoreSubRule(&draft) }
                } label: {
                    Text(clash: .copy("Delete"))
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(busy)
            .accessibilityIdentifier("configuration-center.rule-editor.sub-rule.menu.\(subRule.id.uuidString)")
        }
    }

    private func subRuleRow(_ row: ConfigurationRuleDraft.Row, at index: Int, in subRule: ConfigurationRuleDraft.SubRule) -> some View {
        let count = subRule.rows.count
         
        let lastMovable = subRule.rows.last?.isFinal == true ? count - 2 : count - 1
        let pinned = row.isFinal && index == count - 1
         
        return Button { sheet = .subRuleRow(subRule.id, row.id) } label: {
            ConfigurationRuleRow(row.raw, ruleSetNames: ruleSetNames)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .contextMenu {
            Button { sheet = .subRuleRow(subRule.id, row.id) } label: { Text(clash: .copy("Edit")) }
            Divider()
            Button { mutate { $0.moveSubRuleRow(row.id, offset: -1, in: subRule.id) } } label: { Text(clash: .copy("Move Up")) }
                .disabled(pinned || index == 0)
            Button { mutate { $0.moveSubRuleRow(row.id, offset: 1, in: subRule.id) } } label: { Text(clash: .copy("Move Down")) }
                .disabled(pinned || index >= lastMovable)
            Divider()
            Button(role: .destructive) {
                guard let draft = state?.draft else { return }
                let restoreRow = Self.restoring(subRuleRow: row.id, in: subRule.id, of: draft)
                mutate { $0.removeSubRuleRows([row.id], in: subRule.id) }
                offerUndo(of: row.raw) { draft in restoreRow(&draft) }
            } label: { Text(clash: .copy("Delete")) }
        }
        .accessibilityIdentifier("configuration-center.rule-editor.sub-rule.row.\(row.id.uuidString)")
    }

     

     
     
     
    nonisolated static func installedRuleSets(in draft: ConfigurationRuleDraft) -> Set<String> {
        var keys = Set<String>()
        for row in draft.rows where row.raw.hasPrefix("RULE-SET,") {
            let parts = row.raw.split(separator: ",", maxSplits: 2, omittingEmptySubsequences: false)
            if parts.count == 3 { keys.insert(String(parts[1])) }
        }
        return keys
    }

     
     
     
     
     
    static func groupName(in document: OrderedJSON) -> String? {
        guard case let .string(name)? = document.topLevelValue("name"), !name.isEmpty else { return nil }
        return name
    }

    static func policyCandidates(
        groups: [ConfigurationRuleDraft.Group], nodes: ConfigurationRuleTargetCandidates
    ) -> ConfigurationRuleTargetCandidates {
        let named = ConfigurationRuleTargetCandidates.make(groups: groups.map(\.name), sources: [])
        return ConfigurationRuleTargetCandidates(sections: named.sections + nodes.sections.filter { $0.kind == .source })
    }

    private func mutate(_ change: (inout ConfigurationRuleDraft) -> Void) {
        guard var current = state else { return }
        change(&current.draft)
        state = current
        installedRuleSets = Self.installedRuleSets(in: current.draft)
        edited = true
        error = nil
        saveOnPage()
    }

     
     
     
     
     
    private func offerUndo(of label: String, _ restore: @escaping (inout ConfigurationRuleDraft) throws -> Void) {
        guard presentation == .page, let deleted = actions.deleted else { return }
        let actions = self.actions, undone = self.undone
        deleted(label) { [weak undone] in await Self.undo(restore, actions: actions, told: undone) }
    }

     
     
    private func offerUndo(of label: String, undo: @escaping @MainActor () async -> Bool) {
        guard presentation == .page, let deleted = actions.deleted else { return }
        let undone = self.undone
        deleted(label) { [weak undone] in
            guard await undo() else { return false }
            undone?.restored()
            return true
        }
    }

     
     
     
    static func undo(_ restore: @escaping (inout ConfigurationRuleDraft) throws -> Void, actions: ClashMacRuleEditorActions,
                     told: ClashMacRuleEditorUndone?) async -> Bool {
        do {
            var draft = try await actions.load().draft
            let before = draft
            try restore(&draft)
            guard draft != before else { return false }
            _ = try await actions.save(draft)
            told?.restored()
            return true
        } catch {
            return false
        }
    }

     
     
    private func readAgainAfterUndo() async {
        while saving { try? await Task.sleep(nanoseconds: 50_000_000) }
        guard let next = try? await actions.load() else { return }
        adopt(next, keepDraft: false)
         
         
        error = nil
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
    private func followLibrary(at generation: UInt64?, forced: Bool) async {
        guard presentation == .page, state != nil,
              following.ask(at: actions.libraryGeneration?() ?? generation, forced: forced) else { return }
        var readAt: UInt64?
        repeat {
            readAt = await readFollowingLibrary()
        } while following.done(at: readAt)
    }

     
     
    private func readFollowingLibrary() async -> UInt64? {
        while saving { try? await Task.sleep(nanoseconds: 50_000_000) }
        let at = actions.libraryGeneration?()
        let before = state
        guard !edited, let read = try? await actions.load(), !edited, !saving, let next = Self.followed(read, before: before, now: state) else { return at }
        adopt(next, keepDraft: false)
        return at
    }

     
     
     
     
     
     
     
    static func followed(_ read: ClashMacRuleEditorState, before: ClashMacRuleEditorState?,
                         now: ClashMacRuleEditorState?) -> ClashMacRuleEditorState? {
        guard let now, now == before else { return nil }
        var next = read
        next.draft = read.draft.preservingIdentity(from: now.draft)
        return next == now ? nil : next
    }

     
     
     
    static func restoring(rule id: UUID, in draft: ConfigurationRuleDraft) -> (inout ConfigurationRuleDraft) -> Void {
        guard let index = draft.rows.firstIndex(where: { $0.id == id }) else { return { _ in } }
        let raw = draft.rows[index].raw, enabled = draft.isEnabled(raw), note = draft.note(for: raw)
        let next = draft.rows.dropFirst(index + 1).first?.raw
        return { draft in
            guard !draft.rows.contains(where: { $0.raw == raw }) else { return }
            draft.insertRuleFirst(raw)
            guard let first = draft.rows.first else { return }
            draft.setRule(raw, enabled: enabled, note: note, rowID: first.id)
            let before = next.flatMap { next in draft.rows.dropFirst().first { $0.raw == next }?.id }
                ?? draft.rows.last { $0.isFinal }?.id
            if let before { draft.move([first.id], before: before) }
        }
    }

     
     
    static func restoring(subRuleRow id: UUID, in subRuleID: UUID,
                          of draft: ConfigurationRuleDraft) -> (inout ConfigurationRuleDraft) -> Void {
        guard let subRule = draft.subRules.first(where: { $0.id == subRuleID }),
              let index = subRule.rows.firstIndex(where: { $0.id == id }) else { return { _ in } }
        let raw = subRule.rows[index].raw, name = subRule.name
        return { draft in
            guard let now = draft.subRules.first(where: { $0.name == name }), !now.rows.contains(where: { $0.raw == raw }),
                  (try? draft.setSubRuleRow(raw, rowID: nil, in: now.id)) != nil,
                  let added = draft.subRules.first(where: { $0.name == name })?.rows.lastIndex(where: { $0.raw == raw })
            else { return }
            draft.moveSubRuleRows(fromOffsets: IndexSet(integer: added), toOffset: index, in: now.id)
        }
    }

     
     
    static func restoring(subRule id: UUID, in draft: ConfigurationRuleDraft) -> (inout ConfigurationRuleDraft) throws -> Void {
        guard let index = draft.subRules.firstIndex(where: { $0.id == id }) else { return { _ in } }
        let saved = draft.subRules[index]
        return { draft in try draft.insertSubRule(saved, at: index) }
    }

     
     
    private func mutateThrowing(_ change: (inout ConfigurationRuleDraft) throws -> Void) throws {
        guard var current = state else { return }
        do {
            try change(&current.draft)
            state = current
            installedRuleSets = Self.installedRuleSets(in: current.draft)
            edited = true
            error = nil
            saveOnPage()
        } catch let refused as ClashMacRuleSourceRefusal {
             
            throw refused
        } catch {
            let message = Self.refusal(error, locale: locale)
            self.error = message
            throw ClashMacEditRefusal(message: message)
        }
    }

     
     
     
     
     
     
    static func refusal(_ error: Error, locale: Locale) -> String {
        if error is ConfigurationSubRuleError { return ClashConfigurationSubRuleCopy.message(error, locale: locale) }
        if error is ConfigurationRuleGroupError { return ClashConfigurationRuleGroupCopy.message(error, locale: locale) }
        return ClashErrorCopy.message(error, locale: locale)
    }

     
     
     
     
     
     
    private func saveOnPage() {
        guard presentation == .page else { return }
        savesAgain = true
        guard !saving else { return }
        saving = true
        Task { await writeChanges() }
    }

    private func writeChanges() async {
        defer { saving = false }
        while savesAgain, let snapshot = state?.draft {
            savesAgain = false
            do {
                let written = try await actions.save(snapshot)
                baseline = written
                guard var current = state else { return }
                if savesAgain {
                    current.draft = current.draft.continuing(after: written)
                } else {
                    current.draft = written
                    edited = false
                }
                state = current
                installedRuleSets = Self.installedRuleSets(in: current.draft)
                 
                following.wrote(at: actions.libraryGeneration?())
                saved()
            } catch {
                savesAgain = false
                let message = Self.refusal(error, locale: locale)
                if let stored = try? await actions.load() { adopt(stored, keepDraft: false) }
                groupPageReverts += 1
                if resetPending {
                     
                    resetPending = false
                    feedback?.say(ClashMacFeedbackSentences.couldNotSave(reason: message, id: Self.resetOperation),
                                  operation: Self.resetOperation)
                } else if let bar = sheetFormLeaving.barOnceGone {
                     
                     
                     
                    bar.sayWithoutCoveringAnUndo(ClashMacFeedbackSentences.couldNotSave(reason: message, id: Self.pageOperation),
                                                 operation: Self.pageOperation)
                } else {
                    self.error = message
                }
                return
            }
        }
        if resetPending {
            resetPending = false
            feedback?.say(ClashMacFeedbackSentences.reset(state?.draft.label ?? "", id: Self.resetOperation),
                          operation: Self.resetOperation)
        }
    }

    static let resetOperation = "rule-editor.reset"
     
    static let pageOperation = "rule-editor.page"

     
     
     
    private func reset() {
        guard let state else { return }
        resetPending = presentation == .page
        do {
            try mutateThrowing { draft in try draft.replaceContents(OrderedJSON.parse(state.resetDocument)) }
             
             
            sourceText = shownSourceText
            sourceMark = nil
            sourceReload += 1
        } catch {
             
            resetPending = false
        }
    }

     
     
     
     
    static func isRowAboveFinal(_ row: ConfigurationRuleDraft.Row, in draft: ConfigurationRuleDraft) -> Bool {
        let rows = draft.rows
        guard rows.count >= 2, rows[rows.count - 1].isFinal else { return false }
        return rows[rows.count - 2].id == row.id
    }

    private func moveGroup(_ id: UUID, up: Bool, in draft: ConfigurationRuleDraft) {
        guard let index = draft.groups.firstIndex(where: { $0.id == id }) else { return }
        let target: UUID?
        if up {
            guard index > 0 else { return }
            target = draft.groups[index - 1].id
        } else {
            guard index + 1 < draft.groups.count else { return }
            target = index + 2 < draft.groups.count ? draft.groups[index + 2].id : nil
        }
        mutate { $0.moveGroups([id], before: target) }
    }

     
     
    private func pressCatalog(_ entry: ConfigurationRuleCatalogEntry, key: String, _ on: Bool) {
        catalogSwitches.press(key, on) { on in
            guard on != (state?.draft.containsRuleSet(key) ?? false) else { return }
            guard on else { return mutate { $0.removeRuleSet(key) } }
            let read: ConfigurationRuleSetContent
            do {
                read = try await actions.download(entry.sourceURLString)
            } catch {
                throw ClashMacStoredRefusal(message: ClashErrorCopy.message(error, locale: locale))
            }
            do {
                 
                 
                try mutateThrowing { value in
                    try value.addRuleSet(key: key, name: entry.displayName, rules: read.rules,
                                         defaultRoute: entry.defaultRoute.rawValue, link: read.link, behavior: read.behavior)
                }
            } catch let refusal as ClashMacEditRefusal {
                 
                error = nil
                throw ClashMacStoredRefusal(message: refusal.message)
            }
        }
    }

     

     
     
    private func loadCandidates() async {
        guard let candidates = actions.candidates, let loaded = try? await candidates() else { return }
        nodeCandidates = ConfigurationRuleTargetCandidates(sections: loaded.sections.filter { $0.kind == .source || $0.kind == .providers })
    }

    private func load() async {
        loadError = nil
        do {
            let loaded = try await actions.load()
            adopt(loaded, keepDraft: false)
            openFocus(in: loaded.draft)
        } catch {
            loadError = ClashErrorCopy.message(error, locale: locale)
        }
    }

     
    private func openFocus(in draft: ConfigurationRuleDraft) {
        guard let focus else { return }
        self.focus = nil
        switch focus {
        case .group(let name):
            if let group = draft.groups.first(where: { $0.name == name }) { sheet = .group(group.id) }
        case .ruleSet(let name):
            sheet = .ruleSet(name)
        }
    }

     
     
     
    private func adopt(_ deletion: ClashMacLocalRuleSetDeletion, of set: ConfigurationLocalRuleSet) {
        if let next = deletion.state { adopt(next, keepDraft: true) } else { state?.localSets.removeAll { $0.id == set.id } }
    }

     
     
     
     
    static func leftOutNames(_ keys: [String], before: [ConfigurationLocalRuleSet],
                             after: [ConfigurationLocalRuleSet]) -> [String] {
        keys.map { key in (after + before).first { "local-" + $0.id == key }?.name ?? key }
    }

     
     
     
    private func adopt(_ next: ClashMacRuleEditorState, keepDraft: Bool) {
        if keepDraft, var current = state {
             
             
             
             
            let before = current.localSets
            let rebased = current.draft.rebased(onto: next.draft)
            current.draft = rebased.draft
            current.localSets = next.localSets
            current.resetDocument = next.resetDocument
            state = current
            baseline = next.draft
            installedRuleSets = Self.installedRuleSets(in: rebased.draft)
            if !rebased.droppedRuleSets.isEmpty {
                let names = Self.leftOutNames(rebased.droppedRuleSets, before: before, after: next.localSets)
                error = ClashCopy.format("Left out because their rule sets were deleted: %@", locale: locale, names.joined(separator: ", "))
            }
        } else {
            state = next
            installedRuleSets = Self.installedRuleSets(in: next.draft)
            baseline = next.draft
            edited = false
        }
    }

    private func save() {
        guard state != nil, dirty, !busy else { return }
        Task {
            await run {
                 
                 
                 
                 
                await catalogSwitches.waitForWrites()
                guard let state else { return }
                let reloaded = try await actions.save(state.draft)
                var current = state
                current.draft = reloaded
                self.state = current
                installedRuleSets = Self.installedRuleSets(in: reloaded)
                baseline = reloaded
                edited = false
                saved()
                 
                 
                 
                 
                dismiss()
            }
        }
    }

    @discardableResult
    private func run(_ operation: () async throws -> Void) async -> Bool {
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await operation()
            return true
        } catch {
            self.error = ClashErrorCopy.message(error, locale: locale)
            return false
        }
    }

     
    private func runThrowing(_ operation: () async throws -> Void) async throws {
        busy = true
        error = nil
        defer { busy = false }
        try await operation()
    }
}

 

 
 
 
 
 
 
struct ClashMacRuleRowEditor: View {
     
     
     
     
    enum Closing: Equatable { case asksFirst, closes }
    static func closing(changed: Bool) -> Closing { changed ? .asksFirst : .closes }

     
     
    static let incompleteNote = "Takes effect once it has a value."

     
     
     
    static func writes(opened: Opened?, now: Opened, canSave: Bool) -> Bool {
        canSave && now != opened
    }

     
     
    struct Opened: Equatable {
        let raw: String
        let enabled: Bool
        let note: String
    }
    let draft: ConfigurationRuleDraft
     
     
     
    let nodeCandidates: ConfigurationRuleTargetCandidates
    let rowID: UUID?
     
     
     
    let subRuleID: UUID?
     
    var hasSwitches = true
     
     
     
     
    var presentation: ClashMacRuleEditorSheet.Presentation = .sheet
     
     
     
     
    var judgesRuleSets = true
     
     
     
     
     
    let createGroup: ((OrderedJSON) throws -> Void)?
     
     
     
    let geoValues: ClashMacGeoValueLoader?
    let commit: (String, Bool, String) -> Void
    let close: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.configurationFieldCopy) private var copy
    @Environment(\.clashMacEditorSyntax) private var syntax
    @State private var raw: String
    @State private var enabled: Bool
    @State private var note: String
    @State private var action: ClashStructuredRule.Action
    @State private var content: String
    @State private var target: String
     
     
     
    @State private var src: Bool
    @State private var noResolve: Bool
    @State private var additionalParams: [String]
     
     
     
    @State private var structured: Bool
    @State private var pickingTarget = false
    @State private var addingGroup = false
    @State private var pickingGeo = false
    @State private var pickedFrom: ClashMacGeoResource?
     
    @State private var pickingRuleSet = false
     
     
    @State private var lastAction: ClashStructuredRule.Action
     
     
    private let openedAction: ClashStructuredRule.Action?
     
     
     
     
    private let ruleSets: [String]
     
    @State private var opened: Opened?
     
    @State private var confirmsDiscard = false
     
     
    private let leaving: ClashMacSheetFormLeaving?
     
    @State private var closedByItsButtons = false
     
    @State private var leavingToken = UUID()
     
    private var hasChanges: Bool { opened.map { $0 != Opened(raw: raw, enabled: enabled, note: note) } ?? false }

     
    private func cancel() {
        switch Self.closing(changed: hasChanges) {
        case .asksFirst: confirmsDiscard = true
        case .closes:
            closeByItsButtons()
            close()
        }
    }

     
     
     
     
     
     
     
    private func holdForLeaving() {
        guard let leaving else { return }
        let now = Opened(raw: raw.trimmingCharacters(in: .whitespacesAndNewlines), enabled: enabled, note: note)
        guard !closedByItsButtons, opened != nil, Self.writes(opened: opened, now: now, canSave: canSave) else {
            return leaving.hold(nil, for: leavingToken)
        }
        let commit = commit
        leaving.hold({ commit(now.raw, now.enabled, now.note) }, for: leavingToken)
    }

     
    private func closeByItsButtons() {
        closedByItsButtons = true
        leaving?.release(leavingToken)
    }

    init(draft: ConfigurationRuleDraft, rowID: UUID?, subRuleID: UUID? = nil, hasSwitches: Bool = true,
         judgesRuleSets: Bool = true,
         nodeCandidates: ConfigurationRuleTargetCandidates = .init(sections: []),
         createGroup: ((OrderedJSON) throws -> Void)? = nil,
         geoValues: ClashMacGeoValueLoader? = nil,
         presentation: ClashMacRuleEditorSheet.Presentation = .sheet,
         commit: @escaping (String, Bool, String) -> Void, close: @escaping () -> Void,
         leaving: ClashMacSheetFormLeaving? = nil) {
        self.presentation = presentation
        self.leaving = leaving
        self.draft = draft
        self.nodeCandidates = nodeCandidates
        self.rowID = rowID
        self.subRuleID = subRuleID
        self.hasSwitches = hasSwitches
        self.judgesRuleSets = judgesRuleSets
        self.createGroup = createGroup
        self.geoValues = geoValues
        self.commit = commit
        self.close = close
        let rows = subRuleID.flatMap { id in draft.subRules.first { $0.id == id }?.rows } ?? draft.rows
        let row = rowID.flatMap { id in rows.first { $0.id == id } }
        _raw = State(initialValue: row?.raw ?? "")
        _enabled = State(initialValue: row.map { draft.isEnabled($0.raw) } ?? true)
        _note = State(initialValue: row.map { draft.note(for: $0.raw) } ?? "")
        let parsed = row.flatMap { ClashStructuredRule.parse($0.raw) }
        _action = State(initialValue: parsed?.action ?? .domainSuffix)
        _lastAction = State(initialValue: parsed?.action ?? .domainSuffix)
        openedAction = parsed?.action
        ruleSets = draft.ruleSetNames
        _content = State(initialValue: parsed?.content ?? "")
        _target = State(initialValue: parsed?.target ?? "DIRECT")
        _src = State(initialValue: parsed?.src ?? false)
        _noResolve = State(initialValue: parsed?.noResolve ?? false)
        _additionalParams = State(initialValue: parsed?.additionalParams ?? [])
        _structured = State(initialValue: Self.opensStructured(row?.raw))
    }

     
     
    private func optionName(_ option: String) -> String {
        copy.ruleOptionName(option, language: ConfigurationFieldCopy.Language(locale: locale)) ?? option
    }

     
     
     
     
     
     
     
     
     
     
    static func offeredActions(_ syntax: ClashMacEditorSyntax?, keeping: ClashStructuredRule.Action? = nil,
                               lines: Bool = false, ruleSets: [String]? = nil,
                               alsoKeeping: ClashStructuredRule.Action? = nil) -> [ClashStructuredRule.Action] {
         
         
        let available = ClashStructuredRule.availableActions(for: .macosPacketTunnel)
        var offered: [ClashStructuredRule.Action]
        if let syntax, !syntax.ruleTypes.isEmpty {
            offered = syntax.ruleTypes.filter(\.matchesHere).compactMap { ClashStructuredRule.Action(rawValue: $0.name) }
                .filter(available.contains)
        } else {
            offered = available
        }
        if lines { offered = offered.filter { !ClashStructuredRule.refusedInARuleSet.contains($0) } }
        if let ruleSets {
            let unoffered = ClashRulePolicyOptions(ruleSets: ruleSets, ruleSetsAreKnown: true).unofferedKinds
            offered = offered.filter { !unoffered.contains($0) }
        }
        for kept in [keeping, alsoKeeping].compactMap({ $0 }) where !offered.contains(kept) { offered.append(kept) }
        return offered
    }

     
     
     
     
     
     
    static func opensStructured(_ raw: String?) -> Bool {
        guard let raw else { return true }
        return ClashStructuredRule.parse(raw) != nil && ClashStructuredRule.builderWritesBack(raw)
    }

     
     
    static func options(of action: ClashStructuredRule.Action, in syntax: ClashMacEditorSyntax?) -> [String] {
        syntax?.ruleTypes.first { $0.name == action.rawValue }?.options ?? []
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    private var candidates: ConfigurationRuleTargetCandidates {
         
         
        if action == .subRule {
            let names = draft.subRules.filter { $0.id != subRuleID }.map(\.name)
            return ConfigurationRuleTargetCandidates(sections: names.isEmpty ? [] : [
                .init(id: "sub-rules", kind: .source, sourceLabel: ClashCopy.string("Sub-rules", locale: locale), names: names)
            ])
        }
        return ClashMacRuleEditorSheet.policyCandidates(groups: draft.groups, nodes: nodeCandidates)
    }


     
     
    private var knownRuleSets: [String]? { judgesRuleSets ? ruleSets : nil }

    private var assembled: String {
        ClashStructuredRule(
            action: action,
            content: action.needsContent ? content.trimmingCharacters(in: .whitespaces) : "",
            target: target,
            noResolve: noResolve,
            src: src,
            additionalParams: additionalParams
        ).rawValue
    }

     
     
     
    private var canSave: Bool {
        !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (!structured || !action.needsContent || !content.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        chrome {
            if pickingGeo, let resource = action.clashMacGeoResource, let geoValues {
                ClashMacGeoValuePickerPage(
                    resource: resource, current: content, load: geoValues,
                    identifier: "configuration-center.rule-editor.rule.geo"
                ) { picked in
                    content = picked
                    pickedFrom = resource
                    pickingGeo = false
                }
            } else if pickingRuleSet {
                ClashMacTargetPickerPage(
                    candidates: ConfigurationRuleTargetCandidates(sections: [
                        .init(id: "rule-sets", kind: .source, sourceLabel: ClashCopy.string("Rule Sets", locale: locale), names: ruleSets)
                    ]),
                    current: content,
                    identifier: "configuration-center.rule-editor.rule.rule-set"
                ) { picked in
                    content = picked
                    pickingRuleSet = false
                }
            } else if pickingTarget {
                ClashMacTargetPickerPage(
                    candidates: candidates, current: target,
                    identifier: "configuration-center.rule-editor.rule.target",
                     
                     
                     
                    addGroup: createGroup == nil || action == .subRule ? nil : { addingGroup = true }
                ) { picked in
                    target = picked
                    pickingTarget = false
                }
            } else {
            ClashMacSheetForm {
                if structured {
                    Section {
                        Picker(selection: $action) {
                            ForEach(Self.offeredActions(syntax, keeping: action, ruleSets: knownRuleSets, alsoKeeping: openedAction), id: \.self) { item in
                                Text(verbatim: ConfigurationRuleWords.kindName(item.rawValue, locale: locale, copy: copy)).tag(item)
                            }
                        } label: {
                            Text(clash: .copy("Rule Type"))
                        }
                        .accessibilityIdentifier("configuration-center.rule-editor.rule.action")
                        if action == .ruleSet, let knownRuleSets, !knownRuleSets.isEmpty {
                             
                            ClashMacTargetRow(title: .copy("Rule Set"), value: content,
                                              identifier: "configuration-center.rule-editor.rule.rule-set") {
                                pickingRuleSet = true
                            }
                        } else if let resource = action.clashMacGeoResource, geoValues != nil {
                            ClashMacGeoValueRow(
                                resource: resource, value: content,
                                identifier: "configuration-center.rule-editor.rule.geo"
                            ) { pickingGeo = true }
                        } else if action.needsContent {
                             
                             
                            LabeledContent {
                                TextField(text: $content, prompt: Text(verbatim: action.contentPlaceholder)) { Text(clash: .copy(action.contentLabel)) }
                                    .labelsHidden()
                                    .font(.body.monospaced())
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityIdentifier("configuration-center.rule-editor.rule.content")
                            } label: {
                                 
                                 
                                 
                                 
                                Text(clash: .copy(action.contentLabel))
                            }
                        }
                        ClashMacTargetRow(title: .copy("Target"), value: target, identifier: "configuration-center.rule-editor.rule.target") {
                            pickingTarget = true
                        }
                         
                         
                        let options = Self.options(of: action, in: syntax)
                        if options.contains("no-resolve") {
                            Toggle(isOn: $noResolve) { Text(verbatim: optionName("no-resolve")) }
                                .accessibilityIdentifier("configuration-center.rule-editor.rule.no-resolve")
                        }
                        if options.contains("src") {
                            Toggle(isOn: $src) { Text(verbatim: optionName("src")) }
                                .accessibilityIdentifier("configuration-center.rule-editor.rule.src")
                        }
                    } footer: {
                        if presentation == .page, !canSave {
                            Text(clash: .copy(Self.incompleteNote))
                                .foregroundStyle(.orange)
                                .accessibilityIdentifier("configuration-center.rule-editor.rule.incomplete")
                        }
                    }
                    .onChange(of: action) { changed in
                         
                         
                         
                        if pickedFrom != nil, changed.clashMacGeoResource != pickedFrom { content = ""; pickedFrom = nil }
                         
                         
                        content = ClashRulePolicyOptions.value(content, from: lastAction, to: changed, ruleSets: knownRuleSets)
                        lastAction = changed
                    }
                }
                Section {
                     
                     
                    if !structured {
                        TextField(text: $raw, prompt: Text(verbatim: "DOMAIN-SUFFIX,example.com,DIRECT")) { Text(clash: .copy("Rule")) }
                            .font(.body.monospaced())
                            .accessibilityIdentifier("configuration-center.rule-editor.rule.raw")
                    }
                    if subRuleID == nil && hasSwitches {
                        Toggle(isOn: $enabled) { Text(clash: .copy("Enabled")) }
                            .accessibilityIdentifier("configuration-center.rule-editor.rule.enabled")
                        TextField(text: $note, prompt: Text(clash: .copy("Comment"))) { Text(clash: .copy("Comment")) }
                            .accessibilityIdentifier("configuration-center.rule-editor.rule.comment")
                    }
                } footer: {
                    if structured, !raw.isEmpty {
                        Text(clash: .format("Written as %@ in the configuration file", [raw]))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .accessibilityIdentifier("configuration-center.rule-editor.rule.written-as")
                    }
                }
            }
            .accessibilityIdentifier("configuration-center.rule-editor.rule-sheet")
            }
        }
         
         
         
        .onAppear {
            let start = rowID == nil ? assembled : raw
            if rowID == nil { raw = start }
            if opened == nil { opened = Opened(raw: start, enabled: enabled, note: note) }
        }
         
        .alert(Text(clash: .copy("Discard Changes?")), isPresented: $confirmsDiscard) {
            Button(role: .destructive) {
                closeByItsButtons()
                close()
            } label: { Text(clash: .copy("Discard Changes")) }
                .accessibilityIdentifier("configuration-center.rule-editor.rule.discard")
            Button(role: .cancel) {} label: { Text(clash: .copy("Keep Editing")) }
        }
         
         
         
         
        .onChange(of: assembled) { value in if structured { raw = value } }
         
         
         
        .sheet(isPresented: $addingGroup) {
            ClashMacRuleGroupEditor(
                group: nil, all: draft.groups, nodeCandidates: nodeCandidates,
                commit: { document in
                    try createGroup?(document)
                    if let name = ClashMacRuleEditorSheet.groupName(in: document) {
                        target = name
                        pickingTarget = false
                    }
                },
                close: { addingGroup = false }
            )
        }
    }

     
     
     
    @ViewBuilder
    private func chrome<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let form = content()
        if presentation == .page {
            form
                .toolbar {
                    ToolbarItem(placement: .navigation) { sheetLeading }
                }
                .onChange(of: Opened(raw: raw.trimmingCharacters(in: .whitespacesAndNewlines), enabled: enabled, note: note)) { now in
                    guard Self.writes(opened: opened, now: now, canSave: canSave) else { return }
                    commit(now.raw, now.enabled, now.note)
                    opened = now
                }
        } else {
            let _ = holdForLeaving()
            ClashMacSheetFrame(
                title: rowID == nil ? .copy("Add Rule") : .copy("Rule"),
                width: 560,
                height: pickingGeo ? 520 : (structured ? 480 : 340)
            ) {
                form
            } leading: {
                sheetLeading
            } trailing: {
                sheetTrailing
            }
            .onDisappear { [leaving, leavingToken] in leaving?.release(leavingToken) }
        }
    }

     
    @ViewBuilder
    private var sheetLeading: some View {
            if pickingGeo {
                Button { pickingGeo = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.rule.geo.back")
            } else if pickingTarget {
                Button { pickingTarget = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.rule.target.back")
            } else if pickingRuleSet {
                Button { pickingRuleSet = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.rule.rule-set.back")
            }
    }

     
    @ViewBuilder
    private var sheetTrailing: some View {
            if !pickingGeo {
            ClashMacSheetButtons(
                closeIdentifier: "configuration-center.rule-editor.rule.cancel",
                primaryTitle: .copy("Done"),
                primaryIdentifier: "configuration-center.rule-editor.rule.done",
                primaryDisabled: !canSave,
                onClose: cancel,
                onPrimary: {
                    commit(raw.trimmingCharacters(in: .whitespacesAndNewlines), enabled, note)
                    closeByItsButtons()
                    close()
                }
            )
            }
    }
}

 
 
 
 
 
 
 
 
 
 
struct ClashMacRuleGroupEditor: View {
    let group: ConfigurationRuleDraft.Group?
    let all: [ConfigurationRuleDraft.Group]
     
     
    let nodeCandidates: ConfigurationRuleTargetCandidates
    let commit: (OrderedJSON) throws -> Void
    let close: () -> Void
     
     
    var presentation: ClashMacRuleEditorSheet.Presentation = .sheet
     
    var groupExcludes: ClashMacGroupExcludesHook? = nil
     
    var pageFooter: (() -> AnyView)? = nil
     
     
    var writeKey: (@MainActor (String, OrderedJSON?) async -> String?)? = nil
     
     
    @State private var committedName: String
     
    @State private var addingMembers = false
     
    @State private var addingProviders = false
     
     
    @State private var listingAllMembers = false
     
    @State private var visitProviders: [String]?
     
     
    @State private var visitMembers: [String]?
    @State private var name: String
    @State private var icon: String
    @State private var kind: String
    @State private var selected: [String]
    @State private var includeAll: Bool
    @State private var filter: String
     
     
     
    @State private var providers: [String]
     
    @State private var includeAllKey: String
    @State private var error: String?
     
     
    @State private var extra: OrderedJSON
     
    @State private var editingField: ClashMacKeyEdit?
     
     
    var leaving: ClashMacSheetFormLeaving? = nil
     
    @State private var closedByItsButtons = false
     
    @State private var confirmsDiscard = false
     
    @State private var leavingToken = UUID()
     
    @Environment(\.clashFeedback) private var feedback
    @Environment(\.clashMacEditorSyntax) private var syntax
    @Environment(\.locale) private var locale
    @Environment(\.configurationFieldCopy) private var copy

    init(group: ConfigurationRuleDraft.Group?, all: [ConfigurationRuleDraft.Group], nodeCandidates: ConfigurationRuleTargetCandidates = .init(sections: []),
         commit: @escaping (OrderedJSON) throws -> Void, close: @escaping () -> Void,
         presentation: ClashMacRuleEditorSheet.Presentation = .sheet, groupExcludes: ClashMacGroupExcludesHook? = nil,
         writeKey: (@MainActor (String, OrderedJSON?) async -> String?)? = nil,
         pageFooter: (() -> AnyView)? = nil, leaving: ClashMacSheetFormLeaving? = nil) {
        self.presentation = presentation
        self.leaving = leaving
        self.writeKey = writeKey
        self.groupExcludes = groupExcludes
        self.pageFooter = pageFooter
        _committedName = State(initialValue: group?.name ?? "")
        self.group = group
        self.nodeCandidates = nodeCandidates
        self.all = all
        self.commit = commit
        self.close = close
        _extra = State(initialValue: group?.document ?? .object([]))
        let seed = Self.fields(of: group)
        _name = State(initialValue: seed.name)
        _icon = State(initialValue: seed.icon)
        _kind = State(initialValue: seed.kind)
        _selected = State(initialValue: seed.selected)
        _includeAll = State(initialValue: seed.includeAll)
        _filter = State(initialValue: seed.filter)
        _providers = State(initialValue: seed.providers)
        _includeAllKey = State(initialValue: seed.includeAllKey)
    }

    struct Fields: Equatable {
        var name = ""
        var kind = "select"
        var selected: [String] = []
        var includeAll = false
        var filter = ""
         
        var icon = ""
         
        var providers: [String] = []
         
         
         
         
         
         
        var includeAllKey = "include-all"
    }

     
    static func fields(of group: ConfigurationRuleDraft.Group?) -> Fields {
        guard let group else { return Fields() }
        var fields = Fields(name: group.name, kind: group.type)
        if case .array(let values) = group.document.topLevelValue("proxies") {
            fields.selected = values.compactMap { if case .string(let value) = $0 { return value }; return nil }
        }
         
        let includeKeys = ["include-all", "include-all-proxies"]
        fields.includeAllKey = includeKeys.first { group.document.topLevelValue($0) == .scalar("true") }
            ?? includeKeys.first { group.document.topLevelValue($0) != nil }
            ?? "include-all"
        fields.includeAll = group.document.topLevelValue(fields.includeAllKey) == .scalar("true")
        if case .string(let value) = group.document.topLevelValue("filter") { fields.filter = value }
        fields.icon = ClashTowerGroupIcon.read(group.document)
        if case .array(let values) = group.document.topLevelValue("use") {
            fields.providers = values.compactMap { if case .string(let value) = $0 { return value }; return nil }
        }
        return fields
    }

     
     
     
     
     
     
     
     
     
     
     
     
    static func document(base: OrderedJSON?, fields: Fields, writesIncludeAll: Bool = true) -> OrderedJSON {
        var document = (base ?? .object([])).settingTopLevel("name", to: .string(fields.name))
         
        document = ClashTowerGroupIcon.apply(fields.icon, to: document)
        document = document.settingTopLevel("type", to: .string(fields.kind))
         
         
        if !fields.selected.isEmpty || base?.topLevelValue("proxies") != nil {
            document = document.settingTopLevel("proxies", to: .array(fields.selected.map(OrderedJSON.string)))
        }
         
         
         
        if writesIncludeAll, fields.includeAll || base?.topLevelValue(fields.includeAllKey) != nil {
            document = document.settingTopLevel(fields.includeAllKey, to: .scalar(fields.includeAll ? "true" : "false"))
        }
         
         
        if !fields.filter.isEmpty || base?.topLevelValue("filter") != nil {
            document = document.settingTopLevel("filter", to: .string(fields.filter))
        }
         
         
         
        if writesIncludeAll, !fields.includeAll {
            for other in ["include-all", "include-all-proxies"] where other != fields.includeAllKey && document.topLevelValue(other) != nil {
                document = document.settingTopLevel(other, to: .scalar("false"))
            }
        }
         
         
        document = fields.providers.isEmpty ? document.removingTopLevel("use")
            : document.settingTopLevel("use", to: .array(fields.providers.map(OrderedJSON.string)))
         
         
         
         
         
         
        if fields.kind == "url-test" || fields.kind == "fallback", !fields.providers.isEmpty,
           document.topLevelValue("url") == nil {
            document = document.settingTopLevel("url", to: .string("https://www.gstatic.com/generate_204"))
            if document.topLevelValue("interval") == nil { document = document.settingTopLevel("interval", to: .scalar("300")) }
        }
        return document
    }

     
    static let formKeys: Set<String> = ["name", "type", "proxies", "include-all", "include-all-proxies", "filter", "icon", "use"]

     
    static func hasMembers(_ fields: Fields) -> Bool { !fields.selected.isEmpty || fields.includeAll || !fields.providers.isEmpty }
     
     
    static func hasNoType(_ kind: String) -> Bool { kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
     
    static func keepsOne(_ fields: Fields) -> Bool { !fields.includeAll && fields.providers.isEmpty }

    private var fields: Fields { Fields(name: name, kind: kind, selected: selected, includeAll: includeAll, filter: filter, icon: icon, providers: providers, includeAllKey: includeAllKey) }
    private var dirty: Bool { fields != Self.fields(of: group) || extra != (group?.document ?? .object([])) }
    private var canCommit: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && Self.hasMembers(fields) && !Self.hasNoType(kind) }
     
     
     
    private var kinds: [String] {
        Self.kinds(offered: syntax.flatMap { $0.groupTypes.isEmpty ? nil : $0.groupTypes }, own: group?.type)
    }

     
     
     
     
    static func kinds(offered: [String]?, own: String?) -> [String] {
        var seen = Set<String>()
        return ((offered ?? ["select", "url-test", "fallback"]) + [own ?? "select"]).filter { !hasNoType($0) && seen.insert($0).inserted }
    }

     
     
    private func kindName(_ kind: String) -> String {
        let typeField = syntax?.fields?.fields.first { $0.path.hasPrefix("proxy-groups[") && $0.path.hasSuffix("].type") }
        return copy.valueLabel(kind, for: typeField, locale: locale) ?? kind
    }

     
     
     
     
    private var catalogFields: [ConfigurationField] {
        guard let catalog = syntax?.fields else { return [] }
        return Self.otherFields(of: Self.document(base: extra, fields: fields), in: catalog)
    }

     
     
     
     
    static func arrangedFields(_ fields: [ConfigurationField], kind: String, copy: ConfigurationFieldCopy,
                               locale: Locale) -> [(section: ConfigurationFieldCopy.ArrangedSection, fields: [ConfigurationField])] {
        let layout = copy.layout(forPath: "proxy-groups[\(kind)]", locale: locale) ?? []
        let byKey = Dictionary(fields.map { (key(of: $0), $0) }, uniquingKeysWith: { first, _ in first })
        return ConfigurationFieldCopy.arrange(fields.map { key(of: $0) }, in: layout).map { section in
            (section, section.keys.compactMap { byKey[$0] })
        }
    }

     
     
    private static let formSections: Set<String> = ["basic", "members"]

     
    static func otherFields(of group: OrderedJSON, in catalog: ConfigurationFieldCatalog) -> [ConfigurationField] {
        let probe = OrderedJSON.object([("proxy-groups", .array([group]))])
        return catalog.children(of: [.key("proxy-groups"), .index(0)], in: probe)
            .filter { !formKeys.contains(key(of: $0)) }
    }

    private static func key(of field: ConfigurationField) -> String {
        field.path.split(separator: ".").last.map(String.init) ?? field.path
    }

    private static func token(_ value: OrderedJSON) -> String? {
        switch value {
        case .string(let text): return text
        case .scalar(let token): return token
        default: return nil
        }
    }

     
    private func defaultLine(_ field: ConfigurationField) -> ClashDisplayText {
        ClashMacValueWords.defaultLine(field, locale: locale, copy: copy)
    }

     
     
    @ViewBuilder
    private func catalogRow(_ field: ConfigurationField) -> some View {
        let key = Self.key(of: field)
        let value = extra.topLevelValue(key)
        let control = ClashMacFieldControl.make(field, value: value) { _ in options }
        switch control {
        case .toggle?:
            Toggle(isOn: Binding(
                get: { value.flatMap(Self.token).map { $0 == "true" } ?? field.defaultFlag },
                set: { extra = extra.settingTopLevel(key, to: .scalar($0 ? "true" : "false")) }
            )) { Text(verbatim: copy.title(for: field, key: key, locale: locale)) }
            .toggleStyle(.switch)
            .accessibilityIdentifier("configuration-center.rule-editor.group.field.toggle")
        case .number(_, _, let unit?, _)? where ClashMacTimeMenuRow<EmptyView>.unit(of: control, field: field) != nil:
             
             
            ClashMacTimeMenuRow(field: field, unit: unit, value: value, offersDefault: true, defaultLine: defaultLine(field),
                               identifier: "configuration-center.rule-editor.group.field.time",
                               write: { new in extra = new.map { extra.settingTopLevel(key, to: $0) } ?? extra.removingTopLevel(key) },
                               custom: { editingField = Self.sheetEdit(key: key, value: value, control: control, field: field) }) {
                Text(verbatim: copy.title(for: field, key: key, locale: locale))
            }
        case .choose(let values, let caseInsensitive)?:
            let draft = ClashMacFieldDraft(control: .choose(values, caseInsensitive: caseInsensitive), value: value)
            Picker(selection: Binding<String?>(
                get: { value == nil ? nil : draft.text },
                set: { chosen in extra = chosen.map { extra.settingTopLevel(key, to: .string($0)) } ?? extra.removingTopLevel(key) }
            )) {
                Text(clash: defaultLine(field)).tag(String?.none)
                ForEach(draft.options, id: \.self) {
                    Text(verbatim: copy.valueLabel($0, for: field, locale: locale) ?? $0).tag(String?.some($0))
                }
            } label: { Text(verbatim: copy.title(for: field, key: key, locale: locale)) }
            .pickerStyle(.menu)
            .accessibilityIdentifier("configuration-center.rule-editor.group.field.choice")
        default:
            LabeledContent {
                Button {
                    editingField = Self.sheetEdit(key: key, value: value, control: control, field: field)
                } label: {
                    Text(clash: ConfigurationValueWords.summary(value, field: field, locale: locale, copy: copy))
                }
                .accessibilityIdentifier("configuration-center.rule-editor.group.field.edit")
            } label: {
                Text(verbatim: copy.title(for: field, key: key, locale: locale))
            }
        }
    }
     
    static func sheetEdit(key: String, value: OrderedJSON?, control: ClashMacFieldControl?, field: ConfigurationField) -> ClashMacKeyEdit {
        ClashMacKeyEdit(path: [key], value: value, platformReason: nil,
                       choices: nil, control: control, removable: value != nil, isDefault: value == nil, field: field)
    }

    private var options: [String] {
        var seen = Set<String>()
        return (["DIRECT", "REJECT"] + all.filter { $0.id != group?.id }.map(\.name) + selected).filter { seen.insert($0).inserted }
    }
     
     
    private var shownMembers: [String] {
        guard let seen = visitMembers else { return selected }
        return seen + selected.filter { !seen.contains($0) }
    }

     
     
    private var memberCandidates: ConfigurationRuleTargetCandidates {
        var sections = [ConfigurationRuleTargetCandidates.Section(id: "builtin", kind: .builtin, names: ["DIRECT", "REJECT"])]
        let groups = all.filter { $0.id != group?.id }.map(\.name)
        if !groups.isEmpty { sections.append(.init(id: "groups", kind: .groups, names: groups)) }
        return ConfigurationRuleTargetCandidates(sections: sections + nodeCandidates.sections.filter { $0.kind == .source })
    }

     
     
    private var providerCandidates: ConfigurationRuleTargetCandidates {
        ConfigurationRuleTargetCandidates(sections: nodeCandidates.sections.filter { $0.kind == .providers })
    }

    private var shownProviders: [String] {
        guard let seen = visitProviders else { return providers }
        return seen + providers.filter { !seen.contains($0) }
    }

     
     
     
    private func setMember(_ item: String, on: Bool, shown: [String]) {
        if visitMembers == nil { visitMembers = shown }
        selected = Self.switchMember(item, on: on, shown: shown, selected: selected, keepsOne: Self.keepsOne(fields))
    }

     
    private func setProvider(_ item: String, on: Bool, shown: [String]) {
        if visitProviders == nil { visitProviders = shown }
        providers = Self.switchMember(item, on: on, shown: shown, selected: providers, keepsOne: false)
    }

     
     
    static func switchMember(_ item: String, on: Bool, shown: [String], selected: [String], keepsOne: Bool) -> [String] {
        var next = selected
        if on {
            guard !next.contains(item) else { return next }
            let before = shown.prefix { $0 != item }.filter { next.contains($0) }.count
            next.insert(item, at: min(before, next.count))
        } else {
            guard next.count > 1 || !keepsOne else { return next }
            next.removeAll { $0 == item }
        }
        return next
    }

     
     
     
     
     
    static let membersShownAtMost = 30

     
    private func memberRow(_ item: String, shown: [String]) -> some View {
        HStack(spacing: ClashTheme.Spacing.compact) {
            Toggle(isOn: Binding(get: { selected.contains(item) }, set: { on in setMember(item, on: on, shown: shown) })) {
                Text(verbatim: item).lineLimit(1)
            }
            .toggleStyle(.checkbox)
            .accessibilityIdentifier("configuration-center.rule-editor.group.member")
            Spacer()
            if let index = selected.firstIndex(of: item) {
                Button { move(item, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(index == 0)
                    .accessibilityLabel(Text(clash: .copy("Move Up")))
                    .accessibilityIdentifier("configuration-center.rule-editor.group.up")
                Button { move(item, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(index == selected.count - 1)
                    .accessibilityLabel(Text(clash: .copy("Move Down")))
                    .accessibilityIdentifier("configuration-center.rule-editor.group.down")
            }
        }
        .buttonStyle(.borderless)
    }

     
     
     
    @ViewBuilder private var framed: some View {
        if presentation == .page {
            formContent
                .toolbar {
                    if showsSubList {
                        ToolbarItem(placement: .cancellationAction) { backButtons }
                    }
                }
                .onChange(of: fields) { _ in commitOnPage() }
                .onChange(of: extra) { _ in commitOnPage() }
                .onDisappear {
                    committedName = name
                    commitOnPage()
                }
        } else {
            let _ = holdForLeaving()
            ClashMacSheetFrame(
                title: group == nil ? .copy("Add Group") : .copy("Group"),
                subtitle: .copy("Policy Groups"),
                width: 560, height: 640
            ) {
                formContent
            } leading: {
                backButtons
                 
                 
                if let error {
                    Text(verbatim: error).foregroundStyle(.red).font(.subheadline).lineLimit(2)
                        .accessibilityIdentifier("configuration-center.rule-editor.group.error")
                }
            } trailing: {
            ClashMacSheetButtons(
                closeIdentifier: "configuration-center.rule-editor.group.cancel",
                primaryTitle: .copy("Done"),
                primaryIdentifier: "configuration-center.rule-editor.group.done",
                primaryDisabled: !canCommit || !dirty,
                onClose: cancel,
                onPrimary: {
                    do {
                        try commit(Self.document(base: extra, fields: fields))
                        closeByItsButtons()
                        close()
                    } catch {
                        self.error = ClashErrorCopy.message(error, locale: locale)
                    }
                }
            )
            }
            .onDisappear { [leaving, leavingToken] in leaving?.release(leavingToken) }
             
            .alert(Text(clash: .copy("Discard Changes?")), isPresented: $confirmsDiscard) {
                Button(role: .destructive) {
                    closeByItsButtons()
                    close()
                } label: { Text(clash: .copy("Discard Changes")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.group.discard")
                Button(role: .cancel) {} label: { Text(clash: .copy("Keep Editing")) }
            }
        }
    }

     
     
     
    private func cancel() {
        switch ClashMacRuleRowEditor.closing(changed: dirty) {
        case .asksFirst: confirmsDiscard = true
        case .closes:
            closeByItsButtons()
            close()
        }
    }

     
     
     
     
     
     
     
     
     
     
     
     
    private func holdForLeaving() {
        guard let leaving else { return }
        guard !closedByItsButtons, dirty, canCommit else { return leaving.hold(nil, for: leavingToken) }
        let document = Self.document(base: extra, fields: fields)
        let commit = commit, feedback = feedback, locale = locale
        leaving.hold({
            do {
                try commit(document)
            } catch {
                feedback?.sayWithoutCoveringAnUndo(ClashMacFeedbackSentences.couldNotSave(reason: ClashErrorCopy.message(error, locale: locale),
                                                                                          id: "rule-editor.group"),
                                                   operation: "rule-editor.group")
            }
        }, for: leavingToken)
    }

     
    private func closeByItsButtons() {
        closedByItsButtons = true
        leaving?.release(leavingToken)
    }

     
     
     
     
    private func nodeNameMatchFields(_ arranged: [(section: ConfigurationFieldCopy.ArrangedSection, fields: [ConfigurationField])]) -> [ConfigurationField] {
        let fields = arranged.first { $0.section.id == "members" }?.fields ?? []
        var excluded: Set<String> = groupExcludes == nil ? [] : ["exclude-filter", "exclude-type"]
         
        if presentation == .page { excluded.formUnion(ClashMacGroupIncludeAll.keys) }
        let shown = fields.filter { !excluded.contains(Self.key(of: $0)) }
        return shown.filter { Self.key(of: $0) == "include-all-providers" } + shown.filter { Self.key(of: $0) != "include-all-providers" }
    }

     
    private var showsSubList: Bool { listingAllMembers || addingMembers || addingProviders }

     
     
    private func commitOnPage() {
        guard presentation == .page else { return }
        var shown = fields
        shown.name = committedName
         
        shown.includeAll = ClashMacGroupIncludeAll.keys.contains { ClashMacGroupIncludeAll.isOn($0, in: extra) }
        let document = Self.document(base: extra, fields: shown, writesIncludeAll: false)
         
         
        guard !committedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, Self.hasMembers(shown),
              !Self.hasNoType(shown.kind), document != group?.document else { return }
        do {
            try commit(document)
            error = nil
        } catch {
            self.error = ClashErrorCopy.message(error, locale: locale)
        }
    }

    @ViewBuilder private var formContent: some View {
            if listingAllMembers {
                let shown = shownMembers
                List {
                    ForEach(shown, id: \.self) { memberRow($0, shown: shown) }
                }
                .listStyle(.inset)
                .accessibilityIdentifier("configuration-center.rule-editor.group.members.all.list")
            } else if addingMembers {
                ClashMacMemberChecklist(candidates: memberCandidates, selected: $selected, keepsOne: Self.keepsOne(fields),
                                       identifier: "configuration-center.rule-editor.group.members")
            } else if addingProviders {
                ClashMacMemberChecklist(candidates: providerCandidates, selected: $providers, keepsOne: false,
                                       identifier: "configuration-center.rule-editor.group.providers")
            } else {
            ClashMacSheetForm {
                let arranged = Self.arrangedFields(catalogFields, kind: kind, copy: copy, locale: locale)
                 
                Section {
                    TextField(text: $name, prompt: Text(clash: .copy("e.g. 🎬 Netflix"))) { Text(clash: .copy("Group Name")) }
                         
                        .onSubmit { committedName = name }
                        .accessibilityIdentifier("configuration-center.rule-editor.group.name")
                    TextField(text: $icon, prompt: Text(verbatim: "https://…")) { Text(clash: .copy("Icon URL")) }
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("configuration-center.rule-editor.group.icon")
                     
                     
                     
                     
                    if let echo = ClashTowerGroupIconEcho.of(icon) {
                        LabeledContent {
                            switch echo {
                            case .emoji(let emoji): Text(verbatim: emoji)
                            case .symbol(let symbol): Image(systemName: symbol.drawableName)
                            case .image(let host): Text(verbatim: host)
                            case .nothingDraws: EmptyView()
                            }
                        } label: {
                            Text(clash: .copy(echo.label))
                                .foregroundStyle(echo == .nothingDraws ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                        }
                        .font(.footnote)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("configuration-center.rule-editor.group.icon.echo")
                    }
                    if Self.hasNoType(kind) {
                        unchosenType
                    } else {
                        Picker(selection: $kind) {
                            ForEach(kinds, id: \.self) { Text(verbatim: kindName($0)).tag($0) }
                        } label: {
                            Text(clash: .copy("Group Type"))
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("configuration-center.rule-editor.group.type")
                    }
                     
                    if Self.hasNoType(kind) {
                        Text(clash: .copy("Choose a type to use this group."))
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("configuration-center.rule-editor.group.type-note")
                    }
                     
                    ForEach(arranged.first { $0.section.id == "basic" }?.fields ?? [], id: \.path) { field in catalogRow(field) }
                } footer: {
                    Text(clash: .copy("A different type chooses nodes in a different way."))
                }
                Section {
                    let shown = shownMembers
                    if shown.isEmpty {
                        Text(clash: .copy("Nothing added yet.")).foregroundStyle(.secondary)
                            .accessibilityIdentifier("configuration-center.rule-editor.group.members.empty")
                    }
                     
                     
                     
                     
                    ForEach(shown.prefix(Self.membersShownAtMost), id: \.self) { memberRow($0, shown: shown) }
                         
                        .onMove { offsets, destination in
                            guard offsets.allSatisfy({ shown.indices.contains($0) && selected.contains(shown[$0]) }) else { return }
                            var ordered = selected
                            ordered.move(fromOffsets: IndexSet(offsets.compactMap { ordered.firstIndex(of: shown[$0]) }),
                                         toOffset: destination < shown.count ? (ordered.firstIndex(of: shown[destination]) ?? ordered.count) : ordered.count)
                            selected = ordered
                        }
                    if shown.count > Self.membersShownAtMost {
                        Button { listingAllMembers = true } label: {
                            Text(clash: .format("All %@", [shown.count.formatted(.number.locale(locale))]))
                        }
                        .accessibilityIdentifier("configuration-center.rule-editor.group.members.all")
                    }
                     
                     
                    Button { addingMembers = true } label: { Text(clash: .copy("Add Members…")) }
                        .accessibilityIdentifier("configuration-center.rule-editor.group.add-members")
                } header: {
                    Text(clash: .copy("Members"))
                }
                 
                 
                 
                 
                if !providerCandidates.sections.isEmpty || !providers.isEmpty {
                    Section {
                        let shown = shownProviders
                        ForEach(shown, id: \.self) { item in
                            Toggle(isOn: Binding(get: { providers.contains(item) }, set: { on in setProvider(item, on: on, shown: shown) })) {
                                Text(verbatim: item).lineLimit(1)
                            }
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("configuration-center.rule-editor.group.provider")
                        }
                        Button { addingProviders = true } label: { Text(clash: .copy("Add Proxy Providers…")) }
                            .accessibilityIdentifier("configuration-center.rule-editor.group.add-providers")
                    } header: {
                        Text(clash: .copy("Proxy Providers (Configuration Chapter)"))
                    } footer: {
                        Text(clash: .copy("Their nodes join the group."))
                    }
                }
                Section {
                    if presentation == .page {
                         
                         
                        ForEach(ClashMacGroupIncludeAll.keys, id: \.self) { key in
                            Toggle(isOn: Binding(get: { ClashMacGroupIncludeAll.isOn(key, in: extra) },
                                                 set: { on in extra = ClashMacGroupIncludeAll.setting(key, on: on, in: extra) })) {
                                Text(verbatim: copy.entry(forPath: "proxy-groups[*]." + key, language: .init(locale: locale))?.title ?? key)
                            }
                            .accessibilityIdentifier("configuration-center.rule-editor.group.include.\(key)")
                        }
                    } else {
                    Toggle(isOn: $includeAll) { Text(clash: .copy("Include all proxies")) }
                        .accessibilityIdentifier("configuration-center.rule-editor.group.include-all")
                    }
                    TextField(text: $filter, prompt: Text(verbatim: "(HK|SG)")) { Text(clash: .copy("Include filter")) }
                        .accessibilityIdentifier("configuration-center.rule-editor.group.filter")
                     
                    ForEach(nodeNameMatchFields(arranged), id: \.path) { field in catalogRow(field) }
                     
                     
                    if let excludes = groupExcludes {
                        ClashRoutedViewLink {
                            excludes.page(name, extra, { key, value in
                                guard let writeKey else { return "" }
                                let refusal = await writeKey(key, value)
                                 
                                if refusal == nil { extra = ClashMacGroupExcludesSync.extra(extra, writing: key, value) }
                                return refusal
                            })
                        } label: {
                            LabeledContent { Text(clash: excludes.summary(extra)) } label: { Text(clash: excludes.title()) }
                        }
                        .accessibilityIdentifier("configuration-center.rule-editor.group.excludes")
                    }
                } header: {
                    Text(clash: .copy("Node Name Match"))
                }
                 
                 
                ForEach(arranged.filter { !Self.formSections.contains($0.section.id) }, id: \.section.id) { entry in
                    Section {
                        ForEach(entry.fields, id: \.path) { field in catalogRow(field) }
                    } header: {
                        if let title = entry.section.title { Text(clash: title) }
                    } footer: {
                        if let footer = entry.section.footer { Text(verbatim: footer) }
                    }
                }
                 
                if let error, presentation == .page {
                    Section {
                        Text(verbatim: error).foregroundStyle(.red)
                            .accessibilityIdentifier("configuration-center.rule-editor.group.error")
                    }
                }
                 
                if let pageFooter { pageFooter() }
            }
            }
    }

    @ViewBuilder private var backButtons: some View {
            if listingAllMembers {
                Button { listingAllMembers = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.group.members.all.back")
            } else if addingMembers {
                Button { addingMembers = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.group.members.back")
            } else if addingProviders {
                Button { addingProviders = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.group.providers.back")
            }
    }

    var body: some View {
        framed
         
         
        .onChange(of: kind) { newKind in
            extra = extra.settingTopLevel("type", to: .string(newKind))
        }
        .sheet(item: $editingField) { edit in
            ClashMacValueEditSheet(edit: edit, save: { value in
                extra = extra.settingTopLevel(edit.path[0], to: value)
            }, useDefault: edit.removable ? { extra = extra.removingTopLevel(edit.path[0]) } : nil)
        }
    }

     
     
     
     
     
     
     
     
     
     
     
     
    private var unchosenType: some View {
        Menu {
            ForEach(kinds, id: \.self) { choice in
                Button { kind = choice } label: { Text(verbatim: kindName(choice)) }
            }
        } label: {
            HStack(spacing: ClashTheme.Spacing.compact) {
                Text(clash: .copy("Not chosen")).foregroundStyle(.secondary)
                Image(systemName: ClashSymbol.chevronUpChevronDown.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(clash: .copy("Group Type")))
            .accessibilityValue(Text(clash: .copy("Not chosen")))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityIdentifier("configuration-center.rule-editor.group.type")
        .clashSettingsMenuRow("Group Type")
    }

    private func move(_ item: String, by offset: Int) {
        guard let index = selected.firstIndex(of: item) else { return }
        let target = index + offset
        guard selected.indices.contains(target) else { return }
        selected.swapAt(index, target)
    }
}

 
 
 
 
 
final class ClashMacSheetFormLeaving {
    private var held: (token: UUID, write: () -> Void)?

     
    func hold(_ write: (() -> Void)?, for token: UUID) {
        if let write {
            held = (token, write)
        } else {
            release(token)
        }
    }

     
    func release(_ token: UUID) {
        if held?.token == token { held = nil }
    }

     
     
    private(set) var barOnceGone: ClashFeedbackCenter?

     
     
    func pageLeft(saying feedback: ClashFeedbackCenter?) {
        barOnceGone = feedback
        let write = held?.write
        held = nil
        write?()
    }

     
    func pageBack() {
        barOnceGone = nil
    }

     
     
     
     
    @MainActor func sayIfGone(_ reason: String, id: String) {
        barOnceGone?.sayWithoutCoveringAnUndo(ClashMacFeedbackSentences.couldNotSave(reason: reason, id: id), operation: id)
    }
}

 
struct ClashMacLocalRuleSetEditor: View {
     
     
     
    enum Kind: Hashable { case link, manual }

     
     
     
    struct Line: Identifiable, Equatable {
        let id = UUID()
        var raw: String
         
         
         
         
         
         
         
        var action: ClashStructuredRule.Action? {
            let head = raw.split(separator: ",", maxSplits: 1).first ?? ""
            return ClashStructuredRule.Action(
                rawValue: head.trimmingCharacters(in: .whitespaces).uppercased()
            )
        }
        var value: String {
            let parts = raw.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
            return parts.count > 1 ? String(parts[1]) : ""
        }
    }

    let value: ConfigurationLocalRuleSet?
    let candidates: ConfigurationRuleTargetCandidates
    let geoValues: ClashMacGeoValueLoader?
    let download: @MainActor (String) async throws -> ConfigurationRuleSetContent
     
    let save: (ConfigurationLocalRuleSet, String) async throws -> Void
    let close: () -> Void
    @Environment(\.clashMacEditorSyntax) private var syntax
    @Environment(\.locale) private var locale
    @Environment(\.configurationFieldCopy) private var copy
    @State private var name: String
    @State private var link: String
    @State private var lines: [Line]
    @State private var kind: Kind
    @State private var policy: String
    @State private var pickingPolicy = false
     
     
    @State private var addingLine = false
     
     
     
     
     
     
    static let lineActions: [ClashStructuredRule.Action] =
        ClashStructuredRule.availableActions(for: .macosPacketTunnel).filter { !ClashStructuredRule.refusedInARuleSet.contains($0) }

    @State private var lineAction: ClashStructuredRule.Action = .domainSuffix
    @State private var lineContent = ""
    @State private var pickingGeo = false
    @State private var pickedFrom: ClashMacGeoResource?
    @State private var busy = false
    @State private var error: String?

    init(
        value: ConfigurationLocalRuleSet?, policy: String, candidates: ConfigurationRuleTargetCandidates,
        geoValues: ClashMacGeoValueLoader? = nil,
        download: @escaping @MainActor (String) async throws -> ConfigurationRuleSetContent,
        save: @escaping (ConfigurationLocalRuleSet, String) async throws -> Void,
        close: @escaping () -> Void
    ) {
        self.value = value
        self.candidates = candidates
        self.geoValues = geoValues
        self.download = download
        self.save = save
        self.close = close
        let input = value?.input ?? ""
        let isLink = Self.looksLikeLink(input)
        _name = State(initialValue: value?.name ?? "")
        _link = State(initialValue: isLink ? input : "")
        _lines = State(initialValue: isLink ? [] : Self.lines(from: input))
        _kind = State(initialValue: isLink ? .link : .manual)
        _policy = State(initialValue: policy)
    }

     
     
     
     
     
    static func set(id: String, name: String, input: String, read: ConfigurationRuleSetContent) -> ConfigurationLocalRuleSet {
        ConfigurationLocalRuleSet(id: id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), input: input,
                                  rules: read.rules, link: read.link, behavior: read.behavior)
    }

     
    static func looksLikeLink(_ input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.contains("\n") && (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://"))
    }

     
     
    static func lines(from input: String) -> [Line] {
        input.split(separator: "\n", omittingEmptySubsequences: true)
            .map { Line(raw: $0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.raw.isEmpty }
    }

    private var input: String {
        kind == .link ? link.trimmingCharacters(in: .whitespacesAndNewlines) : lines.map(\.raw).joined(separator: "\n")
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !policy.isEmpty && !busy && !pickingPolicy && !addingLine
            && (kind == .link ? Self.looksLikeLink(link) : !lines.isEmpty)
    }

     
    private var assembledLine: String {
        var parts = [lineAction.rawValue]
        if lineAction.needsContent { parts.append(lineContent.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return parts.joined(separator: ",")
    }

    private var canAddLine: Bool {
        !lineAction.needsContent || !lineContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var title: ClashDisplayText {
        if pickingGeo, let resource = lineAction.clashMacGeoResource { return resource.rowTitle }
        if addingLine { return .copy("Add Rule") }
        if pickingPolicy { return .copy("Select Policy") }
        return .copy(value == nil ? "New Rule Set" : "Edit Rule Set")
    }

    var body: some View {
        ClashMacSheetFrame(
            title: title, subtitle: (pickingPolicy || addingLine) ? nil : .copy("My Rules"),
            width: 560, height: 520
        ) {
            if pickingGeo, let resource = lineAction.clashMacGeoResource, let geoValues {
                ClashMacGeoValuePickerPage(
                    resource: resource, current: lineContent, load: geoValues,
                    identifier: "configuration-center.rule-editor.rule-set.geo"
                ) { picked in
                    lineContent = picked
                    pickedFrom = resource
                    pickingGeo = false
                }
            } else if addingLine {
                lineForm
            } else if pickingPolicy {
                ClashMacTargetPickerPage(
                    candidates: candidates, current: policy,
                    identifier: "configuration-center.rule-editor.rule-set.policy"
                ) { picked in
                    policy = picked
                    pickingPolicy = false
                }
            } else {
                form
            }
        } leading: {
            if pickingGeo {
                Button { pickingGeo = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.rule-set.geo.back")
            } else if addingLine {
                Button { addingLine = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.rule-set.line.back")
            } else if pickingPolicy {
                Button { pickingPolicy = false } label: { Text(clash: .copy("Back")) }
                    .accessibilityIdentifier("configuration-center.rule-editor.rule-set.policy.back")
            }
        } trailing: {
            if addingLine, !pickingGeo {
                ClashMacSheetButtons(
                    closeIdentifier: "configuration-center.rule-editor.rule-set.line.cancel",
                    primaryTitle: .copy("Add"),
                    primaryIdentifier: "configuration-center.rule-editor.rule-set.line.add",
                    primaryDisabled: !canAddLine,
                    onClose: { addingLine = false },
                    onPrimary: addLine
                )
            } else if !pickingPolicy, !pickingGeo {
                ClashMacSheetButtons(
                    closeIdentifier: "configuration-center.rule-editor.rule-set.cancel",
                    primaryTitle: .copy("Save"),
                    primaryIdentifier: "configuration-center.rule-editor.rule-set.save",
                    primaryDisabled: !canSave,
                    isBusy: busy,
                    onClose: close,
                    onPrimary: commit
                )
            }
        }
        .onChange(of: lineAction) { changed in
             
             
            if changed.clashMacGeoResource != pickedFrom { lineContent = ""; pickedFrom = nil }
        }
    }

    private var form: some View {
        ClashMacSheetForm {
            Section {
                TextField(text: $name, prompt: Text(clash: .copy("e.g. 🎬 Netflix"))) { Text(clash: .copy("Name")) }
                    .disabled(busy)
                    .accessibilityIdentifier("configuration-center.rule-editor.rule-set.name")
            }
            Section {
                Picker(selection: $kind) {
                    Text(clash: .copy("Link")).tag(Kind.link)
                    Text(clash: .copy("Manual")).tag(Kind.manual)
                } label: {
                    Text(clash: .copy("Rules From"))
                }
                .pickerStyle(.segmented)
                .disabled(busy)
                .accessibilityIdentifier("configuration-center.rule-editor.rule-set.kind")
                if kind == .link {
                    TextField(text: $link, prompt: Text(verbatim: "https://")) { Text(clash: .copy("Link")) }
                        .disabled(busy)
                        .accessibilityIdentifier("configuration-center.rule-editor.rule-set.input")
                } else {
                     
                     
                     
                    ForEach(lines) { line in
                        ClashMacRuleSetLineRow(line: line)
                            .disabled(busy)
                            .contextMenu {
                                Button(role: .destructive) {
                                    lines.removeAll { $0.id == line.id }
                                } label: {
                                    Text(clash: .copy("Delete"))
                                }
                            }
                    }
                    .onDelete { offsets in lines.remove(atOffsets: offsets) }
                    Button {
                        lineAction = .domainSuffix
                        lineContent = ""
                        pickedFrom = nil
                        addingLine = true
                    } label: {
                        Text(clash: .copy("Add Rule"))
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("configuration-center.rule-editor.rule-set.line.open")
                }
            } footer: {
                Text(clash: .copy(kind == .link
                    ? "Paste a rule set link. Clash downloads it and keeps it up to date"
                    : "Add rules one by one. Choose where they all go below."))
            }
            Section {
                ClashMacTargetRow(
                    title: .copy("Policy"), value: policy,
                    identifier: "configuration-center.rule-editor.rule-set.policy.row"
                ) { pickingPolicy = true }
                .disabled(busy)
            } footer: {
                Text(clash: .copy("Whatever matches these rules goes here. Takes effect as soon as you save."))
            }
            if let error {
                Section {
                    Text(verbatim: error).foregroundStyle(.red)
                        .accessibilityIdentifier("configuration-center.rule-editor.rule-set.error")
                }
            }
        }
    }

     
     
     
    private var lineForm: some View {
        ClashMacSheetForm {
            Section {
                Picker(selection: $lineAction) {
                    ForEach(ClashMacRuleRowEditor.offeredActions(syntax, keeping: lineAction, lines: true), id: \.self) { item in
                        Text(verbatim: ConfigurationRuleWords.kindName(item.rawValue, locale: locale, copy: copy)).tag(item)
                    }
                } label: {
                    Text(clash: .copy("Rule Type"))
                }
                .accessibilityIdentifier("configuration-center.rule-editor.rule-set.line.action")
                if let resource = lineAction.clashMacGeoResource, geoValues != nil {
                    ClashMacGeoValueRow(
                        resource: resource, value: lineContent,
                        identifier: "configuration-center.rule-editor.rule-set.line.geo"
                    ) { pickingGeo = true }
                } else if lineAction.needsContent {
                    LabeledContent {
                        TextField(text: $lineContent, prompt: Text(verbatim: lineAction.contentPlaceholder)) {
                            Text(clash: .copy(lineAction.contentLabel))
                        }
                        .labelsHidden()
                        .font(.body.monospaced())
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("configuration-center.rule-editor.rule-set.line.content")
                    } label: {
                        Text(clash: .copy(lineAction.contentLabel))
                    }
                }
                 
                Text(clash: .format("Written as %@ in the configuration file", [assembledLine]))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func addLine() {
        guard canAddLine else { return }
        lines.append(Line(raw: assembledLine))
        addingLine = false
    }

    private func commit() {
        guard canSave else { return }
        busy = true
        error = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                let trimmed = input
                let set = Self.set(id: value?.id ?? UUID().uuidString.lowercased(), name: name,
                                   input: trimmed, read: try await download(trimmed))
                try await save(set, policy)
                close()
            } catch {
                self.error = ClashErrorCopy.message(error, locale: locale)
            }
        }
    }
}

 
 
 
extension View {
     
     
     
     
     
     
     
    func clashMacRuleListRows() -> some View {
        environment(\.defaultMinListRowHeight, ClashMacRuleListMetrics.leastRowHeight)
    }
}

enum ClashMacRuleListMetrics {
     
    static let leastRowHeight: CGFloat = 36
}

struct ClashMacRuleSetLineRow: View {
    let line: ClashMacLocalRuleSetEditor.Line

    var body: some View {
         
         
        ConfigurationRuleRow(line.raw, hasTarget: false, showsChevron: false)
            .accessibilityIdentifier("configuration-center.rule-editor.rule-set.line.\(line.raw)")
    }
}

 
 
struct ClashMacNamePrompt: View {
    let title: ClashDisplayText
    let initial: String
    let nameIdentifier: String
    let cancelIdentifier: String
    let saveIdentifier: String
    let commit: (String) async throws -> Void
    let close: () -> Void
    @Environment(\.locale) private var locale
    @State private var name: String
    @State private var busy = false
    @State private var error: String?

    init(
        title: ClashDisplayText, initial: String,
        nameIdentifier: String, cancelIdentifier: String, saveIdentifier: String,
        commit: @escaping (String) async throws -> Void, close: @escaping () -> Void
    ) {
        self.title = title
        self.initial = initial
        self.nameIdentifier = nameIdentifier
        self.cancelIdentifier = cancelIdentifier
        self.saveIdentifier = saveIdentifier
        self.commit = commit
        self.close = close
        _name = State(initialValue: initial)
    }

    var body: some View {
        ClashMacSheetFrame(title: title, width: 480, height: 230) {
            ClashMacSheetForm {
                Section {
                    TextField(text: $name, prompt: Text(clash: .copy("Name"))) { Text(clash: .copy("Name")) }
                        .disabled(busy)
                        .accessibilityIdentifier(nameIdentifier)
                }
                if let error {
                    Section { Text(verbatim: error).foregroundStyle(.red) }
                }
            }
        } trailing: {
            ClashMacSheetButtons(
                closeIdentifier: cancelIdentifier,
                primaryTitle: .copy("Save"),
                primaryIdentifier: saveIdentifier,
                primaryDisabled: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy,
                isBusy: busy,
                onClose: close,
                onPrimary: {
                    busy = true
                    error = nil
                    Task { @MainActor in
                        defer { busy = false }
                        do { try await commit(name.trimmingCharacters(in: .whitespacesAndNewlines)); close() }
                        catch { self.error = ClashErrorCopy.message(error, locale: locale) }
                    }
                }
            )
        }
    }
}

private enum ClashMacRuleSourceError: Error { case foreignKeys }

 
 
public typealias ClashMacRuleSourceCheck = @Sendable (_ text: String, _ document: OrderedJSON, _ previous: OrderedJSON,
                                                      _ locale: Locale) throws -> ClashMacRuleSourceRefusal?

 
 
 
public struct ClashMacRuleSourceRefusal: Error, Equatable, Sendable {
    public var line: Int?
    public var message: String

    public init(line: Int?, message: String) {
        self.line = line
        self.message = message
    }
}

 
 
public struct ClashMacSourceMark: Equatable, Sendable {
    public let id = UUID()
    public let line: Int

    public init(line: Int) {
        self.line = line
    }
}

 
private struct ClashMacEditRefusal: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

 
 
 
 
struct ClashMacMemberChecklist: View {
    let candidates: ConfigurationRuleTargetCandidates
    @Binding var selected: [String]
     
    let keepsOne: Bool
    let identifier: String
    @State private var query = ""
    @Environment(\.clashRuleTargetSearch) private var targetSearch
     
     
     
    @State private var searched: [ConfigurationRuleTargetCandidates.Section] = []
    @State private var searching = false

    private func title(_ section: ConfigurationRuleTargetCandidates.Section) -> ClashDisplayText {
        switch section.kind {
        case .builtin: return .copy("Built-in")
        case .groups: return .copy("Policy Groups")
        case .source: return .verbatim(section.sourceLabel ?? section.id)
        case .providers: return .verbatim(section.sourceLabel ?? section.id)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField(text: $query, prompt: Text(clash: .copy("Search"))) { Text(clash: .copy("Search")) }
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .accessibilityIdentifier("\(identifier).search")
            Divider()
            List {
                ForEach(ClashMacTargetSearch.merge(candidates.filtered(by: query), searched).sections) { section in
                    Section {
                        ForEach(section.names, id: \.self) { name in
                            Toggle(isOn: Binding(get: { selected.contains(name) }, set: { on in
                                if on {
                                    if !selected.contains(name) { selected.append(name); targetSearch?.recordUse(name) }
                                } else if !keepsOne || selected.count > 1 {
                                    selected.removeAll { $0 == name }
                                }
                            })) {
                                Text(verbatim: name).lineLimit(1)
                            }
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("\(identifier).item")
                        }
                    } header: {
                        Text(clash: title(section))
                    }
                }
            }
            .listStyle(.inset)
        }
         
         
        .task(id: query) {
            await ClashMacTargetSearch.run(targetSearch, query: query, current: selected,
                                           searching: $searching, into: $searched)
        }
    }
}


 
 
private struct ClashMacReturnOpens: ViewModifier {
    let open: (() -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.onKeyPress(.return) {
                guard let open else { return .ignored }
                open()
                return .handled
            }
        } else {
            content
        }
    }
}
