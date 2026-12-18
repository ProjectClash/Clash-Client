import ClashClientKit
import ClashClientUI
import SwiftUI
import UniformTypeIdentifiers

 
 
struct ProfileQuickAddState: Equatable {
    enum Notice: Equatable {
        case nodeBelongsInCustomNodes
    }
    enum Phase: Equatable {
        case idle
        case busy(host: String)
         
         
         
        case busyNodes
        case failed(String)
        case notice(Notice)
    }

    var text = "" {
         
         
         
        didSet { if text != unwrappedRules?.address { unwrappedRules = nil } }
    }
    var phase: Phase = .idle
     
     
    private(set) var pending: ProfileQuickAddInput?
     
     
     
     
     
    struct UnwrappedRules: Equatable {
        let address: String
        let rules: InstallLinkRuleScheme
    }
    private(set) var unwrappedRules: UnwrappedRules?
     
     
     
     
    struct NodesOnly: Equatable {
        let input: ProfileQuickAddInput
        let nodes: Int
    }
    private(set) var nodesOnly: NodesOnly?
     
     
     
     
    private(set) var failure: ConfigurationFailure?
#if os(iOS)
     
     
     
    private(set) var addedALink = false
#endif

     
     
     
    func failureText(locale: Locale) -> String? {
        guard let failure else { return nil }
#if os(iOS)
        if addedALink { return LinkAddFailureText.text(for: failure, locale: locale) }
#endif
        return ProfileSwitchFailureText.cardText(for: failure, locale: locale)
    }

    var isBusy: Bool {
        switch phase {
        case .busy, .busyNodes: return true
        case .idle, .failed, .notice: return false
        }
    }

    var canSubmit: Bool {
        !isBusy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

     
     
    mutating func accept(_ input: ProfileQuickAddInput) {
        switch input {
        case .nothing:
            phase = .idle
        case .nodeShareLink:
            phase = .notice(.nodeBelongsInCustomNodes)
        case .link(let url, let rules):
             
             
            let kept = unwrappedRules.flatMap { $0.address == url && text == url ? $0.rules : nil }
            text = url
            if let named = rules ?? kept {
                unwrappedRules = UnwrappedRules(address: url, rules: named)
                pending = .link(url, rules: named)
            } else {
                pending = input
            }
        case .document, .nodes:
            unwrappedRules = nil
            pending = input
        }
    }

    mutating func begin(_ input: ProfileQuickAddInput) {
        pending = nil
        nodesOnly = nil
        failure = nil
#if os(iOS)
        addedALink = false
#endif
        switch input {
        case .link(let url, _):
            text = url
            phase = .busy(host: URL(string: url)?.host ?? url)
        case let .document(fileName, _, _):
            phase = .busy(host: fileName)
        case .nodes:
            phase = .busyNodes
        case .nodeShareLink, .nothing:
            phase = .idle
        }
    }

     
     
    mutating func succeed(notice: Notice? = nil) {
        phase = notice.map { .notice($0) } ?? .idle
        text = ""
        nodesOnly = nil
        failure = nil
#if os(iOS)
        addedALink = false
#endif
    }

     
    mutating func fail(_ message: String, failure classified: ConfigurationFailure? = nil, nodesOnly offer: NodesOnly? = nil) {
        phase = .failed(message)
        failure = classified
        nodesOnly = offer
#if os(iOS)
        addedALink = false
#endif
    }

     
     
    mutating func settle() {
        phase = .idle
        nodesOnly = nil
        failure = nil
#if os(iOS)
        addedALink = false
#endif
    }

#if os(iOS)
     
     
    mutating func failedAddingALink() {
        addedALink = true
    }
#endif
}

 
 
 
 
 
 
 
@MainActor
final class ProfileQuickAddController: ObservableObject {
     
     
     
     
     
    enum Target { case profile, source, rules, scripts }

