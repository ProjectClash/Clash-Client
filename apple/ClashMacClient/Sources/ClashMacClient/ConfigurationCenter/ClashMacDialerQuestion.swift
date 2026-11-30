import ClashClientKit
import ClashClientUI
import Foundation
import SwiftUI

 
 
 
 
 
 
 
 
 
 
 
@MainActor
public final class ClashMacDialerQuestion: ObservableObject {
     
    @Published public private(set) var missing: ConfigurationDialerReach.Missing?
     
    @Published public private(set) var checking = false
     
    private var asks = 0

    public init() {}

     
     
     
     
    public func ask(_ check: (@MainActor () async -> ConfigurationDialerReach.Missing?)?,
                    current: @escaping @MainActor () -> Bool = { true },
                    proceed: @escaping @MainActor () -> Void) {
        guard let check else { return proceed() }
        asks += 1
        let ask = asks
        checking = true
        Task { @MainActor in
            let found = await check()
            guard ask == asks else { return }
            checking = false
            guard current() else { return }
            if let found { missing = found } else { proceed() }
        }
    }

     
     
     
     
     
     
    public func askLatest(_ check: @escaping @MainActor () async -> ConfigurationDialerReach.Missing?,
                          again: Bool = false) {
        guard !reading else { return waiting = check }
        guard !again else { return }
        reading = true
        Task { @MainActor in
            var found = await check()
            while let next = waiting {
                waiting = nil
                found = await next()
            }
            reading = false
            if let found { missing = found }
        }
    }

     
    private var reading = false
    private var waiting: (@MainActor () async -> ConfigurationDialerReach.Missing?)?

     
     
     
    public func answer(_ question: ConfigurationDialerReach.Missing, adding: Bool) -> String? {
        if missing == question { missing = nil }
        return adding ? question.sourceID : nil
    }

     
    public func dismiss() {
        missing = nil
    }
}

 
 
 
 
 
public enum ClashMacDialerReachRead {
     
     
     
