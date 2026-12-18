import ClashClientUI
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

 
 
 
 
 
 
 
 
 
 
struct ModuleAddModuleSheet: View {
    enum Input: Equatable {
        case link(String)
        case text(String)
         
        case links([String])
    }

    let isAdding: Bool
    let refusal: ClashDisplayText?
     
     
    let refusals: Int
     
     
    let offeredLink: String?
     
    let add: (Input, String) -> Void
    let cancel: () -> Void
    let edited: () -> Void
     
    let importFiles: ([URL], String) -> Void
    @State private var mode: ClashModulesAddMode
    @State private var pickingFiles = false
    @State private var link: String
     
    @State private var written: String?
    @State private var name = ""
     
    @FocusState private var typingName: Bool
    @Environment(\.locale) private var locale
     
    @Environment(\.clashInsideProductModalPresentation) private var insideProductModal

    init(mode: ClashModulesAddMode = .link, isAdding: Bool, refusal: ClashDisplayText?, refusals: Int = 0,
         offeredLink: String? = nil,
         add: @escaping (Input, String) -> Void, cancel: @escaping () -> Void, edited: @escaping () -> Void,
         importFiles: @escaping ([URL], String) -> Void = { _, _ in }) {
        self.isAdding = isAdding
        self.refusal = refusal
        self.refusals = refusals
        self.offeredLink = offeredLink
        self.add = add
        self.cancel = cancel
        self.edited = edited
        self.importFiles = importFiles
        _mode = State(initialValue: offeredLink == nil ? mode : .link)
        _link = State(initialValue: offeredLink ?? "")
    }

    private var typedLink: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var template: String { ClashModuleEditorSnapshot.template(locale: locale) }
    private var text: String { written ?? template }
    private var isWriting: Bool { written.map { $0 != template } ?? false }

     
    private var input: Input? {
        switch mode {
        case .link: return typedLink.isEmpty ? nil : .link(typedLink)
         
        case .manual: return isWriting && ClashModuleEditorSnapshot.canSave(text) ? .text(text) : nil
        }
    }

    private func confirm() {
        guard !isAdding, let input else { return }
        add(input, name)
    }

    var body: some View {
        ClashClientUI.ClashSingleColumnNavigationContainer {
             
             
             
             
             
            ScrollViewReader { proxy in
                Form {
                    Section {
                        Picker(selection: $mode) {
                            Text("Link").tag(ClashModulesAddMode.link)
                            Text("Manual").tag(ClashModulesAddMode.manual)
                        } label: {
                            Text("Add Module")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .disabled(isAdding)
                        .accessibilityIdentifier("modules.add.mode")
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    switch mode {
                    case .link: linkSection
                    case .manual: manualSection
                    }
                    if let refusal { refusalSection(refusal) }
                    Section {
                        nameField
                    } footer: {
                        Text("Leave it blank to name it automatically.")
                    }
                }
                .clashPageTitle("Add Module")
                .clashToolbarUnlessInPanel {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: cancel) {
                            Text("Cancel")
                        }
                        .accessibilityIdentifier("modules.add.cancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isAdding {
                            ProgressView()
                        } else {
                            Button(action: confirm) {
                                Text("Add")
                            }
                            .disabled(input == nil)
                            .accessibilityIdentifier("modules.add.confirm")
                        }
                    }
                }
                .clashMacProductModalBar {
                    if insideProductModal {
                        ClashModalActionBar(primaryTitle: "Add", primaryDisabled: input == nil, isBusy: isAdding,
                                            onPrimary: confirm)
                    }
                }
                .clashProductModalRoot(title: "Add Module", actionTitle: "Add",
                                      actionDisabled: isAdding || input == nil, action: confirm)
                 
                 
                 
                 
                 
                .onChange(of: Attempt(count: refusals, refusal: refusal)) { attempt in
                    guard let refusal = attempt.refusal else { return }
                     
                    DispatchQueue.main.async { withAnimation { proxy.scrollTo(Self.refusalID) } }
                    Self.announce(refusal.resolved(locale: locale))
                }
            }
        }
         
        .interactiveDismissDisabled(isWriting || isAdding)
    }

