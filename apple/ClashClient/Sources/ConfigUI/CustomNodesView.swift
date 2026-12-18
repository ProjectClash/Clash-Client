import ClashClientKit
import ClashClientUI
import SwiftUI

enum CustomNodeAppendError: LocalizedError {
    case missingName

    var errorDescription: String? {
        switch self {
        case .missingName:
             
             
            return "Give the node a name before saving."
        }
    }
}

private enum CustomNodeRoute: Hashable, Identifiable {
    case add
     
     
    case addFromLink(String)
    case edit(String)

    var id: String {
        switch self {
        case .add: return "add"
         
         
         
        case .addFromLink(let json): return "add-from-link:\(json)"
        case .edit(let rowID): return "edit:\(rowID)"
        }
    }
}

 
 
 
enum CustomNodeAppend {
    static func appended(
        payload: [[String: Any]],
        editedJSON: String
    ) throws -> [[String: Any]] {
        guard var node = try JSONSerialization.jsonObject(with: Data(editedJSON.utf8))
                as? [String: Any] else {
            throw ProfileProviderDefinitionError.invalidPayload
        }
         
         
         
        let name = (node["name"] as? String) ?? ""
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CustomNodeAppendError.missingName
        }
        node["name"] = ProfileLabelPolicy.deduplicate(
            name,
            existing: payload.compactMap { $0["name"] as? String }
        )
        return payload + [node]
    }
}

 
 
 
 
 
 
 
 
 
 
final class CustomNodesEditorState: ObservableObject {
    @Published var draft: ProfileProviderDefinitionsDraft?
    @Published var hasLoadedOnce = false
    @Published var openedWith: [InlineProxyRow] = []
    @Published var pendingRenames: [(old: String, new: String)] = []
    @Published var customRows: [InlineProxyRow] = []
}

struct CustomNodesView: View {
    @StateObject private var editorState: CustomNodesEditorState
    let profile: Profile
    let sourceYAML: String?
     
     
     
     
     
     
     
    let dialerCandidatesOverride: (() -> DialerProxyCandidates)?
    let loadDraft: () throws -> ProfileProviderDefinitionsDraft
    let prepareDraft: (() async throws -> ProfileProviderDefinitionsDraft)?
    let saveDraft: (ProfileProviderDefinitionsDraft) throws -> Void
     
     
     
     
     
     
     
    let savePayload: ((String?) throws -> Void)?
    let savePayloadAsync: ((String?) async throws -> Void)?
    let onSaved: (() -> Void)?
    let libraryDraft: Bool
     
     
     
    let joining: CustomNodesJoining?
    let isFirstConfigurationStep: Bool
    @State private var isSaving = false
    private var isBusy: Bool { isApplying || isSaving }
     
    let applyEdits: (() -> Void)?
     
     
     
     
     
     
     
    let isApplying: Bool
     
     
     
    let renameNode: (_ old: String, _ new: String) throws -> Void
    let tabHeader: ((Bool) -> AnyView)?
    let ownsNavigationContainer: Bool
     
     
     
     
    let hostedSave: ClashHostedSave?
     
     

    static let customProviderName = "clash-custom"

     
     
     
     
    static func headerName(_ profile: Profile, locale: Locale) -> String {
        ConfigurationSourceRecord.displayLabel(profile.label, origin: .customNodes, locale: locale)
    }

     
     
     
    @StateObject private var dismiss = ClashDismissHandle()
    @Environment(\.clashPushRoute) private var pushRoute
    @Environment(\.locale) private var locale
     
     
    @State private var addRequested = false
    private var draft: ProfileProviderDefinitionsDraft? { get { editorState.draft } nonmutating set { editorState.draft = newValue } }
    @Environment(\.clashInsideProductModalPresentation)
    private var insideProductModal
    private var hasLoadedOnce: Bool { get { editorState.hasLoadedOnce } nonmutating set { editorState.hasLoadedOnce = newValue } }
    @State private var asksAboutUnsaved = false

     
     
     
     
     
     
    private var openedWith: [InlineProxyRow] { get { editorState.openedWith } nonmutating set { editorState.openedWith = newValue } }
     
     
     
     
     
    private var pendingRenames: [(old: String, new: String)] { get { editorState.pendingRenames } nonmutating set { editorState.pendingRenames = newValue } }

