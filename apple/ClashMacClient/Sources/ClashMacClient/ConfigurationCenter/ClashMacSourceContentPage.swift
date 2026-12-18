import ClashClientKit
import ClashClientUI
import SwiftUI

 
 
public struct ClashMacSourceNode: Identifiable, Sendable, Equatable {
    public let index: Int
    public let name: String
    public let type: String
    public let server: String?
    public let json: String
    public var id: Int { index }

    public init(index: Int, name: String, type: String, server: String?, json: String) {
        self.index = index; self.name = name; self.type = type; self.server = server; self.json = json
    }
}

 
 
 
 
 
 
 
public struct ClashMacSourceFieldChange: Equatable, Sendable {
    public var label: String?
    public var url: String?
    public var intervalHours: Int?

    public init(label: String? = nil, url: String? = nil, intervalHours: Int? = nil) {
        self.label = label; self.url = url; self.intervalHours = intervalHours
    }
}

 
 
public enum ClashMacSourceFieldSave: Equatable {
    case nothing
    case write(ClashMacSourceFieldChange)
    case refuse(ClashDisplayText)
}

 
 
 
 
 
enum ClashMacSourceFields {
     
    static let intervals = [1, 3, 6, 12, 24, 48, 72, 168]

     
     
     
     
     
    static func name(_ typed: String, of source: ConfigurationSourceRecord, locale: Locale) -> ClashMacSourceFieldSave {
        guard source.isRetainedSnapshot != true else { return .nothing }
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .nothing }
        return .write(.init(label: ClashConfigurationSourceCopy.nameToStore(trimmed, origin: source.origin, locale: locale)))
    }

     
     
     
     
    static func settings(url typedURL: String?, interval chosen: Int?, of source: ConfigurationSourceRecord,
                         locale: Locale) -> ClashMacSourceFieldSave {
        guard source.isRetainedSnapshot != true, case .subscription = source.origin else { return .nothing }
        guard typedURL != nil || chosen != nil else { return .nothing }
        let typed = typedURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let typed {
            let components = URLComponents(string: typed)
            guard components?.scheme != nil, !(components?.host?.isEmpty ?? true), components?.url != nil else {
                return .refuse(.copy("This isn’t a link that can be opened."))
            }
        }
        return .write(ClashMacSourceFieldChange(url: typed, intervalHours: chosen))
    }

     
     
     
    static func reads(name typed: String, as source: ConfigurationSourceRecord, locale: Locale) -> Bool {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == source.displayLabel(locale: locale)
    }

    static func reads(url typed: String, as source: ConfigurationSourceRecord) -> Bool {
        typed.trimmingCharacters(in: .whitespacesAndNewlines) == ConfigurationSourceSettingsDraft(source: source).url
    }

     
     
     
     
    static func leaving(name: String?, url: String?, interval: Int, of source: ConfigurationSourceRecord,
                        locale: Locale) -> [ClashMacSourceFieldSave] {
        var saves: [ClashMacSourceFieldSave] = []
        if let name { saves.append(Self.name(name, of: source, locale: locale)) }
        if let url { saves.append(settings(url: url, interval: nil, of: source, locale: locale)) }
        return saves.filter { $0 != .nothing }
    }
}

 
struct ClashMacSourceFieldEdits: Equatable {
    var name: String?
    var url: String?
    var interval: Int?

     
     
     
     
     
     
    func settled(to source: ConfigurationSourceRecord, locale: Locale) -> Self {
        var next = self
        if let name, !Self.isEmptied(name), ClashMacSourceFields.reads(name: name, as: source, locale: locale) { next.name = nil }
        if let url, ClashMacSourceFields.reads(url: url, as: source) { next.url = nil }
        if let interval, interval == ConfigurationSourceSettingsDraft(source: source).intervalHours { next.interval = nil }
        return next
    }

     
     
     
    func returningName(to source: ConfigurationSourceRecord, locale: Locale) -> Self {
        var next = settled(to: source, locale: locale)
        if let name, Self.isEmptied(name) { next.name = nil }
        return next
    }

    private static func isEmptied(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

     
     
     
     
     
     
     
    func writeEnded(pageCopy: ConfigurationSourceRecord, locale: Locale) -> Self {
        self
    }
}

 
 
 
public struct ClashMacSourceUse: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let how: ClashDisplayText

    public init(id: String, name: String, how: ClashDisplayText) {
        self.id = id; self.name = name; self.how = how
    }
}

 
 
public struct ClashMacSourceReaders: Equatable {
    public var uses: [ClashMacSourceUse]
    public var deletionNote: [ClashDisplayText]