    private var linkSection: some View {
        Section {
             
             
             
             
            HStack(spacing: ClashTheme.Spacing.standard) {
                linkField
                ClashPasteControl(style: .square) { pasted in
                    let input = Self.input(forPasted: pasted)
                    if case .link(let value) = input { link = value }
                    add(input, name)
                }
                .disabled(isAdding)
                .accessibilityIdentifier("modules.add.paste")
            }
            Button { pickingFiles = true } label: {
                Label { Text(clash: .copy("Import File")) } icon: { Image(systemName: ClashSymbol.arrowUpDocument.name) }
            }
            .disabled(isAdding)
            .accessibilityIdentifier("modules.add.file")
            .moduleFileImporter(isPresented: $pickingFiles) { importFiles($0, name) }
        } footer: {
            Text("Paste a module link or the module itself. You can add several links or files at once.")
        }
    }

     
     
    @ViewBuilder
    private var nameField: some View {
#if os(macOS)
        TextField(text: $name, prompt: Text("Optional")) {
            Text("Name")
        }
        .multilineTextAlignment(.trailing)
        .disabled(isAdding)
        .accessibilityIdentifier("modules.add.name")
#else
        HStack(spacing: ClashTheme.Spacing.standard) {
            Text("Name")
            TextField(text: $name, prompt: Text("Optional")) {
                Text("Name")
            }
            .focused($typingName)
            .clashSpacedValueAlignment(typing: typingName)
            .disabled(isAdding)
            .accessibilityIdentifier("modules.add.name")
        }
#endif
    }

    private var manualSection: some View {
        Section {
            ClashModuleText(text: Binding(get: { text }, set: { written = $0; edited() }), isEditable: !isAdding)
                .frame(height: Self.manualTextHeight)
                .accessibilityLabel(Text("Module Content"))
                .accessibilityIdentifier("modules.add.text")
        } footer: {
            Text("Write the module's name after #!name= on the first line.")
        }
    }

     
     
     
    private func refusalSection(_ refusal: ClashDisplayText) -> some View {
        Section {
            Text(clash: refusal)
                .foregroundStyle(.red)
                .accessibilityIdentifier("modules.add.refusal")
                .listRowBackground(Color.clear)
                .id(Self.refusalID)
        }
    }

    private var linkField: some View {
        TextField(text: $link, prompt: Self.prompt) {
            Text("Module Link")
        }
        .accessibilityIdentifier("modules.add.link")
        .disableAutocorrection(true)
#if os(iOS)
        .textInputAutocapitalization(.never)
        .keyboardType(.URL)
        .textContentType(.URL)
#endif
        .onChange(of: link) { _ in edited() }
        .onChange(of: offeredLink) { offered in
            if let offered {
                mode = .link
                link = offered
            }
        }
        .onSubmit(confirm)
    }

    static let refusalID = "modules.add.refusal.line"

     
    private struct Attempt: Equatable {
        let count: Int
        let refusal: ClashDisplayText?
    }

     
     
    private static func announce(_ text: String) {
        guard !text.isEmpty else { return }
        announcer(text)
    }

     
    nonisolated(unsafe) static var announcer: @MainActor (String) -> Void = { post($0) }

    private static func post(_ text: String) {
#if os(iOS)
        UIAccessibility.post(notification: .announcement, argument: text)
#elseif os(macOS)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
#endif
    }

     
     
    static let manualTextHeight: CGFloat = 240

     
     
     
     
    static var prompt: Text {
        #if os(macOS)
        Text(verbatim: "https://…")
        #else
        Text("Module Link")
        #endif
    }

     
     
     
    static func input(forPasted pasted: String) -> Input {
        if let carried = ModuleInstallLink.moduleLink(in: pasted) { return .link(carried) }
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.contains("\n"), isLink(trimmed) { return .link(trimmed) }
        if let links = links(in: pasted), links.count > 1 { return .links(links) }
        return .text(pasted)
    }

     
     
     
    nonisolated static func links(in text: String) -> [String]? {
        var links: [String] = []
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if let carried = ModuleInstallLink.moduleLink(in: trimmed) {
                links.append(carried)
            } else if isLink(trimmed) {
                links.append(trimmed)
            } else {
                return nil
            }
        }
        return links.isEmpty ? nil : links
    }

     
     
     
    private nonisolated static func isLink(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace), let url = URL(string: text),
              let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && url.host?.isEmpty == false
    }
}

