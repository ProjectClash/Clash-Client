import ClashClientKit
import ClashClientUI
import Combine
import SwiftUI

 
 
 
 
 
 
 
@MainActor
final class NewcomerHomeModel: ObservableObject {
    let profiles: ProfilesViewModel
    let quickAdd: ProfileQuickAddController
     
     
     
    @Published private var settled: NewcomerStage = .hidden
     
    private var library: ConfigurationLibrarySnapshot?
    private var downloadedNodes: [String: Int] = [:]
     
     
     
     
    @Published fileprivate var showsWizard = false {
        didSet { if !showsWizard { held = nil } }
    }
     
     
    @Published fileprivate var showsNewNode = false {
        didSet { if !showsNewNode { held = nil } }
    }
    private var held: NewcomerStage?
    private var following: Set<AnyCancellable> = []
    private var reads = 0
     
    private var hasReadLibrary = false

    init(profiles: ProfilesViewModel) {
        self.profiles = profiles
        quickAdd = ProfileQuickAddController(model: profiles, target: .profile)
         
         
         
        let moves: [AnyPublisher<Void, Never>] = [
            profiles.$profiles.map { _ in }.eraseToAnyPublisher(),
            profiles.$hasLoadedProfiles.map { _ in }.eraseToAnyPublisher(),
            profiles.$listReadFailure.map { _ in }.eraseToAnyPublisher(),
            profiles.$libraryContentEpoch.map { _ in }.eraseToAnyPublisher(),
            profiles.libraryNoted.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: ProviderDownloadActivity.didChangeNotification).map { _ in }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(moves).receive(on: DispatchQueue.main).sink { [weak self] in
            self?.settle()
            self?.read()
        }.store(in: &following)
    }

     
    func stage(tunnelIsActive: Bool) -> NewcomerStage {
        if showsWizard || showsNewNode, let held { return held }
        return tunnelIsActive ? .hidden : settled
    }

     
     
     
    func isUndecided(tunnelIsActive: Bool) -> Bool {
        guard !tunnelIsActive, settled == .hidden, isListRead, !ProfileCenterPolicy.hasUserProfile(profiles.profiles),
              profiles.configurationLibraryStore != nil else { return false }
        return library != nil || !hasReadLibrary
    }

    private var isListRead: Bool {
        profiles.hasLoadedProfiles && !profiles.listStaysUnread && profiles.listReadFailure == nil
    }

    private func settle() {
        let now = NewcomerStage(hasOwnConfiguration: ProfileCenterPolicy.hasUserProfile(profiles.profiles),
                                isListRead: isListRead,
                                tunnelIsActive: false, library: library, downloadedNodes: downloadedNodes)
        if now != settled { settled = now }
    }

     
    func nodesCard(tunnelIsActive: Bool) -> AnyView? {
        guard case .nodesReady(let nodes) = stage(tunnelIsActive: tunnelIsActive) else { return nil }
        return AnyView(NewcomerNodesCard(nodes: nodes) { [weak self] in self?.openWizard(over: .nodesReady(nodes)) })
    }

    fileprivate func openWizard(over stage: NewcomerStage) {
        held = stage
        showsWizard = true
    }

    fileprivate func openNewNode(over stage: NewcomerStage) {
        held = stage
        showsNewNode = true
    }

     
     
     
     
    private func read() {
        guard !ProfileCenterPolicy.hasUserProfile(profiles.profiles), let store = profiles.configurationLibraryStore else { return }
        reads += 1
        let asked = reads
        let profiles = profiles
        let counts = profiles.hasLoadedProfiles
        Task { [weak self] in
            let read = await Task.detached(priority: .userInitiated) { () -> (ConfigurationLibrarySnapshot, [String: Int])? in
                guard let library = try? store.snapshot() else { return nil }
                guard counts, library.sourcesWithNodes.contains(where: { $0.providerCount > 0 }) else { return (library, [:]) }
                return (library, ConfigurationCollectionContentBridge.downloadedNodeCounts(store, snapshot: library,
                                                                                           inUse: profiles.providerCatalogInUse()))
            }.value
             
            guard let self, asked == self.reads else { return }
            self.library = read?.0
            self.downloadedNodes = read?.1 ?? [:]
            if !self.hasReadLibrary {
                 
                 
                self.objectWillChange.send()
                self.hasReadLibrary = true
            }
            self.settle()
        }
    }
}

 
 
 
@MainActor
final class NewcomerHomeOwner: ObservableObject {
    private var made: NewcomerHomeModel?