    let target: Target
    @Published var state = ProfileQuickAddState()
    @Published var showsImporter = false
    @Published var showsQRCapture = false {
        didSet {
             
             
            if showsQRCapture, !oldValue { hasDeliveredScan = false }
        }
    }
    @Published var showsQRPhotoPicker = false
     
     
    @Published var showsLinkEntry = false
     
     
    var onFirstProfileCreated: (() -> Void)?
     
    var onSourceAdded: ((ConfigurationLibrarySnapshot) -> Void)?
     
     
    var onNodeSourceAdded: ((AddedNodeSource) -> Void)?
     
     
     
    var onRulesAdded: ((ConfigurationLibrarySnapshot, ProfileQuickAddInput) -> Void)?
     
    var onScriptAdded: ((ConfigScript) -> Void)?
     
     
     
    private var pendingScan: Result<String, Error>?
     
     
    private var hasDeliveredScan = false
    private let model: ProfilesViewModel

    init(model: ProfilesViewModel, target: Target) {
        self.model = model
        self.target = target
    }

     
     
     
     
     
    var importContentTypes: [UTType] {
        switch target {
         
         
         
         
         
         
        case .profile, .source, .rules: [.yaml, .plainText, .text]
        case .scripts: [.javaScript, .plainText, .text]
        }
    }

    var headerKey: String {
        switch target {
        case .profile: "Add Profile"
        case .source: "Add Nodes"
        case .rules: "Add Rules"
         
         
        case .scripts: "Add Script"
        }
    }

    func submitTyped() {
        guard state.canSubmit else { return }
        state.accept(classify(state.text))
        runPending()
    }

    func acceptPasted(_ raw: String) {
        state.accept(classify(raw))
        runPending()
    }

    func acceptScanned(_ code: String) {
        state.accept(classify(code))
        runPending()
    }

     
     
    func classify(_ raw: String) -> ProfileQuickAddInput {
        Self.classify(raw, for: target)
    }

    nonisolated static func classify(_ raw: String, for target: Target) -> ProfileQuickAddInput {
         
         
         
        if target == .source, case .nodeShareLinks(let links) = PastedContentClassifier.classify(raw) {
            return .nodes(links.joined(separator: "\n"))
        }
        return ProfileQuickAddInput.classify(raw)
    }

     
    func holdScan(_ result: Result<String, Error>) {
         
         
         
         
         
        guard !hasDeliveredScan else { return }
        hasDeliveredScan = true
        pendingScan = result
        showsQRCapture = false
        showsQRPhotoPicker = false
#if os(macOS)
         
         
         
         
         
         
         
        deliverPendingScan()
#endif
    }

     
    func deliverPendingScan() {
        guard let result = pendingScan else { return }
        pendingScan = nil
        switch result {
        case .success(let code): acceptScanned(code)
        case .failure(let error): state.fail(error.localizedDescription)
        }
    }

    func importFile(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            guard let url = AddProfileDraft.configurationFile(among: urls) else {
                throw ProfileInstallLinkError.unsupportedFile
            }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
             
             
            let data = try ImportedFileBytes.readForImport(url)
            guard !data.isEmpty else { throw ProfileInstallLinkError.unreadableFile }
            state.accept(.document(fileName: url.lastPathComponent, data: data))
            runPending()
        } catch {
            state.fail(error.localizedDescription)
        }
    }

     
     
     
    nonisolated static func nodesOnly(for error: Error, input: ProfileQuickAddInput, target: Target) -> ProfileQuickAddState.NodesOnly? {
        switch target {
        case .profile, .source: break
        case .rules, .scripts: return nil
        }
        return AddProfileDraft.refusedNodeCount(for: error).map { .init(input: input, nodes: $0) }
    }

#if os(iOS)
     
     
     
