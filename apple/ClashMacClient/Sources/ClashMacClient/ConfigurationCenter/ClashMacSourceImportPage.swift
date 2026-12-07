import AppKit
import ClashClientKit
import ClashClientUI
import SwiftUI
import UniformTypeIdentifiers

 
 
 
 
 
 
 
public struct ClashMacSourceImportActions {
     
    public var fetch: @MainActor (String, String) async throws -> ConfigurationSourcePayload
     
     
     
     
     
    public var readFile: @MainActor (String, Data, [ClashMacImportResourceFile]) async throws -> ConfigurationSourcePayload
     
     
    public var fetchNodesOnly: (@MainActor (String, String) async throws -> ConfigurationSourcePayload)?
    public var readFileNodesOnly: (@MainActor (String, Data, [ClashMacImportResourceFile]) async throws -> ConfigurationSourcePayload)?
     
     
     
     
    public var fileBytes: (URL) throws -> Data = { try Data(contentsOf: $0) }
     
     
     
     
    public var readPasted: (@MainActor (String, String, [ClashMacImportResourceFile], Bool) async throws -> ConfigurationSourcePayload)?
     
     
     
    public var refusedNodeCount: ((Error) -> Int?)?
     
     
     
    public var importOriginal: (@MainActor (ConfigurationSourcePayload) async throws -> Void)?
     
     
    public var readNodes: (@MainActor (String) async throws -> ConfigurationSourcePayload)?
     
     
     
    public var newRuleScheme: ClashMacNewRuleSchemeActions?
     
     
    public var addRuleSet: (@MainActor (ClashMacRuleSetImportDraft) async throws -> Void)?
     
     
     
     
     
    public var ruleSetAtLink: (@MainActor (String, Error) async -> (found: ClashRuleSetSniff.Found, link: String)?)?
     
     
     
    public var fetchRules: (@MainActor (String, String) async throws -> ConfigurationSourcePayload)?
     
     
     
    public var ruleSetIn: (@MainActor (Data) async -> ClashRuleSetSniff.Found?)?
     
     
     
     
     
     
     
    public var customNodesEditor: ((_ accept: @escaping (ConfigurationSourcePayload) async throws -> Void, _ close: @escaping () -> Void, _ hostedSave: ClashHostedSave) -> AnyView)? = nil

    public init(
        fetch: @escaping @MainActor (String, String) async throws -> ConfigurationSourcePayload,
        readFile: @escaping @MainActor (String, Data, [ClashMacImportResourceFile]) async throws -> ConfigurationSourcePayload,
        importOriginal: (@MainActor (ConfigurationSourcePayload) async throws -> Void)? = nil,
        readNodes: (@MainActor (String) async throws -> ConfigurationSourcePayload)? = nil
    ) {
        self.fetch = fetch
        self.readFile = readFile
        self.importOriginal = importOriginal
        self.readNodes = readNodes
    }

    public static var unavailable: ClashMacSourceImportActions {
        ClashMacSourceImportActions(
            fetch: { _, _ in throw ConfigurationLibraryError.unreadable },
            readFile: { _, _, _ in throw ConfigurationLibraryError.unreadable }
        )
    }
}

 
 
 
 
public struct ClashMacNewRuleSchemeActions {
    public var prefilledName: @MainActor () -> String
    public var create: @MainActor (String) async throws -> Void

    public init(prefilledName: @escaping @MainActor () -> String, create: @escaping @MainActor (String) async throws -> Void) {
        self.prefilledName = prefilledName
        self.create = create
    }
}

 
 
public struct ClashMacImportResourceFile: Equatable, Sendable {
    public let fileName: String
    public let data: Data
    public init(fileName: String, data: Data) { self.fileName = fileName; self.data = data }
}

 
 
public enum ClashMacSourceImportPurpose: Sendable {
    case nodes, rules
}

 
 
 
 
 
 
 
 
 
 
 
public struct ClashMacSourceImportSheet: View {
    public enum Tab: Int, CaseIterable, Identifiable {
        case link, file, nodes, manual
        public var id: Int { rawValue }
        var title: String {
            switch self {
            case .link: "URL"
            case .file: "File"
            case .nodes: "Node"
             
             
            case .manual: "Manual"
            }
        }
    }