    private var hasUnsavedEdits: Bool {
         
         
         
         
        UnsavedEditPolicy.decision(
            original: openedWith.map(\.json).joined(separator: "\n"),
            current: customRows.map(\.json).joined(separator: "\n")
        ) == .offerToSave
    }
    private var customRows: [InlineProxyRow] { get { editorState.customRows } nonmutating set { editorState.customRows = newValue } }
    @State private var errorMessage = ""
     
    @State private var fieldsLeftBehind = ""
     
    @State private var pasteRefusal: ShareLinkPasteRefusal?
     
     
     
     
    @State private var pastedNode: PastedNode?
     
     
    @State private var writesAfterRefusal = false
     
    @Environment(\.configurationFieldCopy) private var fieldCopy

    init(
        profile: Profile,
        sourceYAML: String?,
        dialerCandidates: (() -> DialerProxyCandidates)? = nil,
        ownsNavigationContainer: Bool = true,
        tabHeader: ((Bool) -> AnyView)? = nil,
        editorState: CustomNodesEditorState? = nil,
        hostedSave: ClashHostedSave? = nil,
        loadDraft: @escaping () throws -> ProfileProviderDefinitionsDraft,
        prepareDraft: (() async throws -> ProfileProviderDefinitionsDraft)? = nil,
        saveDraft: @escaping (ProfileProviderDefinitionsDraft) throws -> Void,
        savePayload: ((String?) throws -> Void)? = nil,
        savePayloadAsync: ((String?) async throws -> Void)? = nil,
        onSaved: (() -> Void)? = nil,
        libraryDraft: Bool = false,
        isFirstConfigurationStep: Bool = false,
        joining: CustomNodesJoining? = nil,
        applyEdits: (() -> Void)? = nil,
        isApplying: Bool = false,
        renameNode: @escaping (_ old: String, _ new: String) throws -> Void
    ) {
        _editorState = StateObject(wrappedValue: editorState ?? CustomNodesEditorState())
        self.profile = profile
        self.sourceYAML = sourceYAML
        self.dialerCandidatesOverride = dialerCandidates
        self.ownsNavigationContainer = ownsNavigationContainer
        self.tabHeader = tabHeader
        self.hostedSave = hostedSave
        self.loadDraft = loadDraft
        self.prepareDraft = prepareDraft
        self.saveDraft = saveDraft
        self.savePayload = savePayload
        self.savePayloadAsync = savePayloadAsync
        self.onSaved = onSaved
        self.libraryDraft = libraryDraft
        self.isFirstConfigurationStep = isFirstConfigurationStep
        self.joining = joining
        self.applyEdits = applyEdits
        self.isApplying = isApplying
        self.renameNode = renameNode
    }

    private var customPayload: [[String: Any]] {
        customRows.compactMap {
            try? JSONSerialization.jsonObject(with: Data($0.json.utf8))
                as? [String: Any]
        }
    }

    var body: some View {
        ClashFeatureNavigationContainer(
            ownsNavigationContainer: ownsNavigationContainer
        ) {
            VStack(spacing: 0) {
                if let tabHeader { tabHeader(hasUnsavedEdits || pastedNode != nil).disabled(isBusy) }
                content
            }
        }
        .accessibilityIdentifier("custom-nodes")
         
        .onDisappear { pasteRefusal = nil }
        .onChange(of: addRequested) { requested in
            guard requested else { return }
            addRequested = false
             
             
            editorSelection = .add
        }
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
        .clashProductModal(item: $editorSelection, role: .page) { route in
            ClashFeatureNavigationContainer {
                nodeDestination(for: route)
            }
            .clashPageSizedSheet()
        }

         
         
         
         
         
         
         
         
         
         
        .clashRegistersDeparture(
             
             
            isDirty: hasUnsavedEdits || pastedNode != nil || !pendingRenames.isEmpty,
            isBusy: isBusy,
             
            saveAnswering: { answer in
                commitEdits { answer($0 ? .saved : .refused(nil)) }
            },
            discard: { discardEdits() }
        )
        .disabled(isSaving)
        .clashPageProbe("custom-nodes")
        .clashCapturesDismiss(dismiss)
         
         
         
         
        .clashOnScreen { onScreen in
            if onScreen {
                publishToHost(hostedState)
            } else {
                hostedSave?.canSave = false
                hostedSave?.isSaving = false
                hostedSave?.cancel = nil
            }
        }
        .onChange(of: hostedState) { publishToHost($0) }
    }