    public init(uses: [ClashMacSourceUse] = [], deletionNote: [ClashDisplayText] = []) {
        self.uses = uses; self.deletionNote = deletionNote
    }
}

 
 
public struct ClashMacSourceContentActions {
    public var loadNodes: @MainActor () async throws -> [ClashMacSourceNode]
    public var openNode: @MainActor (ClashMacSourceNode) -> Void
     
    public var deleteNode: (@MainActor (ClashMacSourceNode) -> Void)?
    public var addNode: (@MainActor () -> Void)?
    public var update: @MainActor () -> Void
    public var delete: @MainActor () -> Void
    public var editSource: (@MainActor () -> Void)?
    public var editChain: (@MainActor () -> Void)?
     
    public var loadReaders: @MainActor () async throws -> ClashMacSourceReaders
     
     
    public var copyLink: (@MainActor () -> Void)?
     
    public var details: ClashMacSourcePaneActions

    public init(
        loadNodes: @escaping @MainActor () async throws -> [ClashMacSourceNode],
        openNode: @escaping @MainActor (ClashMacSourceNode) -> Void,
        deleteNode: (@MainActor (ClashMacSourceNode) -> Void)? = nil,
        addNode: (@MainActor () -> Void)? = nil,
        update: @escaping @MainActor () -> Void,
        delete: @escaping @MainActor () -> Void,
        editSource: (@MainActor () -> Void)? = nil,
        editChain: (@MainActor () -> Void)? = nil,
        loadReaders: @escaping @MainActor () async throws -> ClashMacSourceReaders = { ClashMacSourceReaders() },
        copyLink: (@MainActor () -> Void)? = nil,
        details: ClashMacSourcePaneActions
    ) {
        self.loadNodes = loadNodes; self.openNode = openNode; self.deleteNode = deleteNode; self.addNode = addNode
        self.update = update; self.delete = delete; self.editSource = editSource; self.editChain = editChain
        self.loadReaders = loadReaders; self.copyLink = copyLink
        self.details = details
    }

    public static var unavailable: Self {
        Self(loadNodes: { [] }, openNode: { _ in }, update: {}, delete: {}, details: .unavailable)
    }
}

 
 
 
 
 
 
 
 
public struct ClashMacSourceContentPage: View {
    private let source: ConfigurationSourceRecord
    private let isUpdating: Bool
    private let collections: [ConfigurationCollectionEntry]
    private let collectionPage: (ConfigurationCollectionEntry) -> AnyView
     
    private let configurationPage: (String) -> AnyView
     
    private let libraryGeneration: UInt64
    private let actions: ClashMacSourceContentActions
     
     
    public var updateError: String?
     
     
     
    public var updateIssue: String?
    @State private var nodes: [ClashMacSourceNode]?
    @State private var loadError: String?
    @State private var filter = ""
    @State private var readers = ClashMacSourceReaders()
     
     
     
    @State private var name: String?
    @State private var typedURL: String?
    @State private var chosenInterval: Int?
     
    @State private var fieldError: String?
     
    @State private var nodeSelection = Set<ClashMacSourceNode.ID>()
     
     
     
     
    @State private var showsAll = false
    static let firstPage = 50
    @Environment(\.locale) private var locale
    @Environment(\.configurationFieldCopy) private var copy
     
    @Environment(\.clashFeedback) private var feedback

    public init(
        source: ConfigurationSourceRecord, isUpdating: Bool,
        collections: [ConfigurationCollectionEntry] = [],
        collectionPage: @escaping (ConfigurationCollectionEntry) -> AnyView = { _ in AnyView(EmptyView()) },
        configurationPage: @escaping (String) -> AnyView = { _ in AnyView(EmptyView()) },
        libraryGeneration: UInt64 = 0,
        actions: ClashMacSourceContentActions
    ) {
        self.source = source; self.isUpdating = isUpdating
        self.collections = collections; self.collectionPage = collectionPage
        self.configurationPage = configurationPage; self.libraryGeneration = libraryGeneration
        self.actions = actions
    }

    private var isRetained: Bool { source.isRetainedSnapshot == true }
    private var isSubscription: Bool {
        if isRetained { return false }
        if case .subscription = source.origin { return true }
        return false
    }
    private var isChain: Bool { source.nodeChain != nil }
     
    private var isBundled: Bool {
        if case .bundled = source.origin { return true }
        return false
    }

     
     
