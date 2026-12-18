import ClashClientUI
import Combine
import Foundation

enum ProfileInstallLinkError: LocalizedError, Equatable {
    case unsupportedLink
    case missingSubscription
    case unusableSubscription
    case unsupportedFile
    case fileTooLarge
    case unreadableFile

    var errorDescription: String? {
        switch self {
        case .unsupportedLink:
            return "This install link is not supported."
        case .missingSubscription:
            return "The install link does not contain a profile URL."
        case .unusableSubscription:
            return "The install link does not contain a usable profile URL."
        case .unsupportedFile:
            return "That file is not a configuration Clash can read."
        case .fileTooLarge:
             
            return "This file is too large. The limit is 128 MB."
        case .unreadableFile:
            return "That file is not a text configuration. Choose a different one."
        }
    }
}

extension ImportedFileBytes {
     
     
     
     
     
    static func readForImport(_ url: URL, maximumBytes: Int = ProfileShareInbox.defaultMaximumBytes) throws -> Data {
        if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > maximumBytes {
            throw ProfileInstallLinkError.fileTooLarge
        }
        let data = try read(url)
        guard data.count <= maximumBytes else { throw ProfileInstallLinkError.fileTooLarge }
        return data
    }
}

 
 
enum ProfileImportRequest: Equatable {
    case subscription(String, rules: InstallLinkRuleScheme? = nil)
    case configuration(fileName: String, yaml: String, rules: InstallLinkRuleScheme? = nil)
     
     
     
    case nodes(String, useFor: String? = nil)
}

 
 
 
 
 
 
enum InstallLinkRuleScheme: String, Equatable, Sendable, CaseIterable {
    case defaultRules = "default"
    case lazyRules = "lazy"
    case original

     
     
     
    init?(linkValue: String?) {
        guard let linkValue, let scheme = Self(rawValue: linkValue.lowercased()) else { return nil }
        self = scheme
    }

     
     
    var name: String {
        switch self {
        case .defaultRules: "Default Rules"
        case .lazyRules: "Lazy Rules"
        case .original: "Original"
        }
    }
}

 
 
 
 
 
 
 
 
 
 
struct ProfileImportOutcome: Equatable, Sendable {
    var imported = 0
    var refusals: [ClashDisplayText] = []

    var isEmpty: Bool { imported == 0 && refusals.isEmpty }
}

enum FlClashInstallLink {
     
     
     
     
     
     
     
     
     
     
    private static let schemes: Set<String> = ["clash", "clashmeta", "flclash", "clash"]

     
     
    struct Target: Equatable {
        let url: String
        let rules: InstallLinkRuleScheme?
    }

    static func subscriptionURL(from link: URL) throws -> String {
        try target(of: link).url
    }

     
     
    static func target(of link: URL) throws -> Target {
        guard let components = URLComponents(url: link, resolvingAgainstBaseURL: false) else {
            throw ProfileInstallLinkError.unsupportedLink
        }
        let target = try target(of: components)
         
         
         
         
        guard let subscription = URLComponents(string: target.url),
              subscription.scheme != nil,
              subscription.host != nil else {
            throw ProfileInstallLinkError.unusableSubscription
        }
        return target
    }

     
     
     
     
     
    static func target(of components: URLComponents) throws -> Target {
        guard let scheme = components.scheme?.lowercased(),
              schemes.contains(scheme),
              components.host?.lowercased() == "install-config" else {
            throw ProfileInstallLinkError.unsupportedLink
        }
        guard let raw = components.queryItems?.first(where: { $0.name == "url" })?.value,
              !raw.isEmpty else {
            throw ProfileInstallLinkError.missingSubscription
        }
        let rules = components.queryItems?.first(where: { $0.name == "rules" })?.value
        return Target(url: raw, rules: InstallLinkRuleScheme(linkValue: rules))
    }

     
     
     
     
     
     
    static func isLocalOrigin(_ raw: String) -> Bool {
        guard let host = URLComponents(string: raw)?.host?.lowercased() else { return false }
        if host == "localhost" || host == "::1" || host == "[::1]" || host == "0.0.0.0" { return true }
        return host.hasPrefix("127.")
    }
}

 
 
 
 
 
enum NodeShareLink {
     
     
     