private extension View {
     
     
     
    func moduleFileImporter(isPresented: Binding<Bool>, picked: @escaping ([URL]) -> Void) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result, !urls.isEmpty { picked(urls) }
        }
    }
}

 
 
 
 
 
 
struct ModuleQuickAddCard: View {

    let isAdding: Bool
    let refusal: ClashDisplayText?
    let add: (ModuleAddModuleSheet.Input) -> Void
    let create: () -> Void
    var importFiles: ([URL]) -> Void = { _ in }
     
    var progress: ClashModulesSnapshot.Batch?
    @State private var link = ""
    @State private var pickingFiles = false

    private var typedLink: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Section {
            HStack(spacing: ClashTheme.Spacing.standard) {
                TextField(text: $link, prompt: ModuleAddModuleSheet.prompt) {
                    Text("Module Link")
                }
                .disableAutocorrection(true)
#if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .textContentType(.URL)
#endif
                .submitLabel(.done)
                .onSubmit { if !typedLink.isEmpty { add(.link(typedLink)) } }
                .disabled(isAdding)
                .accessibilityIdentifier("modules.quick-add.link")
                ClashPasteControl(style: .square) { pasted in
                    let input = ModuleAddModuleSheet.input(forPasted: pasted)
                    if case .link(let value) = input { link = value }
                    add(input)
                }
                .disabled(isAdding)
                .accessibilityIdentifier("modules.quick-add.paste")
            }
            if isAdding {
                HStack(spacing: ClashTheme.Spacing.compact) {
                    ProgressView().controlSize(.small)
                    if let progress {
                        Text(verbatim: "\(progress.done) / \(progress.total)")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } else if let host = URL(string: typedLink)?.host {
                        Text(clash: .format("Downloading %@…", [host]))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("modules.quick-add.status")
            } else if let refusal {
                ClashStatusMessage(text: refusal, kind: .error)
                    .accessibilityIdentifier("modules.quick-add.status")
            }
             
             
             
             
            Button { pickingFiles = true } label: {
                Label(ClashCopy.key("Import File"), systemImage: ClashSymbol.arrowUpDocument.name)
            }
            .disabled(isAdding)
            .accessibilityIdentifier("modules.quick-add.file")
            .moduleFileImporter(isPresented: $pickingFiles, picked: importFiles)
            Button(action: create) {
                Label(ClashCopy.key("New Module"), systemImage: ClashSymbol.docBadgePlus.name)
            }
            .disabled(isAdding)
            .accessibilityIdentifier("modules.quick-add.create")
        } header: {
            ClashConfigurationLibraryHeader(title: .copy("Add Module"))
        }
        .onChange(of: isAdding) { adding in
             
            if !adding, refusal == nil { link = "" }
        }
    }
}

 
 
 
 
 
 
 
 
 
enum ModuleInstallLink {
    private static let schemes: Set<String> = [#"clash"#, #"clash"#]
    private static let name = #"install-module"#

     
     
     
    static func moduleLink(from link: URL) -> String? {
        guard let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
              schemes.contains(components.scheme?.lowercased() ?? "") else { return nil }
        let host = components.host?.lowercased() ?? ""
        let path = components.path.lowercased()
        guard host == name && (path.isEmpty || path == #"/"#) || host.isEmpty && path == #"/"# + name else { return nil }
        let carried = components.queryItems?.first(where: { $0.name == #"url"# })?.value ?? ""
        return carried.trimmingCharacters(in: .whitespacesAndNewlines)
    }

     
     
     
     
     
    static func moduleLink(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed),
              let carried = moduleLink(from: url), !carried.isEmpty else { return nil }
        return carried
    }
}