    nonisolated static func addsALink(_ input: ProfileQuickAddInput, target: Target) -> Bool {
        guard case .link = input else { return false }
        switch target {
        case .profile, .source, .rules: return true
        case .scripts: return false
        }
    }
#endif

     
    func importNodesOnly() {
        guard let offer = state.nodesOnly else { return }
        state.accept(offer.input)
        runPending(nodesOnly: true)
    }

     
     
     
    func settle() {
        if !state.isBusy { state.settle() }
    }

     
    private func runPending(nodesOnly: Bool = false) {
        guard let input = state.pending else { return }
        state.begin(input)
        Task { @MainActor in
            do {
                switch target {
                case .profile:
                     
                     
                     
                    let outcome = try await model.quickCreate(input, nodesOnly: nodesOnly)
                    state.succeed()
                    showsLinkEntry = false
                     
                    if outcome.isFirstUserProfile { onFirstProfileCreated?() }
                case .source:
                    let added = try await model.quickAddNodeSource(input, nodesOnly: nodesOnly)
                    state.succeed()
                    onSourceAdded?(added.library)
                    onNodeSourceAdded?(added)
                case .rules:
                    let snapshot = try await model.quickAddRules(input)
                    state.succeed()
                    onSourceAdded?(snapshot)
                    onRulesAdded?(snapshot, input)
                case .scripts:
                     
                     
                     
                     
                     
                    let script = try await ScriptQuickAdd.add(input)
                    state.succeed()
                    onScriptAdded?(script)
                }
            } catch let kept as ConfigurationRulesKeptByConfiguration {
                 
                 
                 
                state.fail(kept.localizedDescription)
            } catch {
                let classified = ConfigurationFailureClassifier.classify(
                    error, context: .localImport, preservesLastKnownGood: false
                )
                state.fail(
                    classified?.localizedDescription ?? error.localizedDescription,
                    failure: classified,
                    nodesOnly: Self.nodesOnly(for: error, input: input, target: target)
                )
#if os(iOS)
                if Self.addsALink(input, target: target) { state.failedAddingALink() }
#endif
            }
        }
    }
}

 
 
 
 
 
 
 
 
 
 
 
struct ProfileQuickAddIdentifiers {
    let linkIdentifier: String
    let scanIdentifier: String
    let fileIdentifier: String
    let manualIdentifier: String
    let statusIdentifier: String
}

struct ProfileQuickAddCard: View {
    @ObservedObject var controller: ProfileQuickAddController
    let identifiers: ProfileQuickAddIdentifiers
     
    var onFirstProfileCreated: (() -> Void)? = nil
     
    var manual: (() -> Void)? = nil
     
     
    var showsScan = true
     
     
     
    var header: String? = nil
     
     
     
    var footer: ClashDisplayText? = nil
     
     
    var manualKey: String? = nil
     
     
     
    var footerView: AnyView? = nil
     
     
    var moreRows: AnyView? = nil

    var body: some View {
        Group {
            if let footer {
                Section {
                    fields
                } header: {
                    heading
                } footer: {
                    Text(clash: footer)
                }
            } else if let footerView {
                Section {
                    fields
                } header: {
                    heading
                } footer: {
                    footerView
                }
            } else {
                Section {
                    fields
                } header: {
                    heading
                }
            }
        }
        .onAppear {
            controller.onFirstProfileCreated = onFirstProfileCreated
        }
    }

    @ViewBuilder
    private var fields: some View {
        ProfileQuickAddLinkRow(controller: controller, identifier: identifiers.linkIdentifier)
        ProfileQuickAddStatusRows(controller: controller, identifier: identifiers.statusIdentifier)
        actionRows
        if let moreRows { moreRows }
    }

     
     
    private var heading: some View {
        ClashConfigurationLibraryHeader(title: .copy(header ?? controller.headerKey))
    }

     
     
     
     
     
     
     
     