    static let leftToOtherApps: Set<String> = ["ssh", "tt"]

     
     
     
    static var registeredSchemes: Set<String> {
        ProxyImportBridge.buildableNodeSchemes.subtracting(leftToOtherApps).union(["sub"])
    }
}

 
struct NodeLinkOffer: Equatable, Sendable {
     
    let links: String
}

 
 
struct NodeLinkSummary: Equatable, Sendable {
    struct Kind: Equatable, Sendable {
         
        let name: String
        let count: Int
    }

    let kinds: [Kind]
    let unreadable: Int

    var nodes: Int { kinds.reduce(0) { $0 + $1.count } }
}

 
 
 
 
 
struct NodeLinkQuestion: Equatable {
    let summary: NodeLinkSummary
    let configurationInUse: String?
    let locale: Locale

     
    var title: String {
        summary.nodes == 1
            ? ClashCopy.string("Add 1 node?", locale: locale)
            : ClashCopy.format("Add %lld nodes?", locale: locale, Int64(summary.nodes))
    }

     
    var message: String {
        let kinds = summary.kinds.map { ClashCopy.format("%1$@: %2$lld", locale: locale, $0.name, Int64($0.count)) }
        let line = kinds.dropFirst().reduce(kinds.first ?? "") {
            ClashCopy.format("%1$@, %2$@", locale: locale, $0, $1)
        }
        guard summary.unreadable > 0 else { return line }
        let unread = summary.unreadable == 1
            ? ClashCopy.string("1 link isn't recognized and will be skipped.", locale: locale)
            : ClashCopy.format("%lld links aren't recognized and will be skipped.", locale: locale, Int64(summary.unreadable))
        return line + "\n" + unread
    }

     
    var useButton: String? {
        configurationInUse.map { ClashCopy.format("Add to “%@”", locale: locale, $0) }
    }

     
    var libraryButton: String {
        ClashCopy.string(configurationInUse == nil ? "Add to Node Library" : "Add to Node Library Only", locale: locale)
    }
}

@MainActor
final class ProfileImportRouter: ObservableObject {
     
     
     
     
     
     
     
    @Published private(set) var pendingConfirmation: String?
     
     
    @Published private(set) var pendingRules: InstallLinkRuleScheme?
     
     
     
     
     
     
     
     
     
    @Published private(set) var waitingLinks: [FlClashInstallLink.Target] = []
     
     
     
     
     
     
     
    static let waitingLinksAtMost = 4
     
     
     
     
     
     
     
    let pauseBeforeTheNextQuestion: TimeInterval
     
     
     
     
    var aQuestionIsAskedOrDue: Bool {
        pendingConfirmation != nil || !waitingLinks.isEmpty || pendingNodeLinks != nil || !waitingNodeLinks.isEmpty
    }
     
    private var aQuestionIsUp: Bool { pendingConfirmation != nil || pendingNodeLinks != nil }
     
     
     
    private var waitingNodeLinks: [NodeLinkOffer] = []
     
     
    private var theAnsweredQuestionIsLeaving = false
    @Published private(set) var pendingImport: ProfileImportRequest?
     
     
    @Published private(set) var pendingNodeLinks: NodeLinkOffer?
     
     
     
    @Published private(set) var pendingNodeSummary: NodeLinkSummary?

     
     
     
    func acceptPendingNodeLinks(useFor configurationID: String?) {
        guard let offer = pendingNodeLinks else { return }
        ClashLogStore.shared.append("node links accepted  useFor=\(configurationID ?? "-")", stream: .app, level: .warning)
        pendingNodeLinks = nil
        pendingNodeSummary = nil
        defer { askTheNextLinkOnceTheAnsweredOneHasGone() }
        publishInOrder(.nodes(offer.links, useFor: configurationID))
    }