    public static func firstMissing(for draft: ConfigurationCreationDraft,
                                    store: ConfigurationLibraryStore?) async -> ConfigurationDialerReach.Missing? {
        guard let store, !draft.selectedSourceIDs.isEmpty else { return nil }
        let selected = draft.selectedSourceIDs
        let scoped = Set(draft.nodeScopes?.keys.map { $0 } ?? [])
        let staged = Dictionary(draft.newSources.map { ($0.record.id, $0.documentJSON) }, uniquingKeysWith: { first, _ in first })
        return await Task.detached(priority: .userInitiated) { () -> ConfigurationDialerReach.Missing? in
            guard let snapshot = try? store.snapshot() else { return nil }
            let listed = Dictionary(snapshot.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            return ConfigurationDialerReach.firstMissing(selected: selected, library: others(snapshot), skipping: scoped) { id in
                staged[id] ?? listed[id].flatMap { try? store.payload(.init($0)).documentJSON }
            }
        }.value
    }

     
     
     
     
    public static func firstMissing(picked: [String], profileID: String,
                                    store: ConfigurationLibraryStore?) async -> ConfigurationDialerReach.Missing? {
        await read(picked: picked, profileID: profileID, store: store, asksOriginal: true)
    }

     
     
     
     
    public static func doorFirstMissing(picked: [String], profileID: String,
                                        store: ConfigurationLibraryStore?) async -> ConfigurationDialerReach.Missing? {
        await read(picked: picked, profileID: profileID, store: store, asksOriginal: false)
    }

    private static func read(picked: [String], profileID: String, store: ConfigurationLibraryStore?,
                             asksOriginal: Bool) async -> ConfigurationDialerReach.Missing? {
        guard let store, !picked.isEmpty else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> ConfigurationDialerReach.Missing? in
            guard let snapshot = try? store.snapshot() else { return nil }
            let recipe = snapshot.recipes.first { $0.id == profileID }
            if !asksOriginal, recipe?.preservesOriginal == true { return nil }
            let pinned = Dictionary((recipe?.sources ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let listed = Dictionary(snapshot.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let scoped = Set(recipe?.nodeScopes?.keys.map { $0 } ?? [])
            return ConfigurationDialerReach.firstMissing(selected: picked, library: others(snapshot), skipping: scoped) { id in
                (pinned[id] ?? listed[id].map { ConfigurationSourceVersion($0) }).flatMap { try? store.payload($0).documentJSON }
            }
        }.value
    }

     
    private static func others(_ snapshot: ConfigurationLibrarySnapshot) -> [String] {
        snapshot.sources.filter { $0.suppliesNodes && $0.isListedInLibrary }.map(\.id)
    }
}

 
 
 
 
 
 
@MainActor
public final class ClashMacUseForDialers: ObservableObject {
     
    public struct Question: Identifiable, Equatable {
        public let profileID: String
         
         
        public let pending: [String]
        public let missing: ConfigurationDialerReach.Missing
         
        public let sourceName: String
        public var id: String { [profileID, missing.node, missing.sourceID].joined(separator: "\u{1F}") }
    }

    @Published public private(set) var question: Question?

     
     
    private struct Door {
        let profileID: String
        let current: @MainActor () -> [String]
        let check: @MainActor ([String]) async -> ConfigurationDialerReach.Missing?
        let name: @MainActor (String) -> String?
        let write: @MainActor ([String]) -> Void
    }

    private var door: Door?
     
    private var reading = false
     
     
    private var waiting: [(pending: [String], door: Door)] = []

    public init() {}

     
     
     
     
    public func turnOn(_ pending: [String], profileID: String,
                       current: @escaping @MainActor () -> [String],
                       check: @escaping @MainActor ([String]) async -> ConfigurationDialerReach.Missing?,
                       name: @escaping @MainActor (String) -> String?,
                       write: @escaping @MainActor ([String]) -> Void) {
        let door = Door(profileID: profileID, current: current, check: check, name: name, write: write)
        guard question == nil, !reading else { return waiting.append((pending, door)) }
        ask(pending, door)
    }

     
     
     
     
    private func ask(_ pending: [String], _ door: Door) {
        var picked = pending
        for id in door.current() where !picked.contains(id) { picked.append(id) }
        reading = true
        Task { @MainActor in
            let found = await door.check(picked)
            self.reading = false
            guard let found, let source = door.name(found.sourceID) else {
                if !pending.isEmpty { door.write(pending) }
                return self.next()
            }
            self.door = door
            self.question = Question(profileID: door.profileID, pending: pending, missing: found, sourceName: source)
        }
    }

     
    private func next() {
        guard question == nil, !reading, !waiting.isEmpty else { return }
        let (pending, door) = waiting.removeFirst()
        ask(pending, door)
    }

     
     
     
     
     
     
    public func answer(_ question: Question, adding: Bool) { settle(question, adding: adding) }

    private func settle(_ question: Question, adding: Bool) {
        guard self.question == question, let door else { return }
        self.question = nil
        self.door = nil
        if adding { return ask(question.pending + [question.missing.sourceID], door) }
        if !question.pending.isEmpty { door.write(question.pending) }
        next()
    }
}

 
 
public struct ClashMacUseForDialersAlert: ViewModifier {
    @ObservedObject var dialers: ClashMacUseForDialers
    @Environment(\.scenePhase) private var scenePhase

    public init(dialers: ClashMacUseForDialers) { self.dialers = dialers }

    public func body(content: Content) -> some View {
         
         
         
         
        content.alert(Text(clash: text), isPresented: Binding(
            get: { dialers.question != nil && scenePhase == .active }, set: { _ in }),
            presenting: dialers.question) { question in
            Button { dialers.answer(question, adding: true) } label: { Text(clash: .copy("Add Its Nodes")) }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("configuration-center.dialer.add")
            Button { dialers.answer(question, adding: false) } label: { Text(clash: .copy("Don’t Add Its Nodes")) }
                .accessibilityIdentifier("configuration-center.dialer.skip")
        }
    }

    private var text: ClashDisplayText {
        guard let question = dialers.question else { return .verbatim("") }
        return .format("“%@” only works through a node in “%@”. Add the nodes from “%@” too?",
                       [question.missing.node, question.sourceName, question.sourceName])
    }
}