    static func detail(of node: ClashMacSourceNode, typeNames: [String: String]) -> String {
        [typeNames[node.type.lowercased()] ?? node.type, node.server].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var shownNodes: [ClashMacSourceNode] {
        guard let nodes else { return [] }
        let needle = filter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return nodes }
        return nodes.filter {
            $0.name.lowercased().contains(needle) || $0.type.lowercased().contains(needle) || ($0.server?.lowercased().contains(needle) ?? false)
        }
    }

    public var body: some View {
         
         
         
         
        List(selection: $nodeSelection) {
            header
            usageSection
            linkSection
            if let chain = source.nodeChain {
                 
                 
                Section {
                    Text(clash: .copy("This Device"))
                    chainHop(.copy("Entry Node"), node: chain.entry.nodeName)
                    chainHop(.copy("Exit Node"), node: chain.exit.nodeName)
                    Text(clash: .copy("Destination Website"))
                } header: {
                    Text(clash: .copy("Connection Order"))
                }
            } else {
                nodesSection
                if !collections.isEmpty { collectionsSection }
            }
            usesSection
            identitySection
            deletionSection
        }
        .listStyle(.inset)
         
        .contextMenu(forSelectionType: ClashMacSourceNode.ID.self) { ids in
            if actions.deleteNode != nil, ids.count == 1, let id = ids.first, let node = nodes?.first(where: { $0.id == id }) {
                 
                Button(role: .destructive) { actions.deleteNode?(node) } label: { Text(clash: .copy("Delete Node")) }
            }
        }
         
         
        .clashListRetainsRowSelection()
        .accessibilityIdentifier("configuration-center.source")
         
         
         
        .clashProductModalSearchable(text: $filter, prompt: Text(clash: .copy("Search Nodes")))
        .task(id: source.version) { await load() }
        .task(id: "\(source.version)|\(libraryGeneration)") { await loadReaders() }
         
         
         
        .onChange(of: source) { _ in settleFields() }
        .onDisappear { leave() }
    }