    @ToolbarContentBuilder
    private var ownToolbar: some ToolbarContent {
         
         
         
         
         
         
         
        ToolbarItem(placement: .cancellationAction) {
             
            if ownsNavigationContainer, !insideProductModal {
                Button("Cancel") { cancelOrAsk() }
                    .accessibilityIdentifier("custom-nodes.cancel")
            }
        }
        ToolbarItem(placement: .confirmationAction) {
             
             
             
             
             
            Button {
                commitEdits()
            } label: {
                ClashActionProgressLabel(.copy(isFirstConfigurationStep ? "Next" : "Save"), isBusy: isBusy)
            }
             
             
            .disabled(isBusy || !(hasUnsavedEdits || pastedNode != nil))
            .accessibilityIdentifier("custom-nodes.save")
        }
    }

     
    private func cancelOrAsk() {
        if hasUnsavedEdits || pastedNode != nil {
            asksAboutUnsaved = true
        } else {
            leave()
        }
    }

     
     
     
    private func leave() {
        if let hostedSave {
            hostedSave.leave()
        } else {
            dismiss()
        }
    }

     
     
     
    private func publishToHost(_ state: CustomNodesHostedState) {
        guard let hostedSave else { return }
         
        if hostedSave.canSave != state.canSave { hostedSave.canSave = state.canSave }
        if hostedSave.isSaving != state.isSaving { hostedSave.isSaving = state.isSaving }
        hostedSave.save = { commitEdits() }
        hostedSave.cancel = { cancelOrAsk() }
    }

    private var hostedState: CustomNodesHostedState {
        CustomNodesHostedState(canSave: hasUnsavedEdits || pastedNode != nil, isSaving: isBusy)
    }

     
    @State private var editorSelection: CustomNodeRoute?

    private var content: some View {
        ClashClientUI.ClashProfileCollectionPage(
            profileName: Self.headerName(profile, locale: locale),
            message: ""
        ) {
            ClashSymbolImage(symbol: .profileClipboard)
        } content: {
            customSection
            shareLinkSection
        }
        .navigationTitle(ClashCopy.key(isFirstConfigurationStep ? "Create Nodes 1/2" : (libraryDraft ? ClashConfigurationAddition.nodes.title : "Custom Nodes")))
        .clashStableNavigationDestination(for: CustomNodeRoute.self) {
            route in
            nodeDestination(for: route)
        }
        .clashFeaturePresentation(
            ownsNavigationContainer: ownsNavigationContainer
        )
         
        .modifier(CustomNodesOwnToolbar(shows: hostedSave == nil) { ownToolbar })
        .alert("Save your changes?", isPresented: $asksAboutUnsaved) {
             
             
            Button("Save") {
                commitEdits { saved in
                     
                     
                    guard saved, hostedSave == nil else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { dismiss() }
                }
            }
             
             
             
             
             
             
            Button("Discard", role: .destructive) {
                discardEdits()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    leave()
                }
            }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("These nodes have changes that have not been saved.")
        }
         
         
        .alert(
            ClashCopy.key("Could Not Save"),
            isPresented: showsError
        ) {
            Button("OK", role: .cancel) {
                errorMessage = ""
                writeTheRestAfterRefusal()
            }
        } message: {
            Text(clash: .copy(errorMessage))
        }
         
         
         