    func declinePendingNodeLinks() {
        ClashLogStore.shared.append("node links declined  hadPending=\(pendingNodeLinks != nil)", stream: .app, level: .warning)
        let answered = pendingNodeLinks != nil
        pendingNodeLinks = nil
        pendingNodeSummary = nil
        if answered { askTheNextLinkOnceTheAnsweredOneHasGone() }
    }

     
     
     
    nonisolated static func summary(of offer: NodeLinkOffer) async -> NodeLinkSummary {
        await Task.detached(priority: .userInitiated) { () -> NodeLinkSummary in
            guard let derived = try? ProxyImportBridge.derivedSubscription(from: Data(offer.links.utf8)) else {
                let lines = offer.links.split(whereSeparator: \.isNewline).filter { !$0.allSatisfy(\.isWhitespace) }
                return NodeLinkSummary(kinds: [], unreadable: lines.count)
            }
            let root = (try? ConfigTransforms.foundationRoot(ofYAML: derived.yaml)) ?? nil
            let proxies = (root?["proxies"] as? [[String: Any]]) ?? []
            var kinds: [NodeLinkSummary.Kind] = []
            for type in proxies.compactMap({ $0["type"] as? String }) {
                let name = ProxyProtocolCatalog.specification(for: type)?.displayName ?? type
                if let index = kinds.firstIndex(where: { $0.name == name }) {
                    kinds[index] = .init(name: name, count: kinds[index].count + 1)
                } else {
                    kinds.append(.init(name: name, count: 1))
                }
            }
            return NodeLinkSummary(kinds: kinds, unreadable: derived.skipped.count)
        }.value
    }

     
     
     
     
    private enum TappedNodeLink {
        case nodes(NodeLinkOffer)
        case address(FlClashInstallLink.Target)
    }

    private static func tappedNodeLink(_ link: URL) throws -> TappedNodeLink? {
        guard let scheme = link.scheme?.lowercased(), NodeShareLink.registeredSchemes.contains(scheme) else { return nil }
        switch PastedContentClassifier.classify(link.absoluteString) {
        case .nodeShareLinks(let links):
            return .nodes(NodeLinkOffer(links: links.joined(separator: "\n")))
        case .configText(let text):
            return .nodes(NodeLinkOffer(links: text))
        case .link(let url, .subScheme?, _):
            guard let address = URLComponents(string: url), ["http", "https"].contains(address.scheme?.lowercased()),
                  address.host?.isEmpty == false else {
                throw ProfileInstallLinkError.unusableSubscription
            }
            return .address(FlClashInstallLink.Target(url: url, rules: nil))
        default:
            throw ProfileInstallLinkError.unsupportedLink
        }
    }

     
     
     
    private func ask(_ offer: NodeLinkOffer) {
        pendingNodeSummary = nil
        pendingNodeLinks = offer
        Task { @MainActor [weak self] in
            let summary = await Self.summary(of: offer)
            guard let self, self.pendingNodeLinks == offer else { return }
            guard summary.nodes > 0 else {
                ClashLogStore.shared.append("node links: none the core builds  unreadable=\(summary.unreadable)",
                                            stream: .app, level: .warning)
                self.pendingNodeLinks = nil
                _ = self.reportInOrder(Refusal(sentence: "This link has no usable nodes.",
                                               text: .copy("This link has no usable nodes.")))
                self.askTheNextLinkOnceTheAnsweredOneHasGone()
                return
            }
            self.pendingNodeSummary = summary
        }
    }

    private func wait(_ offer: NodeLinkOffer) {
        if offer == pendingNodeLinks || waitingNodeLinks.contains(offer) {
            ClashLogStore.shared.append(#"node links already asked about or waiting, once"#, stream: .app, level: .warning)
        } else if waitingLinks.count + waitingNodeLinks.count >= Self.waitingLinksAtMost {
            ClashLogStore.shared.append("node links dropped, \(waitingLinks.count + waitingNodeLinks.count) already wait",
                                        stream: .app, level: .warning)
        } else {
            waitingNodeLinks.append(offer)
        }
    }
    @Published private(set) var errorMessage = ""
     
     
     
     
     
     
     
     
    @Published private(set) var untoldRefusals: [ClashDisplayText] = []
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    private(set) var centresOnScreen: [UUID] = []
     
     
    private(set) var centreAppearances = 0
    private var toldCentres: [UUID] = []
    private var tellingCentres = false

    func centreAppeared(_ id: UUID) {
        centresOnScreen.removeAll { $0 == id }
        centresOnScreen.append(id)
        centreAppearances &+= 1
        tellCentresAfterThisTurn()
    }

    func centreDisappeared(_ id: UUID) {
        centresOnScreen.removeAll { $0 == id }
        tellCentresAfterThisTurn()
    }

     
     
    private func tellCentresAfterThisTurn() {
        guard !tellingCentres else { return }
        tellingCentres = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.tellingCentres = false
            guard self.centresOnScreen != self.toldCentres else { return }
            self.objectWillChange.send()
            self.toldCentres = self.centresOnScreen
        }
    }