    @ViewBuilder
    private var actionRows: some View {
        if showsScan {
            Button {
                controller.showsQRCapture = true
            } label: {
                Label(ClashCopy.key("Scan QR Code"), systemImage: ClashSymbol.qrcodeViewfinder.name)
            }
            .disabled(controller.state.isBusy)
            .accessibilityIdentifier(identifiers.scanIdentifier)
        }
        Button {
            controller.showsImporter = true
        } label: {
            Label(ClashCopy.key("Import File"), systemImage: ClashSymbol.arrowUpDocument.name)
        }
        .disabled(controller.state.isBusy)
        .accessibilityIdentifier(identifiers.fileIdentifier)
        if let manual {
            Button(action: manual) {
                 
                 
                 
                 
                Label(ClashCopy.key(manualKey ?? (controller.target == .scripts ? "New Script"
                                    : controller.target == .rules ? "quick-add.new.rules" : "quick-add.new.node")),
                      systemImage: ClashSymbol.docBadgePlus.name)
            }
            .disabled(controller.state.isBusy)
            .accessibilityIdentifier(identifiers.manualIdentifier)
        }
    }
}

 
struct ProfileQuickAddLinkRow: View {
    @ObservedObject var controller: ProfileQuickAddController
    let identifier: String

    var body: some View {
         
         
        HStack(spacing: ClashTheme.Spacing.standard) {
            field
            ClashPasteControl(style: .square) { pasted in
                controller.acceptPasted(pasted)
            }
            .disabled(controller.state.isBusy)
        }
    }

     
     
     
    private var field: some View {
        TextField("", text: $controller.state.text, prompt: Text(verbatim: "https://example.com/config.yaml"))
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit { controller.submitTyped() }
            .disabled(controller.state.isBusy)
            .accessibilityIdentifier(identifier)
    }
}

 
 
struct ProfileQuickAddStatusRows: View {
    @ObservedObject var controller: ProfileQuickAddController
    let identifier: String
    @Environment(\.locale) private var locale

    private func busyRow(_ host: String) -> some View {
        HStack(spacing: ClashTheme.Spacing.compact) {
            ProgressView().controlSize(.small)
            Text(clash: .format("Downloading %@…", [host]))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier(identifier)
    }

    var body: some View {
        switch controller.state.phase {
        case .idle:
            EmptyView()
        case .busy(let host):
            busyRow(host)
        case .busyNodes:
            busyRow(ConfigurationSourceRecord.displayLabel(ConfigurationBuiltins.customNodesName, origin: .customNodes, locale: locale))
        case .failed(let message):
            ClashStatusMessage(
                text: .verbatim(controller.state.failureText(locale: locale) ?? message),
                kind: .error
            )
                .accessibilityIdentifier(identifier)
            if let offer = controller.state.nodesOnly {
                Button(AddProfileView.nodesOnlyOfferTitle(nodes: offer.nodes, locale: locale)) {
                    controller.importNodesOnly()
                }
                .accessibilityIdentifier("quick-add.import.nodesOnly")
            }
        case .notice(.nodeBelongsInCustomNodes):
            ClashStatusMessage(
                text: .copy("That’s a node link. Add it in Custom Nodes."),
                kind: .warning
            )
            .accessibilityIdentifier(identifier)
        }
    }
}

#if os(iOS)
 
 
 
 
 
 
struct ProfileAddMenu: View {
    @ObservedObject var controller: ProfileQuickAddController
     
    let isHeld: Bool
    let buildFromNodes: () -> Void

    var body: some View {
        Menu {
            Button { controller.showsLinkEntry = true } label: {
                Label(ClashCopy.key("Paste Link"), systemImage: ClashSymbol.link.name)
            }
            .accessibilityIdentifier("profile-center.add.link")
            Button { controller.showsQRCapture = true } label: {
                Label(ClashCopy.key("Scan QR Code"), systemImage: ClashSymbol.qrcodeViewfinder.name)
            }
            .accessibilityIdentifier("profile-center.add.scan")
            Button { controller.showsImporter = true } label: {
                Label(ClashCopy.key("Import File"), systemImage: ClashSymbol.arrowUpDocument.name)
            }
            .accessibilityIdentifier("profile-center.add.file")
            Button(action: buildFromNodes) {
                Label(ClashCopy.key("Use Custom Nodes"), systemImage: ClashSymbol.docBadgePlus.name)
            }
            .accessibilityIdentifier("profile-center.add.nodes")
        } label: {
            ClashSymbolImage(symbol: .plus).clashToolbarGlyph()
        }
        .disabled(controller.state.isBusy || isHeld)
        .accessibilityLabel(ClashCopy.key("Add Profile"))
        .accessibilityIdentifier("profile-center.add.toolbar")
    }
}

 
 
struct ProfileAddStatusSection: View {
    @ObservedObject var controller: ProfileQuickAddController