    private let purpose: ClashMacSourceImportPurpose
    private let actions: ClashMacSourceImportActions
    private let accept: (ConfigurationSourcePayload) async throws -> Void
    private let close: () -> Void
     
    private let closeTitle: ClashDisplayText
    @Environment(\.locale) private var locale
    @State private var tab: Tab = .link
    @State private var url = ""
    @State private var label = ""
    @State private var fileName = ""
     
    @State private var suggestedLabel: String?
     
     
    @State private var text = ""
     
    @State private var largeFile: LargeFile?
    @State private var nodesText = ""
    @State private var choosingFile = false
    @State private var preview: ConfigurationSourcePayload?
    @State private var busy = false
    @State private var error: String?
     
     
     
     
    struct NodesOnlyOffer {
         
         
         
         
        enum Input {
            case link(url: String)
            case file(name: String, data: Data, resources: [ClashMacImportResourceFile])
            case pasted(text: String, resources: [ClashMacImportResourceFile])
        }
        let nodes: Int
        let input: Input
        let operation: (ConfigurationSourcePayload) async throws -> Void
    }
    @State private var nodesOnlyOffer: NodesOnlyOffer?

     
     
     
    static func offersNodesOnly(purpose: ClashMacSourceImportPurpose, tab: Tab) -> Bool {
        purpose == .nodes && (tab == .link || tab == .file)
    }

     
     
     
     
    static func readsAsPasted(purpose: ClashMacSourceImportPurpose, tab: Tab, fileName: String) -> Bool {
        purpose == .nodes && tab == .file && fileName.isEmpty
    }

     
     
     
    static func labelAfterPaste(_ label: String, suggested: String?) -> String {
        label == suggested ? "" : label
    }

     
     
     
    @MainActor
    static func readFileTab(purpose: ClashMacSourceImportPurpose, fileName: String, label: String, text: String,
                            bytes: Data? = nil, resources: [ClashMacImportResourceFile],
                            actions: ClashMacSourceImportActions) async throws -> ConfigurationSourcePayload {
        if readsAsPasted(purpose: purpose, tab: .file, fileName: fileName), let readPasted = actions.readPasted {
            return try await readPasted(label, text, resources, false)
        }
        let name = fileName.isEmpty ? "Configuration.yaml" : fileName
        return try await actions.readFile(label.isEmpty ? name : label, bytes ?? Data(text.utf8), resources)
    }

     
    static func fileTabInput(purpose: ClashMacSourceImportPurpose, fileName: String, text: String,
                             bytes: Data? = nil, resources: [ClashMacImportResourceFile],
                             actions: ClashMacSourceImportActions) -> NodesOnlyOffer.Input {
        if readsAsPasted(purpose: purpose, tab: .file, fileName: fileName), actions.readPasted != nil {
            return .pasted(text: text, resources: resources)
        }
        return .file(name: fileName.isEmpty ? "Configuration.yaml" : fileName, data: bytes ?? Data(text.utf8),
                     resources: resources)
    }

     
     
     
     
     
     
     
    nonisolated public static let textBytesAtMost = 4 * 1_048_576

     
     
     
    struct LargeFile: Equatable {
        let id = UUID()
        let bytes: Data
         
        let size: String

        init(bytes: Data) {
            self.bytes = bytes
            size = ByteCountFormatter.string(fromByteCount: Int64(bytes.count), countStyle: .file)
        }

        static func == (lhs: LargeFile, rhs: LargeFile) -> Bool { lhs.id == rhs.id }
    }

     
    enum PickedConfiguration {
        case text(String)
        case large(LargeFile)
    }

     
     