    private func chainHop(_ title: ClashDisplayText, node: String) -> some View {
        LabeledContent {
            Text(verbatim: node).lineLimit(1).truncationMode(.middle)
        } label: {
            Label { Text(clash: title) } icon: { ClashSymbolImage(symbol: .arrowDown) }
        }
    }

     
     
     
    private var header: some View {
        Section {
            LabeledContent {
                HStack(spacing: ClashTheme.Spacing.compact) {
                    if isUpdating { ProgressView().controlSize(.small) }
                    if isSubscription {
                        Button { actions.update() } label: { Text(clash: .copy("Update Source")) }
                            .disabled(isUpdating)
                            .accessibilityIdentifier("configuration-center.source.update")
                    }
                    if let editChain = actions.editChain {
                        Button { editChain() } label: { Text(clash: .copy("Edit")) }
                            .accessibilityIdentifier("configuration-center.source.edit-chain")
                    }
                    Menu {
                         
                        if let editSource = actions.editSource, !isRetained, !isChain {
                            Button { editSource() } label: { Text(clash: .copy("Edit Nodes Source")) }
                        }
                        if !isRetained && !isBundled {
                            Divider()
                             
                             
                             
                             
                             
                            Button(role: .destructive) { actions.delete() } label: {
                                Text(clash: isChain ? .copy("Delete Proxy Chain") : .copy("Delete"))
                            }
                            .accessibilityIdentifier("configuration-center.source.delete")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .fixedSize()
                    .accessibilityIdentifier("configuration-center.source.more")
                }
            } label: {
                 
                Text(clash: isChain ? .copy("Proxy Chain") : isRetained ? .copy("Saved Copy") : .count(source.nodeCount, one: "%@ node", other: "%@ nodes"))
                Text(verbatim: Self.dateFormatters.formatter(for: locale).string(from: source.updatedAt))
            }
            if isRetained {
                 
                Text(clash: .copy("This is a saved copy. It no longer updates."))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("configuration-center.source.retained")
            }
            if let updateError {
                Text(verbatim: updateError)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("configuration-center.source.update-error")
            }
            if let updateIssue {
                Text(verbatim: updateIssue)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("configuration-center.source.update-issue")
            }
            if let fieldError {
                Text(verbatim: fieldError)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("configuration-center.source.error")
            }
        }
    }

     

    private var draft: ConfigurationSourceSettingsDraft { ConfigurationSourceSettingsDraft(source: source) }
    private var url: String { typedURL ?? draft.url }
    private var interval: Int { chosenInterval ?? draft.intervalHours }
    private var nameField: Binding<String> {
        Binding(get: { name ?? source.displayLabel(locale: locale) }, set: { name = $0 })
    }

     
    @ViewBuilder
    private var usageSection: some View {
        if let usage = source.subscriptionUsage {
            Section {
                LabeledContent { Text(clash: ClashMacSubscriptionUsageCopy.traffic(usage)) } label: { Text(clash: .copy("Traffic")) }
                if let expiry = ClashMacSubscriptionUsageCopy.expiry(usage, locale: locale) {
                    Text(clash: expiry).foregroundStyle(.secondary)
                }
            } header: {
                Text(clash: .copy("Data Usage"))
            }
        }
    }

     
     
    @ViewBuilder
    private var linkSection: some View {
        if isSubscription {
            Section {
                TextField(text: Binding(get: { url }, set: { typedURL = $0 })) { Text(clash: .copy("Profile URL")) }
                    .onSubmit { commit(ClashMacSourceFields.settings(url: typedURL, interval: chosenInterval, of: source, locale: locale)) }
                    .accessibilityIdentifier("configuration-center.source.url")
                Picker(selection: Binding(get: { interval }, set: { hours in
                    chosenInterval = hours
                    commit(ClashMacSourceFields.settings(url: typedURL, interval: hours, of: source, locale: locale))
                })) {
                    Text(clash: .copy("Manually")).tag(0)
                    ForEach(ClashMacSourceFields.intervals, id: \.self) { hours in
                        Text(clash: .format("Every %@ hours", [String(hours)])).tag(hours)
                    }
                    if interval != 0, !ClashMacSourceFields.intervals.contains(interval) {
                        Text(clash: .format("Every %@ hours", [String(interval)])).tag(interval)
                    }
                } label: {
                    Text(clash: .copy("Update Interval"))
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("configuration-center.source.interval")
            } header: {
                Text(clash: .copy("Profile URL"))
            } footer: {
                Text(clash: .copy("After an update, nodes you changed go back to how they were."))
            }
        }
    }

     
    private var identitySection: some View {
        Section {
             
             
             
            LabeledContent {
                TextField(text: nameField) { Text(clash: .copy("Name")) }
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .onSubmit { returnName() }
                    .disabled(isRetained)
                    .accessibilityIdentifier("configuration-center.source.name")
            } label: {
                Text(clash: .copy("Name"))
            }
            switch source.origin {
            case .file(let fileName), .bundled(let fileName):
                if fileName != source.label {
                    LabeledContent { Text(verbatim: fileName) } label: { Text(clash: .copy("Source")) }
                }
            case .customNodes:
                LabeledContent { Text(clash: .copy("Custom Nodes")) } label: { Text(clash: .copy("Source")) }
            default:
                EmptyView()
            }
            if isSubscription, let copyLink = actions.copyLink {
                Button { copyLink() } label: { Text(clash: .copy("Copy Profile URL")) }
                    .accessibilityIdentifier("configuration-center.source.copy-link")
            }
        }
    }

     
     
    private func commit(_ save: ClashMacSourceFieldSave) {
        switch save {
        case .nothing:
            fieldError = nil
            settleFields()
        case .refuse(let sentence): fieldError = ClashCopy.string(for: sentence, locale: locale)
        case .write(let change):
            fieldError = nil
            Task { @MainActor in
                if let refusal = await actions.details.save(change) { fieldError = refusal } else {
                    take(edits.writeEnded(pageCopy: source, locale: locale))
                }
            }
        }
    }

     
     
     
     
    private func returnName() {
        let save = ClashMacSourceFields.name(nameField.wrappedValue, of: source, locale: locale)
        if save == .nothing { take(edits.returningName(to: source, locale: locale)) }
        commit(save)
    }

     
     
    private func settleFields() {
        take(edits.settled(to: source, locale: locale))
    }

     
    private var edits: ClashMacSourceFieldEdits {
        ClashMacSourceFieldEdits(name: name, url: typedURL, interval: chosenInterval)
    }

    private func take(_ next: ClashMacSourceFieldEdits) {
        if name != next.name { name = next.name }
        if typedURL != next.url { typedURL = next.url }
        if chosenInterval != next.interval { chosenInterval = next.interval }
    }

     
     
     
     
     
     
    private func leave() {
        let feedback = feedback, save = actions.details.save, locale = locale
        let operation = "source.fields." + source.id
        for leaving in ClashMacSourceFields.leaving(name: name.map { _ in nameField.wrappedValue }, url: typedURL.map { _ in url },
                                                    interval: interval, of: source, locale: locale) {
            switch leaving {
            case .nothing:
                break
            case .refuse(let sentence):
                feedback?.sayWithoutCoveringAnUndo(ClashMacFeedbackSentences.couldNotSave(reason: ClashCopy.string(for: sentence, locale: locale),
                                                                                          id: "source.fields"), operation: operation)
            case .write(let change):
                Task { @MainActor in
                    if let refusal = await save(change) {
                        feedback?.sayWithoutCoveringAnUndo(ClashMacFeedbackSentences.couldNotSave(reason: refusal, id: "source.fields"),
                                                           operation: operation)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var nodesSection: some View {
        let shown = shownNodes
        let typeNames = ClashMacValueWords.valueNames(path: "proxies[*].type", copy: copy, locale: locale)
        Section {
            if let loadError {
                Text(verbatim: loadError).foregroundStyle(.red)
                    .accessibilityIdentifier("configuration-center.source.error")
            } else if nodes == nil {
                ProgressView().controlSize(.small)
            } else if shown.isEmpty {
                Text(clash: .copy("None")).foregroundStyle(.secondary)
            } else {
                 
                 
                 
                 
                 
                 
                ForEach(showsAll ? shown : Array(shown.prefix(Self.firstPage))) { node in
                    Button { actions.openNode(node) } label: {
                        VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                            Text(verbatim: node.name).lineLimit(1)
                            Text(verbatim: Self.detail(of: node, typeNames: typeNames))
                                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("configuration-center.source.node.\(node.index)")
                }
                if !showsAll, shown.count > Self.firstPage {
                    Button { showsAll = true } label: { Text(clash: .format("Show all %@ nodes", [String(shown.count)])) }
                        .accessibilityIdentifier("configuration-center.source.show-all")
                }
            }
            if let addNode = actions.addNode {
                Button { addNode() } label: {
                    Label { Text(clash: .opens("Add Custom Node", locale: locale)) } icon: { Image(systemName: "plus") }
                }
                .accessibilityIdentifier("configuration-center.source.add-node")
            }
        } header: {
            Text(clash: .copy("Nodes"))
        }
    }

     
    private var collectionsSection: some View {
        Section {
            ForEach(collections) { entry in
                ClashRoutedViewLink {
                    collectionPage(entry)
                } label: {
                    LabeledContent {
                         
                        Text(clash: entry.memberCount.map { .format("%@ nodes", [String($0)]) }
                             ?? .verbatim(ClashMacValueWords.valueName(entry.collection.type, path: "proxy-providers.*.type", copy: copy, locale: locale)))
                    } label: {
                        Text(verbatim: entry.collection.name)
                    }
                }
                .accessibilityIdentifier("configuration-center.source.collection.\(entry.collection.name)")
            }
        } header: {
            Text(clash: .format("Node Sets (%@)", [String(collections.count)]))
        }
    }

     
     
    private var usesSection: some View {
        Section {
            if readers.uses.isEmpty {
                Text(clash: .copy("No configuration uses it")).foregroundStyle(.secondary)
            } else {
                ForEach(readers.uses) { use in
                    ClashRoutedViewLink {
                        configurationPage(use.id)
                    } label: {
                        LabeledContent { Text(clash: use.how) } label: { Text(verbatim: use.name).lineLimit(1) }
                    }
                    .accessibilityIdentifier("configuration-center.source.used-by.\(use.id)")
                }
            }
        } header: {
            Text(clash: .copy("Configurations Using It"))
        }
    }

     
     
     
    @ViewBuilder
    private var deletionSection: some View {
        if !isRetained && !isBundled {
            Section {
                Button(role: .destructive) { actions.delete() } label: {
                     
                    Text(clash: .copy(isChain ? "Delete Proxy Chain" : "Delete Node Source")).clashMacDestructiveLabel()
                }
                .accessibilityIdentifier("configuration-center.source.foot-delete")
            } footer: {
                if !readers.deletionNote.isEmpty {
                    VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                        ForEach(Array(readers.deletionNote.enumerated()), id: \.offset) { _, line in Text(clash: line) }
                    }
                    .accessibilityIdentifier("configuration-center.source.delete-note")
                }
            }
        } else if isBundled {
            Section {
                Text(clash: .copy("Built-in node sources can’t be deleted.")).foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        loadError = nil
        do { nodes = try await actions.loadNodes() } catch { loadError = ClashErrorCopy.message(error, locale: locale) }
    }

    private func loadReaders() async {
         
        if let read = try? await actions.loadReaders() { readers = read }
    }

    private static let dateFormatters = ClashMacDateFormatterCache(dateStyle: .medium, timeStyle: .short)
}