    private var queue: [ProfileImportRequest] = []
    private let inbox: ProfileShareInbox?
    private let fetchLocalOrigin: (URL) async throws -> Data

    init(
        inbox: ProfileShareInbox? = ProfileShareInbox(),
        fetchLocalOrigin: @escaping (URL) async throws -> Data = { url in
             
             
             
             
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            configuration.timeoutIntervalForResource = 20
            let session = URLSession(configuration: configuration)
            defer { session.finishTasksAndInvalidate() }
            return try await session.data(for: URLRequest(url: url)).0
        },
        pauseBeforeTheNextQuestion: TimeInterval = 0.5
    ) {
        self.inbox = inbox
        self.fetchLocalOrigin = fetchLocalOrigin
        self.pauseBeforeTheNextQuestion = pauseBeforeTheNextQuestion
    }

     
     
     
    @discardableResult
    func open(_ link: URL) -> Task<ProfileImportOutcome, Never>? {
        errorMessage = ""
        ClashLogStore.shared.append(
            "install link arrived  pendingBefore=\(pendingConfirmation != nil)  link=\(link.absoluteString)",
            stream: .app, level: .warning)
        do {
            if link.isFileURL {
                 
                 
                return try importFile(link)
            }
            let target: FlClashInstallLink.Target
            switch try Self.tappedNodeLink(link) {
            case .nodes(let offer)?:
                if !aQuestionIsUp, waitingLinks.isEmpty, waitingNodeLinks.isEmpty, !theAnsweredQuestionIsLeaving {
                    ask(offer)
                } else {
                    wait(offer)
                }
                return nil
            case .address(let address)?:
                target = address
            case nil:
                target = try FlClashInstallLink.target(of: link)
            }
            guard let asking = pendingConfirmation else {
                 
                 
                 
                if pendingNodeLinks == nil, waitingLinks.isEmpty, waitingNodeLinks.isEmpty, !theAnsweredQuestionIsLeaving {
                    ask(target)
                } else {
                    wait(target, behind: nil)
                }
                return nil
            }
            wait(target, behind: FlClashInstallLink.Target(url: asking, rules: pendingRules))
            return nil
        } catch {
             
             
            return reportInOrder(refusal(error))
        }
    }

     
     
     
    private func ask(_ target: FlClashInstallLink.Target) {
        pendingRules = target.rules
        pendingConfirmation = target.url
    }

     
     
     
     
    private func wait(_ target: FlClashInstallLink.Target, behind asking: FlClashInstallLink.Target?) {
        if target == asking || waitingLinks.contains(target) {
            ClashLogStore.shared.append("install link already asked about or waiting, once  \(target.url)",
                                        stream: .app, level: .warning)
        } else if waitingLinks.count + waitingNodeLinks.count >= Self.waitingLinksAtMost {
            ClashLogStore.shared.append("install link dropped, \(waitingLinks.count) already wait  \(target.url)",
                                        stream: .app, level: .warning)
        } else {
            waitingLinks.append(target)
        }
    }

     
     
     
     
     
     