    nonisolated static func pickedConfiguration(_ bytes: Data, keepsBinaryRuleSet: Bool = false) throws -> PickedConfiguration {
        guard bytes.count <= textBytesAtMost else { return .large(LargeFile(bytes: bytes)) }
        guard let text = String(data: bytes, encoding: .utf8) else {
             
             
            if keepsBinaryRuleSet, ClashRuleSetSniff.ruleSet(in: bytes)?.format == "mrs" { return .large(LargeFile(bytes: bytes)) }
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return .text(text)
    }

     
    @MainActor
    static func readNodesOnly(_ input: NodesOnlyOffer.Input, label: String,
                              actions: ClashMacSourceImportActions) async throws -> ConfigurationSourcePayload {
        let payload: ConfigurationSourcePayload
        switch input {
        case let .link(url):
            guard let fetch = actions.fetchNodesOnly else { throw ConfigurationLibraryError.unreadable }
            payload = try await fetch(url, label)
        case let .file(name, data, resources):
            guard let read = actions.readFileNodesOnly else { throw ConfigurationLibraryError.unreadable }
            payload = try await read(label.isEmpty ? name : label, data, resources)
        case let .pasted(text, resources):
            guard let read = actions.readPasted else { throw ConfigurationLibraryError.unreadable }
            payload = try await read(label, text, resources, true)
        }
        return payload
    }
     
    @State private var schemeName: String?
     
     
    enum Field: Hashable { case url, fileName, schemeName }
    @FocusState private var focus: Field?
    @State private var resources: [ClashMacImportResourceFile] = []
    @State private var pendingTab: Tab?
    @State private var confirmsTabDiscard = false
     
    @StateObject private var hostedSave = ClashHostedSave()
    @State private var importingRuleSet = false
     
     
    @State private var ruleSetDraft = ClashMacRuleSetImportDraft()
    @State private var reviewsText = false

    public init(
        purpose: ClashMacSourceImportPurpose,
        actions: ClashMacSourceImportActions,
        initialTab: Tab = .link,
        closeTitle: ClashDisplayText = .copy("Cancel"),
        accept: @escaping (ConfigurationSourcePayload) async throws -> Void,
        close: @escaping () -> Void
    ) {
        self.purpose = purpose
        self.actions = actions
        _tab = State(initialValue: initialTab)
        self.closeTitle = closeTitle
        self.accept = accept
        self.close = close
    }

     
     
     
     
     
     
    static func firstField(for tab: Tab) -> Field? {
        switch tab {
        case .link: .url
        case .file: .fileName
        case .nodes: nil
        case .manual: .schemeName
        }
    }

     
     
    private func takeFirstField(_ tab: Tab) {
        DispatchQueue.main.async { MainActor.assumeIsolated { focus = Self.firstField(for: tab) } }
    }

    private var tabs: [Tab] {
        var result: [Tab] = [.link, .file]
        if purpose == .nodes, actions.readNodes != nil { result.append(.nodes) }
        if purpose == .rules, actions.newRuleScheme != nil { result.append(.manual) }
        return result
    }

    private var title: ClashDisplayText {
        purpose == .nodes ? .copy("Create Nodes") : .copy("Create Rules")
    }

    private var subtitle: ClashDisplayText {
        switch tab {
        case .link: purpose == .rules ? .copy("Profile URL or Rule Set Link") : .copy("Profile URL or Share Link")
        case .file: .copy("File")
        case .nodes: .copy("Custom Nodes")
        case .manual: .copy("New Rule Scheme")
        }
    }

    private var typedSchemeName: String { (schemeName ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

     
     
     
    private var canAdd: Bool {
        if tab == .manual { return !typedSchemeName.isEmpty && !busy }
        return canRead
    }

    private var canRead: Bool {
        switch tab {
        case .link: !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !busy
        case .file: (!text.isEmpty || largeFile != nil) && !busy
        case .nodes: !nodesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !busy
        case .manual: false
        }
    }

     
     
    private var offersOriginalImport: Bool {
        purpose == .nodes && actions.importOriginal != nil && (tab == .link || tab == .file)
    }

    public var body: some View {
        if importingRuleSet, let addRuleSet = actions.addRuleSet {
             
            ClashMacRuleSetImportForm(add: addRuleSet, back: { importingRuleSet = false }, done: close, initial: ruleSetDraft,
                                      readRuleSet: actions.ruleSetIn)
        } else {
            importBody
        }
    }

     
    private var tabIsDirty: Bool {
        switch tab {
        case .link: !url.isEmpty || !label.isEmpty
        case .file: !text.isEmpty || !fileName.isEmpty || !label.isEmpty
         
        case .nodes: actions.customNodesEditor != nil ? hostedSave.canSave : !nodesText.isEmpty
         
         
        case .manual: false
        }
    }

     
     
    private func requestTab(_ next: Tab) {
         
         
        guard next != tab, !busy, !hostedSave.isSaving else { return }
        if tabIsDirty {
            pendingTab = next
            confirmsTabDiscard = true
        } else {
            tab = next
        }
    }

    private func discardTabAndSwitch() {
        switch tab {
        case .link: url = ""; label = ""
        case .file: text = ""; largeFile = nil; fileName = ""; label = ""; suggestedLabel = nil; resources = []
        case .nodes: nodesText = ""
        case .manual: schemeName = nil
        }
        if let pendingTab { tab = pendingTab }
        pendingTab = nil
    }

    private var importBody: some View {
        ClashMacSheetFrame(
            title: title,
            subtitle: subtitle,
            width: 560, height: 540
        ) {
            VStack(spacing: 0) {
                Picker(selection: Binding(get: { tab }, set: { requestTab($0) })) {
                    ForEach(tabs) { item in
                        Text(clash: .copy(item.title)).tag(item)
                    }
                } label: {
                    Text(clash: title)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .padding(.top, 16)
                .accessibilityIdentifier("configuration-center.import.tabs")
                if tab == .nodes, let editor = actions.customNodesEditor {
                     
                     
                     
                    editor(accept, close, hostedSave)
                        .accessibilityIdentifier("configuration-center.import.nodes")
                         
                         
                        .onAppear { hostedSave.leave = close }
                } else {
                ClashMacSheetForm {
                    switch tab {
                    case .link: linkSection
                    case .file: fileSection
                    case .nodes: nodesSection
                    case .manual: manualSection
                    }
                    if purpose == .rules, actions.addRuleSet != nil, tab == .link || tab == .file {
                         
                        Section {
                             
                             
                            Button { ruleSetDraft = ClashMacRuleSetImportDraft(); importingRuleSet = true } label: { Text(clash: .opens("Import Rule Set", locale: locale)) }
                                .buttonStyle(ClashMacKeyboardButtonStyle()).buttonStyle(.bordered).tint(.primary)
                                .disabled(busy)
                                .accessibilityIdentifier("configuration-center.import.rule-set")
                        } footer: {
                            Text(clash: .copy("For MRS, Text or YAML rule sets."))
                        }
                    }
                    if let error {
                        Section {
                            Text(verbatim: error).foregroundStyle(.red)
                                .accessibilityIdentifier("configuration-center.import.error")
                             
                             
                            if let offer = nodesOnlyOffer {
                                Button { runNodesOnly(offer) } label: {
                                    Text(verbatim: String(format: ClashCopy.string("Import only its %d nodes", locale: locale), offer.nodes))
                                }
                                .disabled(busy)
                                .accessibilityIdentifier("configuration-center.import.nodes-only")
                            }
                        }
                    }
                }
                .accessibilityIdentifier("configuration-center.import")
                }
            }
        } leading: {
            if offersOriginalImport {
                Button {
                    run { payload in try await actions.importOriginal?(payload) }
                } label: {
                    Text(clash: .copy("Import Original Configuration"))
                }
                .disabled(busy)
                .accessibilityIdentifier("configuration-center.import.original")
            }
        } trailing: {
            if tab == .nodes, actions.customNodesEditor != nil {
                 
                 
                ClashMacSheetButtons(
                    closeTitle: closeTitle,
                    closeIdentifier: "configuration-center.import.cancel",
                    primaryTitle: .copy("Add"),
                    primaryIdentifier: "configuration-center.import.add",
                    primaryDisabled: !hostedSave.canSave || hostedSave.isSaving,
                    isBusy: hostedSave.isSaving,
                     
                     
                     
                    closeDisabled: hostedSave.isSaving,
                    onClose: { if let cancel = hostedSave.cancel { cancel() } else { close() } },
                    onPrimary: { hostedSave.save() }
                )
            } else {
                ClashMacSheetButtons(
                    closeTitle: closeTitle,
                    closeIdentifier: "configuration-center.import.cancel",
                    primaryTitle: .copy("Add"),
                    primaryIdentifier: "configuration-center.import.add",
                    primaryDisabled: !canAdd,
                    isBusy: busy,
                    onClose: close,
                    onPrimary: { if tab == .manual { createScheme() } else { run(accept) } }
                )
            }
        }
        .onChange(of: tab) { _ in preview = nil; error = nil; nodesOnlyOffer = nil }
        .onChange(of: tab) { next in takeFirstField(next) }
        .onAppear { takeFirstField(tab) }
         
         
         
         
        .onChange(of: url) { _ in preview = nil; nodesOnlyOffer = nil }
        .onChange(of: text) { _ in preview = nil; nodesOnlyOffer = nil }
         
        .onChange(of: largeFile) { _ in preview = nil; nodesOnlyOffer = nil }
        .onChange(of: fileName) { _ in preview = nil; nodesOnlyOffer = nil }
        .onChange(of: label) { _ in preview = nil }
        .alert(Text(clash: .copy("Discard Changes?")), isPresented: $confirmsTabDiscard) {
            Button(role: .destructive) { discardTabAndSwitch() } label: { Text(clash: .copy("Discard Changes")) }
                .accessibilityIdentifier("configuration-center.import.discard.confirm")
            Button(role: .cancel) { pendingTab = nil } label: { Text(clash: .copy("Keep Editing")) }
        } message: {
            Text(clash: .copy("Switching tabs discards what you have not saved."))
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: Self.fileTypes, allowsMultipleSelection: true) { result in
            switch result {
            case .success(let picked): readPickedFiles(picked)
            case .failure(let failure): error = ClashErrorCopy.message(failure, locale: locale)
            }
        }
    }

    private static var fileTypes: [UTType] {
        [.plainText, .text, UTType(filenameExtension: "yaml"), UTType(filenameExtension: "yml"),
         UTType(filenameExtension: "mrs"), UTType(filenameExtension: "txt")].compactMap { $0 }
    }

     

    private var linkSection: some View {
        Section {
            TextField(text: $url, prompt: Text(verbatim: "https://")) { Text(clash: .copy("URL")) }
                .disabled(busy)
                .accessibilityIdentifier("configuration-center.import.url")
                .focused($focus, equals: .url)
            TextField(text: $label, prompt: Text(clash: .copy("Name"))) { Text(clash: .copy("Name")) }
                .disabled(busy)
                .accessibilityIdentifier("configuration-center.import.name")
        }
    }

    private var fileSection: some View {
        Section {
            LabeledContent {
                Button { choosingFile = true } label: { Text(clash: .copy("Choose File")) }
                    .buttonStyle(.bordered).tint(.primary)
                    .disabled(busy)
                    .accessibilityIdentifier("configuration-center.import.choose-file")
            } label: {
                Text(clash: fileName.isEmpty ? .copy("File") : .verbatim(fileName))
                 
                 
                if let largeFile { Text(verbatim: largeFile.size) }
            }
            if !resources.isEmpty {
                LabeledContent {
                    Text(verbatim: resources.map(\.fileName).joined(separator: ", ")).lineLimit(2).truncationMode(.middle)
                } label: {
                    Text(clash: .copy("Files"))
                }
                .accessibilityIdentifier("configuration-center.import.resources")
            }
             
             
             
            LabeledContent {
                Button { pasteConfigurationText() } label: { Text(clash: .copy("Paste")) }
                    .buttonStyle(.bordered).tint(.primary)
                    .disabled(busy)
                    .accessibilityIdentifier("configuration-center.import.paste")
            } label: {
                Text(clash: .copy("Paste YAML text"))
            }
            if !text.isEmpty {
                 
                 
                Button { reviewsText.toggle() } label: {
                    HStack {
                        Text(clash: .format("Review all %@ lines", [String(lineCount)]))
                        Spacer()
                        ClashSymbolImage(symbol: reviewsText ? .chevronDown : .chevronForward).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("configuration-center.import.review")
                if reviewsText {
                    TextEditor(text: $text)
                        .font(.body.monospaced())
                        .frame(minHeight: 120)
                        .disabled(busy)
                        .accessibilityLabel(Text(clash: .copy("Paste YAML text")))
                        .accessibilityIdentifier("configuration-center.import.text")
                }
            }
            TextField(text: $label, prompt: Text(clash: .copy("Name"))) { Text(clash: .copy("Name")) }
                .disabled(busy)
                .accessibilityIdentifier("configuration-center.import.file-name")
                .focused($focus, equals: .fileName)
        } header: {
            Text(clash: .copy("File"))
        }
    }

    private var lineCount: Int {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
    }

    private func pasteConfigurationText() {
        guard let pasted = NSPasteboard.general.string(forType: .string), !pasted.isEmpty else { return }
        text = pasted
        largeFile = nil
         
         
        fileName = ""
        resources = []
        label = Self.labelAfterPaste(label, suggested: suggestedLabel)
        suggestedLabel = nil
        reviewsText = false
        error = nil
    }

     
     
    private var nodesSection: some View {
        Section {
            Text(clash: .copy("Custom Nodes")).foregroundStyle(.secondary)
        } header: {
            Text(clash: .copy("Custom Nodes"))
        }
    }

     
     
     
    private var manualSection: some View {
        Section {
            TextField(text: Binding(get: { schemeName ?? "" }, set: { schemeName = $0 })) { Text(clash: .copy("Name")) }
                .disabled(busy)
                .accessibilityIdentifier("configuration-center.import.manual.name")
                .focused($focus, equals: .schemeName)
                .onAppear {
                    guard schemeName == nil, let newRuleScheme = actions.newRuleScheme else { return }
                    schemeName = newRuleScheme.prefilledName()
                }
        } header: {
            Text(clash: .copy("Scheme Name"))
        }
    }

     

     
     
     
    private var currentInput: NodesOnlyOffer.Input? {
        switch tab {
        case .link:
            return .link(url: url.trimmingCharacters(in: .whitespacesAndNewlines))
        case .file:
            return Self.fileTabInput(purpose: purpose, fileName: fileName, text: text, bytes: largeFile?.bytes,
                                     resources: resources, actions: actions)
        case .nodes, .manual:
            return nil
        }
    }

    private func readPayload() async throws -> ConfigurationSourcePayload {
        switch tab {
        case .link:
            let fetch = purpose == .rules ? actions.fetchRules ?? actions.fetch : actions.fetch
            return try await fetch(url.trimmingCharacters(in: .whitespacesAndNewlines), label)
        case .file:
            return try await Self.readFileTab(purpose: purpose, fileName: fileName, label: label, text: text,
                                              bytes: largeFile?.bytes, resources: resources, actions: actions)
        case .nodes:
            guard let readNodes = actions.readNodes else { throw ConfigurationLibraryError.unreadable }
            return try await readNodes(nodesText)
        case .manual:
            throw ConfigurationLibraryError.unreadable
        }
    }

    private func run(_ operation: @escaping (ConfigurationSourcePayload) async throws -> Void) {
        guard canRead else { return }
        busy = true
        error = nil
        nodesOnlyOffer = nil
        let input = currentInput
        Task { @MainActor in
            defer { busy = false }
             
             
             
            if preview == nil, purpose == .rules, tab == .file, actions.addRuleSet != nil {
                let bytes = largeFile?.bytes ?? Data(text.utf8)
                let found: ClashRuleSetSniff.Found?
                if let read = actions.ruleSetIn { found = await read(bytes) }
                else { found = await Task.detached(priority: .userInitiated) { ClashRuleSetSniff.ruleSet(in: bytes) }.value }
                if let found, let draft = Self.ruleSetDraft(purpose: purpose, tab: tab, label: label, fileName: fileName,
                                                            bytes: bytes, found: found, actions: actions) {
                    openRuleSetImport(draft)
                    return
                }
            }
            do {
                let payload: ConfigurationSourcePayload
                if let preview { payload = preview } else {
                    do {
                        payload = try await readPayload()
                    } catch {
                         
                        let link = url.trimmingCharacters(in: .whitespacesAndNewlines)
                        if purpose == .rules, tab == .link, actions.addRuleSet != nil,
                           let read = await actions.ruleSetAtLink?(link, error) {
                            openRuleSetImport(Self.linkRuleSetDraft(read.found, link: read.link, label: label))
                            return
                        }
                        throw error
                    }
                }
                preview = payload
                try await operation(payload)
            } catch {
                self.error = ClashErrorCopy.message(error, locale: locale)
                if Self.offersNodesOnly(purpose: purpose, tab: tab), let input, let nodes = actions.refusedNodeCount?(error) {
                    nodesOnlyOffer = NodesOnlyOffer(nodes: nodes, input: input, operation: operation)
                }
            }
        }
    }

    private func openRuleSetImport(_ draft: ClashMacRuleSetImportDraft) {
        ruleSetDraft = draft
        importingRuleSet = true
    }

     
     
     
     
    static func ruleSetDraft(purpose: ClashMacSourceImportPurpose, tab: Tab, label: String, fileName: String,
                             bytes: Data, found: ClashRuleSetSniff.Found?,
                             actions: ClashMacSourceImportActions) -> ClashMacRuleSetImportDraft? {
        guard purpose == .rules, tab == .file, actions.addRuleSet != nil, let found else { return nil }
        var draft = ClashMacRuleSetImportDraft()
        draft.name = ClashRuleSetSniff.name(typed: label, fileName: fileName)
        draft.fileName = ClashRuleSetSniff.fileName(fileName, found: found)
        draft.fileData = bytes
        draft.format = found.format
         
        if let behavior = found.behavior { draft.behavior = behavior }
        return draft
    }

     
    static func linkRuleSetDraft(_ found: ClashRuleSetSniff.Found, link: String, label: String) -> ClashMacRuleSetImportDraft {
        var draft = ClashMacRuleSetImportDraft()
        draft.link = link
        let typed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.name = typed.isEmpty ? ClashRuleSetSniff.linkStem(link) : typed
        draft.format = found.format
        if let behavior = found.behavior { draft.behavior = behavior }
        return draft
    }

     
     
    private func runNodesOnly(_ offer: NodesOnlyOffer) {
        busy = true
        error = nil
        nodesOnlyOffer = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                let payload = try await Self.readNodesOnly(offer.input, label: label, actions: actions)
                preview = payload
                try await offer.operation(payload)
            } catch {
                self.error = ClashErrorCopy.message(error, locale: locale)
            }
        }
    }

     
     
    private func createScheme() {
        guard canAdd, let newRuleScheme = actions.newRuleScheme else { return }
        let name = typedSchemeName
        busy = true
        error = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                try await newRuleScheme.create(name)
                close()
            } catch {
                self.error = ClashErrorCopy.message(error, locale: locale)
            }
        }
    }

     
     
     
     
     
     
     
     
    private func readPickedFiles(_ picked: [URL]) {
        do {
            guard let read = try Self.readPicked(picked, fileBytes: actions.fileBytes,
                                                 keepsBinaryRuleSet: purpose == .rules && actions.addRuleSet != nil) else { return }
             
             
             
            text = read.text
            largeFile = read.largeFile
            resources = read.resources
            fileName = read.fileName
            if label.isEmpty {
                label = read.suggestedLabel
                suggestedLabel = label
            }
            error = nil
        } catch {
            self.error = ClashErrorCopy.message(error, locale: locale)
        }
    }

     
     
     
    struct PickedFiles: Equatable {
        var text = ""
        var largeFile: LargeFile?
        var resources: [ClashMacImportResourceFile] = []
        var fileName: String
        var suggestedLabel: String
    }

     
     
     
     
     
     
    nonisolated static func readPicked(_ picked: [URL], fileBytes: (URL) throws -> Data,
                                       keepsBinaryRuleSet: Bool = false) throws -> PickedFiles? {
        let configuration = picked.first { ["yaml", "yml"].contains($0.pathExtension.lowercased()) } ?? picked.first
        guard let configuration else { return nil }
        var read = PickedFiles(fileName: configuration.lastPathComponent,
                               suggestedLabel: configuration.deletingPathExtension().lastPathComponent)
        for url in picked {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if url == configuration {
                switch try pickedConfiguration(fileBytes(url), keepsBinaryRuleSet: keepsBinaryRuleSet) {
                case .text(let text): read.text = text
                case .large(let file): read.largeFile = file
                }
            } else {
                read.resources.append(ClashMacImportResourceFile(fileName: url.lastPathComponent, data: try fileBytes(url)))
            }
        }
        return read
    }
}