    var body: some View {
        if controller.state.phase != .idle, !controller.showsLinkEntry {
            Section {
                ProfileQuickAddStatusRows(controller: controller, identifier: "profile-center.add.status")
            }
        }
    }
}

 
private struct ProfileAddLinkPresenter: ViewModifier {
    @ObservedObject var controller: ProfileQuickAddController

    func body(content: Content) -> some View {
        content.clashProductModal(isPresented: $controller.showsLinkEntry, role: .page,
                                  onDismiss: { controller.settle() }) {
            ClashFeatureNavigationContainer {
                Form {
                    Section {
                        ProfileQuickAddLinkRow(controller: controller, identifier: "profile-center.add.link.field")
                        ProfileQuickAddStatusRows(controller: controller, identifier: "profile-center.add.link.status")
                    }
                }
                .clashPageTitle("Paste Link")
                .clashToolbarUnlessInPanel {
                    ToolbarItem(placement: .cancellationAction) {
                        ClashSheetCloseButton { controller.showsLinkEntry = false }
                    }
                }
                .clashProductModalRoot(title: "Paste Link")
            }
            .clashModalPresentation(.page)
        }
    }
}
#endif

extension View {
     
     
    func profileQuickAddPresenters(_ controller: ProfileQuickAddController) -> some View {
        modifier(ProfileQuickAddPresenters(controller: controller))
    }

#if os(iOS)
     
    func profileAddLinkPresenter(_ controller: ProfileQuickAddController) -> some View {
        modifier(ProfileAddLinkPresenter(controller: controller))
    }
#endif
}

private struct ProfileQuickAddPresenters: ViewModifier {
    @ObservedObject var controller: ProfileQuickAddController

    func body(content: Content) -> some View {
        content
             
             
             
            .fileImporter(isPresented: $controller.showsImporter,
                          allowedContentTypes: controller.importContentTypes,
                          allowsMultipleSelection: false) { result in
                controller.importFile(result)
            }
            .clashProductModal(isPresented: $controller.showsQRCapture, role: .page,
                              onDismiss: { controller.deliverPendingScan() }) {
                ClashFeatureNavigationContainer {
                    Form {
                         
                         
                         
                         
                        Section {
                            QRScannerView { code in
                                controller.holdScan(.success(code))
                            }
                             
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: ClashTheme.Radius.card, style: .continuous))
                        }
                        Section {
                            Button {
#if os(macOS)
                                 
                                 
                                QRImagePanel.choose { result in
                                    guard let result else { return }
                                    controller.holdScan(result)
                                    controller.showsQRCapture = false
                                }
#else
                                controller.showsQRCapture = false
                                controller.showsQRPhotoPicker = true
#endif
                            } label: {
                                Label("Choose QR from Photos", systemImage: ClashSymbol.photo.name)
                                    .foregroundStyle(.primary)
                            }
                             
                             
                             
                             
                             
                             
                            .clashMacFormActionChrome()
                        }
                    }
                    .clashPageTitle("Scan QR Code")
                    .clashToolbarUnlessInPanel {
                        ToolbarItem(placement: .cancellationAction) {
                            ClashSheetCloseButton { controller.showsQRCapture = false }
                        }
                    }
                    .clashProductModalRoot(title: "Scan QR Code")
                }
                .clashModalPresentation(.page)
            }
            .clashProductModal(isPresented: $controller.showsQRPhotoPicker, role: .page,
                              onDismiss: { controller.deliverPendingScan() }) {
                QRPhotoPicker { result in
                     
                    if let result { controller.holdScan(result) } else { controller.showsQRPhotoPicker = false }
                }
                .clashModalPresentation(.page)
                .clashProductModalRoot(title: "Choose QR from Photos")
            }
    }
}