    private func askTheNextLinkOnceTheAnsweredOneHasGone() {
        theAnsweredQuestionIsLeaving = true
        let pause = pauseBeforeTheNextQuestion
        DispatchQueue.main.async { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + pause) {
                guard let self else { return }
                self.theAnsweredQuestionIsLeaving = false
                guard !self.aQuestionIsUp else { return }
                 
                 
                 
                if let next = self.waitingLinks.first {
                    self.ask(next)
                    self.waitingLinks.removeFirst()
                } else if let next = self.waitingNodeLinks.first {
                    self.ask(next)
                    self.waitingNodeLinks.removeFirst()
                }
            }
        }
    }

    func acceptPendingConfirmation() {
        guard let url = pendingConfirmation else { return }
        let rules = pendingRules
        ClashLogStore.shared.append("install link accepted  \(url)", stream: .app, level: .warning)
        pendingConfirmation = nil
        pendingRules = nil
        defer { askTheNextLinkOnceTheAnsweredOneHasGone() }
        guard FlClashInstallLink.isLocalOrigin(url), let local = URL(string: url) else {
            publishInOrder(.subscription(url, rules: rules))
            return
        }
         
        let fileName = local.lastPathComponent.hasSuffix(".yaml")
            || local.lastPathComponent.hasSuffix(".yml")
            ? local.lastPathComponent
            : "\(local.host ?? "local")-import.yaml"
         
         
         
        enqueue(rules: rules) { [weak self] in
            guard let self else { return ([], []) }
            do {
                let data = try await self.fetchLocalOrigin(local)
                return ([(try Self.sized(data), fileName)], [])
            } catch {
                return ([], [self.refusal(error)])
            }
        }
    }

    func declinePendingConfirmation() {
        ClashLogStore.shared.append(
            "install link declined  hadPending=\(pendingConfirmation != nil)",
            stream: .app, level: .warning)
         
         
        let answered = pendingConfirmation != nil
        pendingConfirmation = nil
        pendingRules = nil
        if answered { askTheNextLinkOnceTheAnsweredOneHasGone() }
    }

     
     
     
     
     
     
     
     
    nonisolated static func confirmationText(for url: URL) -> String {
        url.absoluteString
    }

    nonisolated static func confirmationText(for raw: String) -> String {
        raw
    }

     
     
     
    nonisolated static func confirmationRuleLine(for rules: InstallLinkRuleScheme?) -> ClashDisplayText? {
        rules.map { .formatCopy("Rule scheme: %@", [$0.name]) }
    }

     
     
     
    nonisolated static func confirmationIsLocalConfiguration(_ raw: String) -> Bool {
        FlClashInstallLink.isLocalOrigin(raw)
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    func take() -> ProfileImportRequest? {
        if isEmitting {
            guard !takenWhileEmitting, let current = emitting else { return nil }
            takenWhileEmitting = true
            return current
        }
        guard let current = pendingImport else { return nil }
         
         
         
         
         
         
        emit(nil)
        if !queue.isEmpty {
            DispatchQueue.main.async { [weak self] in self?.advanceIfIdle() }
        }
        return current
    }

    private var isEmitting = false
    private var takenWhileEmitting = false
    private var emitting: ProfileImportRequest?

    private func advance() {
        emit(queue.isEmpty ? nil : queue.removeFirst())
    }

    private func advanceIfIdle() {
        guard pendingImport == nil, !isEmitting, !queue.isEmpty else { return }
        advance()
    }

     
     
    private func emit(_ next: ProfileImportRequest?) {
        isEmitting = true
        emitting = next
        pendingImport = next
        isEmitting = false
        emitting = nil
        if takenWhileEmitting {
            takenWhileEmitting = false
            advance()
        }
    }

     
     
     
     
     
     
     
     
    @discardableResult
    func importSharedFiles() -> Task<ProfileImportOutcome, Never>? {
        guard let inbox else { return nil }
        let shared: [SharedProfileFile]
        do {
            shared = try inbox.dequeueAll()
        } catch {
            return reportInOrder(refusal(error))
        }
        guard !shared.isEmpty else { return nil }
        var failures: [Refusal] = []
        var admitted: [(data: Data, fileName: String)] = []
        for file in shared {
            do {
                admitted.append((try Self.sized(file.data), "Shared Configuration.yaml"))
            } catch {
                 
                 
                failures.append(refusal(error))
            }
        }
        return check(admitted, failures: failures)
    }

     
    func dismissRefusals() {
        untoldRefusals = []
    }

    private func importFile(_ url: URL) throws -> Task<ProfileImportOutcome, Never> {
         
         
         
         
         
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize, size > ProfileShareInbox.defaultMaximumBytes {
            throw ProfileInstallLinkError.fileTooLarge
        }
        return check([(try Self.sized(ImportedFileBytes.read(url)), url.lastPathComponent)])
    }

     
    nonisolated static func sized(_ data: Data) throws -> Data {
        guard !data.isEmpty, data.count <= ProfileShareInbox.defaultMaximumBytes else {
            throw data.isEmpty
                ? ProfileInstallLinkError.unreadableFile
                : ProfileInstallLinkError.fileTooLarge
        }
        return data
    }

     
     
     
    nonisolated static func text(of data: Data) throws -> String {


        guard let yaml = String(data: data, encoding: .utf8) else {
            throw ProfileInstallLinkError.unreadableFile
        }
        return yaml
    }



     
     
     
     
    private func check(_ items: [(data: Data, fileName: String)],
                       failures: [Refusal] = []) -> Task<ProfileImportOutcome, Never> {
        enqueue { (items, failures) }
    }

     
     
     
    private struct Refusal: Sendable {
        let sentence: String
        let text: ClashDisplayText
    }

     
     
     
     
     
    @discardableResult
    private func enqueue(rules: InstallLinkRuleScheme? = nil,
                         _ produce: @escaping @MainActor () async
                            -> (items: [(data: Data, fileName: String)], failures: [Refusal]))
        -> Task<ProfileImportOutcome, Never> {
        let previous = checking
        checkingGeneration &+= 1
        let generation = checkingGeneration
        let run = Task { @MainActor [weak self] () -> ProfileImportOutcome in
            _ = await previous?.value
            let (items, failures) = await produce()
            let verdicts = await Task.detached(priority: .userInitiated) { () -> [Result<String, Error>] in
                items.map { item in
                    Result {
                        let yaml = try ProfileImportRouter.text(of: item.data)
                        try ConfigTransforms.validateSource(yaml)
                        AppCore.returnFreeMemoryNow(after: yaml)
                        return yaml
                    }
                }
            }.value
            guard let self else { return ProfileImportOutcome() }
            var told = failures
            var imported = 0
            for (item, verdict) in zip(items, verdicts) {
                switch verdict {
                case .failure(let error):
                    told.append(self.refusal(error))
                case .success(let yaml):
                    self.publish(.configuration(fileName: item.fileName, yaml: yaml, rules: rules))
                    imported += 1
                }
            }
            self.errorMessage = told.map(\.sentence).joined(separator: "\n")
            self.untoldRefusals += told.map(\.text)
            if self.checkingGeneration == generation { self.checking = nil }
            return ProfileImportOutcome(imported: imported, refusals: told.map(\.text))
        }
        checking = run
        return run
    }

     
     
    private func reportInOrder(_ refusal: Refusal) -> Task<ProfileImportOutcome, Never> {
        guard checking != nil else {
            errorMessage = refusal.sentence
            untoldRefusals.append(refusal.text)
            return Task { ProfileImportOutcome(refusals: [refusal.text]) }
        }
        return enqueue { ([], [refusal]) }
    }

     
     
    private func publishInOrder(_ request: ProfileImportRequest) {
        guard let previous = checking else {
            publish(request)
            return
        }
        checkingGeneration &+= 1
        let generation = checkingGeneration
        checking = Task { @MainActor [weak self] () -> ProfileImportOutcome in
            _ = await previous.value
            guard let self else { return ProfileImportOutcome() }
            self.publish(request)
            if self.checkingGeneration == generation { self.checking = nil }
            return ProfileImportOutcome(imported: 1)
        }
    }

    private var checking: Task<ProfileImportOutcome, Never>?
    private var checkingGeneration = 0

     
     
    func waitForImports() async {
        while let running = checking {
            _ = await running.value
        }
    }

    private func publish(_ request: ProfileImportRequest) {
        if pendingImport == nil, !isEmitting {
            emit(request)
        } else {
            queue.append(request)
        }
        errorMessage = ""
    }

    private func refusal(_ error: Error) -> Refusal {
        if let install = error as? ProfileInstallLinkError {
            return Refusal(sentence: install.localizedDescription,
                           text: .copy(install.errorDescription ?? install.localizedDescription))
        }
        if let failure = ConfigurationFailureClassifier.classify(
            error,
            context: .localImport,
            preservesLastKnownGood: false
        ) {
            return Refusal(sentence: failure.localizedDescription, text: failure.displayMessage)
        }
        let sentence = "The profile could not be imported."
        return Refusal(sentence: sentence, text: .copy(sentence))
    }
}