    func home(for profiles: ProfilesViewModel) -> NewcomerHomeModel {
        if let made, made.profiles === profiles { return made }
        let home = NewcomerHomeModel(profiles: profiles)
        made = home
        return home
    }
}

 
 
 
struct NewcomerHomePage<Header: View>: View {
    @ObservedObject var home: NewcomerHomeModel
    let stage: NewcomerStage
     
    @ViewBuilder let header: (_ title: ClashDisplayText, _ hint: ClashDisplayText) -> Header

    private var nodes: NewcomerNodes? {
        if case .nodesReady(let nodes) = stage { return nodes }
        return nil
    }

    var body: some View {
        List {
            if let nodes {
                NewcomerNodesCard(nodes: nodes) { home.openWizard(over: stage) }
            }
            ProfileQuickAddCard(
                controller: home.quickAdd,
                identifiers: .init(linkIdentifier: "newcomer.add.link",
                                   scanIdentifier: "newcomer.add.scan",
                                   fileIdentifier: "newcomer.add.file",
                                   manualIdentifier: "newcomer.add.manual",
                                   statusIdentifier: "newcomer.add.status"),
                 
                manual: nodes == nil ? { home.openNewNode(over: stage) } : nil,
                footer: .copy("Copy the link from your provider, then paste it with the button beside the field."),
                manualKey: "Use Custom Nodes")
                .disabled(home.profiles.isNodeLibraryHeld)
        }
#if os(iOS)
        .listStyle(.insetGrouped)
#endif
        .clashConfigurationFormSpacing()
        .clashPinnedTopBar {
            header(.copy("No Profile Yet"),
                   .copy(nodes == nil ? "Add one to start" : "Your nodes are ready; just pick rules to start"))
        }
        .accessibilityIdentifier("newcomer.home")
        .profileQuickAddPresenters(home.quickAdd)
        .newcomerWizard(home)
        .clashProductModal(isPresented: $home.showsNewNode, role: .page) {
            ConfigurationNewNodeAdapter(model: home.profiles, library: nil, changed: { _ in }, close: { home.showsNewNode = false })
        }
    }
}

 
 
struct NewcomerNodesCard: View {
    let nodes: NewcomerNodes
    let use: () -> Void
    @Environment(\.locale) private var locale

    private var title: ClashDisplayText {
        switch nodes.count {
        case nil: .copy("You have nodes")
        case 1?: .copy("You have 1 node")
        case let count?: .format("You have %@ nodes", [String(count)])
        }
    }

     
     
     
    private var sources: String {
        func part(_ name: String, _ count: Int) -> String {
            ClashCopy.string(for: .format("%@: %@ (Nodes)", [name, String(count)]), locale: locale)
        }
        var parts = nodes.named.map { item in
            let name = item.source.displayLabel(locale: locale)
            return item.count.map { part(name, $0) } ?? name
        }
        if let own = nodes.own { parts.append(part(ClashCopy.string(for: .copy("Custom Nodes"), locale: locale), own)) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                Text(clash: title).font(.headline)
                Text(verbatim: sources).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("newcomer.nodes")
             
            .listRowSeparator(.hidden)
            Button(action: use) {
                Text("Create Profile with These Nodes").frame(maxWidth: .infinity)
            }
            .clashPrimaryActionButtonStyle()
            .controlSize(.large)
            .accessibilityIdentifier("newcomer.use-nodes")
        }
    }
}

extension View {
     
     
    func newcomerWizard(_ home: NewcomerHomeModel) -> some View { modifier(NewcomerWizard(home: home)) }
}

private struct NewcomerWizard: ViewModifier {
    @ObservedObject var home: NewcomerHomeModel
    func body(content: Content) -> some View {
        content.clashProductModal(isPresented: $home.showsWizard, role: .page) {
            ConfigurationCreationAdapter(model: home.profiles, takesEveryNode: true)
        }
    }
}