        .task { await reload() }
    }


    private var showsError: Binding<Bool> {
        Binding(get: { !errorMessage.isEmpty }, set: {
            if !$0 {
                errorMessage = ""
                writeTheRestAfterRefusal()
            }
        })
    }

     

    @ViewBuilder
    private var customSection: some View {
         
         
         
        if let joining {
            Section {
                Text(verbatim: joining.line(locale: locale))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("custom-nodes.joining")
            }
            if customPayload.isEmpty {
                Section {
#if os(macOS)
                    macAddRow
#else
                    touchAddRow
#endif
                }
            } else {
                Section {
#if os(macOS)
                    nodeRows
                    macAddRow
#else
                    touchNodeRows
                    touchAddRow
#endif
                }
            }
        } else {
            ownSourceSection
        }
    }

    @ViewBuilder
    private var ownSourceSection: some View {
#if os(macOS)
         
         
         
         
         
         
         
        if customPayload.isEmpty {
            Section {
                emptyHint
            }
            Section {
                macAddRow
            } footer: {
                customFooter
            }
        } else {
            Section {
                nodeRows
                macAddRow
            } footer: {
                customFooter
            }
        }
#else
         
         
         
         
         
        if customPayload.isEmpty {
            Section { emptyHint }
            Section { touchAddRow } footer: { customFooter }
        } else {
            Section {
                touchNodeRows
                touchAddRow
            } footer: {
                customFooter
            }
        }
#endif
    }

     
     
     
    private var shareLinkSection: some View {
        Section {
            HStack {
                Text(ClashCopy.key("Add from a share link"))
                Spacer()
                ClashPasteControl { importShareLinks($0) }
            }

             
             
             
            if let pasteRefusal {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ClashCopy.key(ShareLinkPasteRefusal.title)).font(.subheadline.weight(.semibold))
                    Text(clash: pasteRefusal.reason)
                        .font(.subheadline)
                    if let words = pasteRefusal.coreSentence {
                        Text(verbatim: words).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("custom-nodes.paste.refusal")
            }

             
             
            if let pastedNode {
                 
                 
                 
                 
                 
                 
                 
                Button {
                    editorSelection = .addFromLink(pastedNode.json)
                } label: {
                     
                     
                     
                     
                     
                     
                     
                     
                    nodeRow(name: pastedNode.name, type: pastedNode.type)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
#if os(macOS)
                .accessibilityIdentifier("custom-nodes.pasted.\(pastedNode.name)")
#else
                .accessibilityIdentifier("custom-nodes.pasted")
#endif
                 
                 
                 
                 
                 
                if !fieldsLeftBehind.isEmpty {
                    Text(clash: .copy(fieldsLeftBehind))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("custom-nodes.pasted.fields-left-behind")
                }
            }
        } footer: {
            Text(ClashCopy.key("Share links such as ss:// or vmess://."))
        }
    }

     
    struct PastedNode: Equatable {
        let json: String
        let name: String
        let type: String
    }

     
     
     
     
     
     
    static func savingWithPasted(
        _ staged: [[String: Any]],
        pasted: PastedNode,
        catalog: ConfigurationFieldCatalog?,
        copy: ConfigurationFieldCopy,
        locale: Locale
    ) -> (payload: [[String: Any]], refusal: ClashDisplayText?) {
        do {
            let json = try ProxyNodeDetailsView.newNodeJSON(
                for: record(fromNodeJSON: pasted.json) ?? newNodeTemplate, catalog: catalog, copy: copy, locale: locale
            )
            return (try CustomNodeAppend.appended(payload: staged, editedJSON: json), nil)
        } catch {
            return (staged, ProxyNodeDetailsView.reason(for: error))
        }
    }

     
     
     
     
     
     
     
     
     
    private var emptyHint: some View {
         
         
         
         
        ClashEmptyState(
            title: "No Custom Nodes",
            message: "",
            symbol: .serverRack
        )
        .listRowSeparator(.hidden)
    }

#if os(macOS)
    private var nodeRows: some View {
        ForEach(customRows) { row in
            if let record = Self.record(for: row) {
                Button {
                    editorSelection = .edit(row.id)
                } label: {
                     
                     
                     
                    nodeRow(name: record.name, type: record.type)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("custom-nodes.node.\(record.name)")
            }
        }
        .onDelete(perform: removeCustomNodes)
    }
#endif

#if os(macOS)
     
     
     
     
     
    private var macAddRow: some View {
        ClashAddRow(Text(ClashCopy.key("Add Node"))) {
            addRequested = true
        }
        .accessibilityIdentifier("custom-nodes.row.add")
    }
#else
     
     
    private var touchAddRow: some View {
        ClashAddRow(Text(ClashCopy.key("Add Node"))) {
            editorSelection = .add
        } touchLabel: {
            Label(ClashCopy.key("Add Node"), systemImage: ClashSymbol.plus.name)
        }
        .accessibilityIdentifier("custom-nodes.row.add")
    }

    private var touchNodeRows: some View {
        ForEach(customRows) { row in
            if let record = Self.record(for: row) {
                Button {
                    editorSelection = .edit(row.id)
                } label: {
                     
                     
                     
                    nodeRow(name: record.name, type: record.type)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("custom-nodes.node.\(record.name)")
            }
        }
        .onDelete(perform: removeCustomNodes)
    }
#endif

     
     
     
     
     
    private var customFooter: some View {
         
         
         
         
         
         
         
         
         
         
         
        Text(clash: .copy("To use these nodes, turn them on under Node Sources in your profile."))
    }

    @ViewBuilder
    private func nodeDestination(
        for route: CustomNodeRoute
    ) -> some View {
        switch route {
        case .addFromLink(let json):
            ProxyNodeDetailsView(
                record: Self.record(fromNodeJSON: json) ?? Self.newNodeTemplate,
                retest: {},
                saveNode: { _, edited in
                    try appendCustomNode(json: edited)
                     
                     
                     
                    pastedNode = nil
                    fieldsLeftBehind = ""
                },
                showsTesting: false,
                isNew: true,
                dialerRouting: .payloadField,
                dialerCandidates: { [dialerCandidatesOverride] in
                    if let dialerCandidatesOverride { return dialerCandidatesOverride() }
                    return DialerProxyCandidates.make(
                        sourceYAML: sourceYAML,
                        excluding: ""
                    )
                },
                onDone: { editorSelection = nil }
            )
        case .add:
            ProxyNodeDetailsView(
                record: Self.newNodeTemplate,
                retest: {},
                saveNode: { _, edited in
                    try appendCustomNode(json: edited)
                },
                showsTesting: false,
                isNew: true,
                dialerRouting: .payloadField,
                dialerCandidates: { [dialerCandidatesOverride] in
                    if let dialerCandidatesOverride { return dialerCandidatesOverride() }
                    return DialerProxyCandidates.make(
                        sourceYAML: sourceYAML,
                        excluding: ""
                    )
                },
                onDone: { editorSelection = nil }
            )
        case .edit(let id):
            if let row = customRows.first(where: { $0.id == id }),
               let record = Self.record(for: row)
            {
                ProxyNodeDetailsView(
                    record: record,
                    retest: {},
                    saveNode: { _, edited in
                        try replaceCustomNode(id: row.id, json: edited)
                    },
                    showsTesting: false,
                    dialerRouting: .payloadField,
                    dialerCandidates: { [dialerCandidatesOverride] in
                        if let dialerCandidatesOverride { return dialerCandidatesOverride() }
                        return DialerProxyCandidates.make(
                            sourceYAML: sourceYAML,
                            excluding: record.name
                        )
                    },
                    onDone: { editorSelection = nil }
                )
            } else {
                VStack(spacing: ClashTheme.Spacing.row) {
                    Text(clash: .copy("This node no longer exists."))
                        .foregroundStyle(.secondary)
                    ClashOpeningCancelButton()
                }
                .clashPageTitle("Custom Nodes")
                .clashDetailPageInsets()
            }
        }
    }

     
     
     
     
     
    static func record(fromNodeJSON json: String) -> ProxyNodeRecord? {
        guard let node = try? JSONSerialization.jsonObject(with: Data(json.utf8))
                as? [String: Any],
              let name = node["name"] as? String,
              let type = node["type"] as? String else { return nil }
        return ProxyNodeRecord(
            name: name,
            type: type,
            delay: nil,
            groupNames: [],
            protocolDetails: ProxyProtocolCatalog.details(for: node)
        )
    }

     
     
     
    private func importShareLinks(_ raw: String) {
        errorMessage = ""
        pasteRefusal = nil
         
         
        Task { @MainActor in
            do {
                let (nodes, notHonoured) = try await Task.detached(priority: .userInitiated) {
                    try ShareLinkNodeImport.imported(from: raw)
                }.value
                guard nodes.count == 1, let node = nodes.first else {
                    pasteRefusal = ShareLinkPasteRefusal(reason: .copy(
                        "Paste one node link at a time. For the link from your provider, use Add Profile."))
                    return
                }
                guard let record = Self.record(fromNodeJSON: node) else {
                    pasteRefusal = ShareLinkPasteRefusal(ShareLinkNodeImportError.notNodes)
                    return
                }
                pastedNode = PastedNode(json: node, name: record.name, type: record.type)
                 
                 
                 
                fieldsLeftBehind = notHonoured.map(\.message).joined(separator: "\n")
            } catch {
                 
                 
                pasteRefusal = ShareLinkPasteRefusal(error)
            }
        }
    }

     
     
    static var newNodeTemplate: ProxyNodeRecord {
         
         
         
         
        var template: [String: Any] = [
            "name": "",
            "type": "ss",
            "server": "",
            "cipher": "aes-128-gcm",
            "password": "",
        ]
        ProxyEditorNewNodeDefaults.applying(to: &template, typeID: "ss")
        return ProxyNodeRecord(
            name: "",
            type: "ss",
            delay: nil,
            groupNames: [],
            protocolDetails: ProxyProtocolCatalog.details(for: template)
        )
    }

    private func appendCustomNode(json: String) throws {
        try persistCustomPayloadOrThrow(
            try CustomNodeAppend.appended(payload: customPayload, editedJSON: json)
        )
    }

     
     
     
    private func replaceCustomNode(id: String, json: String) throws {
        guard let value = try JSONSerialization.jsonObject(with: Data(json.utf8))
                as? [String: Any] else {
            throw ProfileProviderDefinitionError.invalidPayload
        }
        guard let index = customRows.firstIndex(where: { $0.id == id }) else {
            throw ProfileProviderDefinitionError.invalidPayload
        }
        var payload = customPayload
        guard payload.indices.contains(index) else {
            throw ProfileProviderDefinitionError.invalidPayload
        }
         
         
         
         
        let previousName = payload[index]["name"] as? String
         
         
         
         
        let normalized = value
        let newName = normalized["name"] as? String
        if let newName, newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ProfileProviderDefinitionError.invalidPayload
        }
         
         
        if let newName, newName != previousName,
           payload.enumerated().contains(where: {
               $0.offset != index && ($0.element["name"] as? String) == newName
           }) {
            throw ProfileProviderDefinitionError.invalidPayload
        }
        payload[index] = normalized
        let renamed = newName.flatMap { new in
            previousName.flatMap { old in old == new ? nil : (old, new) }
        }
        try persistCustomPayloadOrThrow(payload, renaming: renamed)
    }

    private func removeCustomNodes(at offsets: IndexSet) {
        let doomed = Set(offsets.compactMap { customRows.indices.contains($0) ? customRows[$0].id : nil })
        persistCustomPayload(
            customRows.filter { !doomed.contains($0.id) }.compactMap(\.mapping)
        )
    }

    private func persistCustomPayload(_ payload: [[String: Any]]) {
        do {
            try persistCustomPayloadOrThrow(payload)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

     
     
     
     
     
     
    private func persistCustomPayloadOrThrow(
        _ payload: [[String: Any]],
        renaming: (old: String, new: String)? = nil
    ) throws {
        let began = DispatchTime.now().uptimeNanoseconds
        defer {
            ClashPerf.note(
                "stage.node \(Double(DispatchTime.now().uptimeNanoseconds - began) / 1_000_000)ms"
                    + " rows=\(customRows.count)"
            )
        }
        if let renaming { pendingRenames.append(renaming) }
        customRows = InlineProxyRow.rows(from: payload)
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    private func commitEdits(takingPasted: Bool = true, completion: @escaping (Bool) -> Void = { _ in }) {
        guard !isBusy else { completion(false); return }
        isSaving = true
        Task { @MainActor in
            defer { isSaving = false }
            await writeEdits(takingPasted: takingPasted, completion: completion)
        }
    }

     
    private func writeTheRestAfterRefusal() {
        guard writesAfterRefusal else { return }
        writesAfterRefusal = false
        commitEdits(takingPasted: false)
    }

    @MainActor
    private func writeEdits(takingPasted: Bool, completion: (Bool) -> Void) async {
        let began = DispatchTime.now().uptimeNanoseconds
        defer {
            ClashPerf.note(
                "commit.nodes \(Double(DispatchTime.now().uptimeNanoseconds - began) / 1_000_000)ms"
                    + " rows=\(customRows.count) renames=\(pendingRenames.count)"
            )
        }
        guard hasUnsavedEdits || !pendingRenames.isEmpty || pastedNode != nil else {
            completion(true)
            return
        }
        var payload = customPayload
        var tookPasted = false
        if takingPasted, let pastedNode {
             
             
            let catalog = try? await ProfilesViewModel.loadSyntaxCatalog().fieldCatalog
            let saving = Self.savingWithPasted(payload, pasted: pastedNode, catalog: catalog, copy: fieldCopy, locale: locale)
            if let refusal = saving.refusal {
                errorMessage = ClashCopy.string(for: refusal, locale: locale)
                writesAfterRefusal = hasUnsavedEdits || !pendingRenames.isEmpty
                completion(false)
                return
            }
            payload = saving.payload
            tookPasted = true
        }
        guard tookPasted || hasUnsavedEdits || !pendingRenames.isEmpty else {
            completion(true)
            return
        }
        do {
            for rename in pendingRenames {
                payload = ProxyNodeRename.applying(
                    to: payload, from: rename.old, to: rename.new
                )
            }
            if let savePayloadAsync {
                try await savePayloadAsync(CustomNodePayload.definitionJSON(for: payload))
            } else if let savePayload {
                try savePayload(CustomNodePayload.definitionJSON(for: payload))
            } else {
                 
                 
                 
                 
                guard var working = draft ?? (try? loadDraft()) else {
                    throw ProfileProviderDefinitionError.profileChanged
                }
                 
                 
                try CustomNodePayload.write(payload, into: &working)
                try saveDraft(working)
                draft = working
            }
            for rename in pendingRenames {
                try renameNode(rename.old, rename.new)
            }
            pendingRenames = []
            customRows = InlineProxyRow.rows(from: payload)
            openedWith = customRows
             
            if tookPasted {
                pastedNode = nil
                fieldsLeftBehind = ""
            }
            applyEdits?()
            completion(true)
            onSaved?()
        } catch {
            errorMessage = error.localizedDescription
            completion(false)
        }
    }

     
     
    private func discardEdits() {
        customRows = openedWith
        pendingRenames = []
         
        pastedNode = nil
        fieldsLeftBehind = ""
    }

     

    private static func record(for proxy: [String: Any]) -> ProxyNodeRecord? {
        guard let name = proxy["name"] as? String,
              let type = proxy["type"] as? String,
              let details = ProxyProtocolCatalog.details(for: proxy) else { return nil }
        return ProxyNodeRecord(
            name: name,
            type: type,
            delay: nil,
            groupNames: [],
            protocolDetails: details
        )
    }

     
     
    private static func record(for row: InlineProxyRow) -> ProxyNodeRecord? {
        guard let mapping = row.mapping else { return nil }
        return record(for: mapping)
    }

    private func nodeRow(name: String, type: String) -> some View {
        HStack(spacing: ClashTheme.Spacing.row) {
            Text(name)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text(type)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    private var payloadFromOverride: String?? {
        guard let spec = profile.providerDefinitions else { return .some(nil) }
        guard let row = spec.proxyProviders.first(
            where: { $0.name == Self.customProviderName }
        ) else { return .some(nil) }
        return .some(row.definitionJSON)
    }

    @MainActor
    private func reload() async {
        if libraryDraft && hasLoadedOnce { return }
        do {
             
             
             
             
            if let stored = payloadFromOverride, !hasUnsavedEdits {
                hasLoadedOnce = true
                customRows = try CustomNodePayload.rows(inDefinition: stored)
                 
                 
                 
                openedWith = customRows
                return
            }
            guard prepareDraft != nil || !hasUnsavedEdits else { return }
            let loaded: ProfileProviderDefinitionsDraft
            if let prepareDraft {
                loaded = try await prepareDraft()
            } else {
                loaded = try loadDraft()
            }
            try apply(loaded)
        } catch {
            draft = nil
            customRows = []
            openedWith = []
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func apply(_ loaded: ProfileProviderDefinitionsDraft) throws {
        draft = loaded
        customRows = try CustomNodePayload.rows(
            inDefinition: loaded.records(kind: .proxy)
                .first { $0.name == Self.customProviderName }?
                .definitionJSON
        )
        openedWith = customRows
    }
}

 
struct CustomNodesHostedState: Equatable {
    let canSave: Bool
    let isSaving: Bool
}

 
private struct CustomNodesOwnToolbar<Items: ToolbarContent>: ViewModifier {
    let shows: Bool
    @ToolbarContentBuilder let items: () -> Items

    @ViewBuilder
    func body(content: Content) -> some View {
        if shows {
            content.toolbar(content: items)
        } else {
            content
        }
    }
}

 
 
 
struct CustomNodesJoining: Equatable {
     
    let name: String
     
    let count: Int

    func line(locale: Locale) -> String {
        ClashCopy.format("New nodes go to “%1$@” (%2$lld so far).", locale: locale, name, Int64(count))
    }
}
