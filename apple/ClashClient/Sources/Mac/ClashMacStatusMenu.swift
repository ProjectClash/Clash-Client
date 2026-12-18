import AppKit
import Combine
import ClashClientUI
import ClashMacClient

 
 
 
 
 
 
struct ClashMacStatusMenuSnapshot: Equatable {
    var phase: AppleClientConnectionPhase
    var primaryIntent: AppleClientConnectionIntent?
    var outboundMode: AppleClientOutboundMode
    var selectedRouteName: String?
    var proxies: ClashMacMenuProxyCatalog
    var showsSpeedInMenuBar: Bool
    var hidesDockIcon: Bool
    var upLine: String
    var downLine: String
     
     
    var offersQuitLeavingTunnel: Bool
     
     
     
    var offersShellCommand: Bool
    var offersExternalShellCommand: Bool
     
     
     
    var prefersLoopbackShellCommand: Bool
     
     
     
    var speedIsPaused = false
     
     
     
    var runsPreviousRevision = false
     
    var runningPreviousProfileName: String?
     
     
    var profiles: [ClashMacMenuProfile] = []
}

 
 
struct ClashMacMenuProfile: Equatable {
    let id: String
    let label: String
    let isCurrent: Bool

     
     
    static func list(_ profiles: [Profile], activeID: String?) -> [ClashMacMenuProfile] {
        ProfileCenterPolicy.catalog(profiles).map {
            ClashMacMenuProfile(id: $0.id, label: $0.label, isCurrent: $0.id == activeID)
        }
    }
}

 
 
struct ClashMacStatusMenuActions {
    var primary: () -> Void = {}
    var cancelStart: () -> Void = {}
    var setOutboundMode: (AppleClientOutboundMode) -> Void = { _ in }
     
    var selectProfile: (_ id: String) -> Void = { _ in }
    var select: (_ group: String, _ member: String) -> Void = { _, _ in }
     
     
     
    var testGroup: (_ group: String) -> Bool = { _ in false }
     
     
    var openGroup: (_ group: String) -> Void = { _ in }
     
     
     
    var currentMember: (_ group: String) -> String? = { _ in nil }
    var setShowsSpeedInMenuBar: (Bool) -> Void = { _ in }
    var setHidesDockIcon: (Bool) -> Void = { _ in }
    var openSettings: () -> Void = {}
    var openApp: () -> Void = {}
    var quitLeavingTunnel: () -> Void = {}
    var quit: () -> Void = {}
     
     
    var copyShellCommand: (_ externalIP: Bool) -> Void = { _ in }

    static let none = ClashMacStatusMenuActions()
}

 
 
 
final class ClashMacMenuRowAction: NSObject {
    private let perform: () -> Void

    init(_ perform: @escaping () -> Void) {
        self.perform = perform
    }

    @objc func fire(_ sender: Any?) {
        perform()
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
@MainActor
enum ClashMacStatusMenuBuilder {
    static func makeMenu(
        _ snapshot: ClashMacStatusMenuSnapshot,
        actions: ClashMacStatusMenuActions,
        locale: Locale = .current,
        showsIconImages: Bool? = nil
    ) -> NSMenu {
        let menu = plainMenu()

        func copy(_ key: String) -> String {
            ClashCopy.string(key, locale: locale)
        }

         
         
         
        menu.addItem(row(copy("Open Clash"), actions.openApp))
        menu.addItem(.separator())

        if snapshot.runsPreviousRevision {
            let notice = label(snapshot.runningPreviousProfileName.map {
                ClashCopy.format("Still running %@", locale: locale, $0)
            } ?? copy("Still running the previous version"))
            notice.setAccessibilityIdentifier("menu-bar.previous-revision")
            menu.addItem(notice)
            menu.addItem(.separator())
        }

         
         
         
         
        switch ClashMacMenuPrimaryRow.resolve(
            phase: snapshot.phase,
            intent: snapshot.primaryIntent
        ) {
        case .intent(let intent):
            menu.addItem(row(copy(intent.toolbarTitle), actions.primary))
        case .cancelStart:
            menu.addItem(row(copy("Cancel"), identifier: "menu-bar.cancel-start", actions.cancelStart))
        case .none:
            menu.addItem(label(copy(snapshot.phase.statusTitle)))
        }

         
         
         
         
         
         
        let mode = ClashMacTrailingMenuItem(title: copy("Mode"))
        mode.setAccessibilityIdentifier("menu-bar.outbound-mode")
        setTrailing(copy(snapshot.outboundMode.menuTitle), on: mode)
        let modes = plainMenu()
        for candidate in AppleClientOutboundMode.allCases {
            modes.addItem(row(
                copy(candidate.menuTitle),
                state: candidate == snapshot.outboundMode ? .on : .off
            ) { actions.setOutboundMode(candidate) })
        }
        mode.submenu = modes
        menu.addItem(mode)

         
         
        if !snapshot.profiles.isEmpty {
            let profile = ClashMacTrailingMenuItem(title: copy("Profile"))
            profile.setAccessibilityIdentifier("menu-bar.profile")
            if let current = snapshot.profiles.first(where: \.isCurrent) {
                 
                 
                setTrailing(
                    ClashMacMenuRowMetrics.middleTruncated(
                        current.label, width: ClashMacMenuRowMetrics.groupNameCap, font: ClashMacMenuRowMetrics.trailingFont),
                    on: profile, spoken: current.label)
            }
            let choices = plainMenu()
            for candidate in snapshot.profiles {
                let choice = row(
                    ClashMacMenuRowMetrics.middleTruncated(candidate.label, width: ClashMacMenuRowMetrics.memberCap),
                    state: candidate.isCurrent ? .on : .off
                ) { actions.selectProfile(candidate.id) }
                choice.setAccessibilityTitle(candidate.label)
                choices.addItem(choice)
            }
            profile.submenu = choices
            menu.addItem(profile)
        }

        if let route = snapshot.selectedRouteName {
             
            menu.addItem(label(ClashMacMenuRowMetrics.middleTruncated(route, width: ClashMacMenuRowMetrics.routeNameCap)))
        }

         
         
         
         
         
         
         
         
        let connected = snapshot.phase == .connected
        let justConnected = connected && !Self.lastBuiltConnected
        Self.lastBuiltConnected = connected
        if !snapshot.proxies.groups.isEmpty {
            menu.addItem(.separator())
            let drawsImages = showsIconImages ?? Self.proxiesPageDrawsIconImages()
            for group in snapshot.proxies.groups {
                let item = ClashMacTrailingMenuItem(title: group.name)
                item.setAccessibilityIdentifier("menu-bar.proxy-group")
                setGroupTitle(group, on: item, showsIconImages: drawsImages, forgetsRefusal: justConnected)
                if group.isEmpty {
                     
                    setTrailing(copy("No nodes"), on: item)
                    item.isEnabled = false
                    menu.addItem(item)
                    continue
                }
                 
                item.nodeSourceLabels = group.nodeSourceLabels
                setGroupTrailing(
                    member: group.checked, reading: group.checked.map(group.orderReading(of:)), on: item,
                    reserving: reservedTrailingWidth(group, live: actions.currentMember(group.name)))
                let submenu = plainMenu()
                let lazy = ClashMacProxySubmenuController(
                    group: { group }, actions: actions, locale: locale
                )
                submenu.delegate = lazy
                 
                item.representedObject = lazy
                item.submenu = submenu
                menu.addItem(item)
            }
        }

         
         
         
         
         
        menu.addItem(.separator())
        if snapshot.prefersLoopbackShellCommand {
            let loopback = row(
                copy("Copy Shell Command (127.0.0.1)"),
                identifier: "menu-bar.copy-shell-command-loopback"
            ) { actions.copyShellCommand(false) }
            loopback.isEnabled = snapshot.offersShellCommand
            menu.addItem(loopback)
        } else {
            let external = snapshot.offersExternalShellCommand
            let line = row(
                copy("Copy Shell Command"),
                identifier: "menu-bar.copy-shell-command"
            ) { actions.copyShellCommand(external) }
            line.isEnabled = snapshot.offersShellCommand
            menu.addItem(line)
        }

         
         
        menu.addItem(.separator())
        menu.addItem(row(
            copy("Show Speed in Menu Bar"),
            identifier: "menu-bar.shows-speed",
            state: snapshot.showsSpeedInMenuBar ? .on : .off
        ) { actions.setShowsSpeedInMenuBar(!snapshot.showsSpeedInMenuBar) })
        menu.addItem(row(
            copy("Hide Dock Icon"),
            identifier: "menu-bar.hides-dock-icon",
            state: snapshot.hidesDockIcon ? .on : .off
        ) { actions.setHidesDockIcon(!snapshot.hidesDockIcon) })
        if !snapshot.showsSpeedInMenuBar, !snapshot.speedIsPaused {
            menu.addItem(label(snapshot.upLine))
            menu.addItem(label(snapshot.downLine))
        }

         
        menu.addItem(.separator())
        menu.addItem(row(copy("Settings…"), identifier: "menu-bar.settings", actions.openSettings))

         
        menu.addItem(.separator())
        if snapshot.offersQuitLeavingTunnel {
            menu.addItem(row(
                copy("Quit (Leave VPN Active)"),
                identifier: "menu-bar.quit-leaving-tunnel",
                actions.quitLeavingTunnel
            ))
        }
        menu.addItem(row(copy("Quit Clash"), identifier: "menu-bar.quit", actions.quit))
         
        layOutTrailing(menu)
        return menu
    }

     
     
    private static func plainMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        return menu
    }

     

     
    static func readingSuffix(_ reading: ClashProxyLatencyState?) -> String {
        let text = reading.map(ClashMacMenuRowModel.latencyText) ?? ""
        return text.isEmpty ? "" : "  \(text)"
    }

    private static func trailingWidth(_ text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: ClashMacMenuRowMetrics.trailingFont]).width
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    static func reservedTrailingWidth(_ group: ClashMacMenuProxyCatalog.Group, live: String? = nil) -> CGFloat {
        let held = group.latency.values.compactMap { state -> Int? in
            if case .measured(let milliseconds) = state { return milliseconds } else { return nil }
        }.max() ?? 0
        let digits = max(4, String(held).count)
        let attributes: [NSAttributedString.Key: Any] = [.font: ClashMacMenuRowMetrics.trailingFont]
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: attributes).width }
        let reading = width(readingSuffix(.measured(milliseconds: Int(String(repeating: "8", count: digits)) ?? 8_888)))
        let picked = [group.checked, live].compactMap { $0 }
        let members = group.pinsOnRepick ? group.members + picked : picked
        var widest: CGFloat = 0
        for member in members {
            widest = max(widest, width(group.title(of: member)))
            if widest + reading >= ClashMacMenuRowMetrics.menuWidthCap { break }
        }
        return widest == 0 ? 0 : widest + reading
    }

     
     
    static func setTrailing(_ text: String, on item: NSMenuItem, spoken: String? = nil) {
        guard let row = item as? ClashMacTrailingMenuItem else { return }
        row.plain = text
        row.spokenPlain = spoken
        row.reserved = trailingWidth(text)
        row.compose()
    }

     
     
     
     
     
    static func setGroupTrailing(
        member: String?, reading: ClashProxyLatencyState?, on item: NSMenuItem, reserving reserved: CGFloat? = nil
    ) {
        guard let row = item as? ClashMacTrailingMenuItem else { return }
        row.member = member
        row.reading = reading
        if let reserved { row.reserved = reserved }
        row.compose()
    }

     
     
    static func setName(_ name: NSAttributedString, on item: NSMenuItem) {
        guard let row = item as? ClashMacTrailingMenuItem else {
            item.attributedTitle = name
            return
        }
        row.name = name
        row.compose(rewriting: true)
    }

     
     
     
     
     
     
     
     
     
     
    static func layOutTrailing(_ menu: NSMenu) {
        let rows = menu.items.compactMap { $0 as? ClashMacTrailingMenuItem }
        guard !rows.isEmpty else { return }
        let needed = rows.map { $0.name.size().width + ClashMacMenuRowMetrics.trailingGap + $0.reserved }.max() ?? 0
        let widestOther = menu.items.filter { !($0 is ClashMacTrailingMenuItem) && !$0.isSeparatorItem }.map { item in
            (item.attributedTitle ?? NSAttributedString(string: item.title, attributes: [.font: ClashMacMenuRowMetrics.font])).size().width
        }.max() ?? 0
        func lay(_ stop: CGFloat) {
            for row in rows {
                row.stop = stop
                row.compose(rewriting: true)
            }
        }
        var stop = max(min(needed, ClashMacMenuRowMetrics.menuWidthCap), widestOther).rounded(.up)
        lay(stop)
        let over = menu.size.width - ClashMacMenuRowMetrics.menuWidthCap
        guard over > 0 else { return }
        let widestName = rows.map { $0.name.size().width }.max() ?? 0
        let least = max(widestOther, widestName + ClashMacMenuRowMetrics.trailingGap + ClashMacMenuRowMetrics.leastTrailingRoom)
        stop = max(stop - over, least).rounded(.down)
        lay(stop)
    }

     
     
     
    static func trailingText(member: String?, reading: ClashProxyLatencyState?, room: CGFloat) -> String {
        guard let member, !member.isEmpty else { return "" }
        let suffix = readingSuffix(reading)
        let cut = ClashMacMenuRowMetrics.middleTruncated(
            member, width: room - trailingWidth(suffix), font: ClashMacMenuRowMetrics.trailingFont, keepsTail: true
        )
        return (trailingWidth(cut) < trailingWidth(member) ? cut : member) + suffix
    }

     
     
    enum GroupIcon {
        case text(String)
        case image(NSImage)
    }

     
     
    static var groupIconSide: CGFloat { (ClashMacMenuRowMetrics.pointSize + 2).rounded() }

     
     
     
     
     
    static func groupIcon(_ icon: String?, showsIconImages: Bool) -> GroupIcon? {
        switch ClashProxyGroupIconKind.of(icon) {
        case .emoji(let text):
            return .text(text)
        case .symbol(let symbol):
             
             
            let configuration = NSImage.SymbolConfiguration(pointSize: ClashMacMenuRowMetrics.pointSize, weight: .regular)
                .applying(.init(hierarchicalColor: .secondaryLabelColor))
            let image = symbol.isCustom
                ? NSImage(named: symbol.rawValue)
                : NSImage(systemSymbolName: ClashSymbol.platformName(symbol), accessibilityDescription: nil)
            return image?.withSymbolConfiguration(configuration).map(GroupIcon.image)
        case .remote where showsIconImages:
            return .image(roundedIcon(nil))
        case .remote, .unrecognized, .none:
            return nil
        }
    }

     
     
    static func roundedIcon(_ image: CGImage?) -> NSImage {
        let side = groupIconSide
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let corner = side * ClashClientUI.ClashTheme.Layout.proxyGroupIconCornerRadius
                / ClashClientUI.ClashTheme.Layout.proxyGroupIconSize
            NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner).addClip()
            if let image {
                 
                let scale = min(rect.width / CGFloat(image.width), rect.height / CGFloat(image.height))
                let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                NSGraphicsContext.current?.cgContext.draw(image, in: CGRect(
                    x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                    width: size.width, height: size.height))
            } else {
                NSColor.quaternaryLabelColor.setFill()
                rect.fill()
            }
            return true
        }
    }

     
     
     
     
    static func groupTitle(name: String, icon: GroupIcon? = nil) -> NSAttributedString {
        let font = ClashMacMenuRowMetrics.font
        let title = NSMutableAttributedString()
        switch icon {
        case .text(let text):
             
             
            let icon = ClashMacMenuRowMetrics.middleTruncated(text, width: ClashMacMenuRowMetrics.groupNameCap / 4, font: font)
            title.append(NSAttributedString(string: icon + " ", attributes: [.font: font]))
        case .image(let image):
            let attachment = NSTextAttachment()
            attachment.image = image
             
             
            let side = groupIconSide
            let width = image.size.height > 0 ? (side * image.size.width / image.size.height).rounded() : side
            attachment.bounds = CGRect(x: 0, y: (font.capHeight - side) / 2, width: width, height: side)
            title.append(NSAttributedString(attachment: attachment))
            title.append(NSAttributedString(string: " ", attributes: [.font: font]))
        case nil:
            break
        }
        let room = ClashMacMenuRowMetrics.groupNameCap - title.size().width
        title.append(NSAttributedString(string: ClashMacMenuRowMetrics.middleTruncated(name, width: room, font: font),
                                        attributes: [.font: font]))
        return title
    }

     
     
     
    private static func setGroupTitle(
        _ group: ClashMacMenuProxyCatalog.Group,
        on item: NSMenuItem,
        showsIconImages: Bool,
        forgetsRefusal: Bool
    ) {
        let icon = groupIcon(group.icon, showsIconImages: showsIconImages)
        setName(groupTitle(name: group.name, icon: icon), on: item)
        guard case .remote = ClashProxyGroupIconKind.of(group.icon), showsIconImages, let address = group.icon else { return }
        let name = group.name
         
         
        let key = address.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { @MainActor [weak item] in
            if forgetsRefusal { await ProxyGroupIconStore.shared.forgetRefusal(for: key) }
            let image = await ProxyGroupIconStore.shared.image(for: key)
            guard let item else { return }
             
             
            setName(groupTitle(name: name, icon: image.map { .image(roundedIcon($0)) }), on: item)
        }
    }

     
    private static var lastBuiltConnected = false

     
     
    static func proxiesPageDrawsIconImages() -> Bool {
        (ClashProxiesDisplayPreferences.uiTestOverride() ?? ClashProxiesDisplayPreferences.load()).groupIconImages
    }

     
    private static func label(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private static func row(
        _ title: String,
        identifier: String? = nil,
        state: NSControl.StateValue = .off,
        _ perform: @escaping () -> Void
    ) -> NSMenuItem {
        let target = ClashMacMenuRowAction(perform)
        let item = NSMenuItem(
            title: title,
            action: #selector(ClashMacMenuRowAction.fire(_:)),
            keyEquivalent: ""
        )
        item.target = target
        item.representedObject = target
        item.state = state
        if let identifier {
            item.setAccessibilityIdentifier(identifier)
        }
        return item
    }
}

extension AppleClientConnectionPhase {
     
     
     
    var statusTitle: String {
        switch self {
        case .disconnected: "Disconnected"
        case .preparing: "STARTING"
        case .connected: "Connected"
        case .disconnecting: "STOPPING"
        case .unavailable: "Unavailable"
        }
    }
}

extension AppleClientConnectionIntent {
    var toolbarTitle: String {
        switch self {
        case .connect: "START"
        case .disconnect: "STOP"
        case .installConfiguration: "Set Up"
        case .activateSystemExtension: "Activate"
        case .updateSystemExtension: "Update"
        }
    }
}

extension AppleClientOutboundMode {
    var menuTitle: String {
        switch self {
        case .global: "Global"
        case .rule: "Rule (Mode)"
        case .direct: "Direct"
        }
    }
}

 
 
@MainActor
final class ClashMacMenuProfileSwitch {
    enum Failure: Equatable {
         
        case refused(ConfigurationFailure)
         
        case kept(String)
         
        case notStarted(String)
    }

    enum Ending: Equatable {
        case switched
         
        case superseded
        case failed(Failure)
    }

    private let profiles: ProfilesViewModel
     
    private var last = 0
    private var lastID: String?
     
     
    private var lostSaid: UInt64?

    init(profiles: ProfilesViewModel) {
        self.profiles = profiles
    }

     
     
     
    func says(_ profileID: String?) -> Bool {
        profileID != nil && profileID == lastID
    }

     
     
     
    func pick(_ id: String) async -> Ending? {
        guard let profile = profiles.profiles.first(where: { $0.id == id }) else { return nil }
        let before = profiles.activeProfileID
        let back = goesBack(to: id)
        guard id != before || back else { return nil }
        last &+= 1
        let mine = last
        lastID = id
        defer { if mine == last { lastID = nil } }
         
         
        var heard: Failure?
        let refusals = profiles.failureSerial
        let applies = profiles.lastTunnelApply.sequence
        func hear() {
            if case .notStarted? = heard { return }
            let applied = profiles.lastTunnelApply
            if profiles.failureSerial != refusals, let refused = profiles.refusedActivation, refused.profileID == id {
                heard = .refused(refused.failure)
            } else if applied.sequence != applies, applied.sequence != lostSaid, applied.profileID == id {
                heard = Self.failure(of: applied.outcome)
                if case .notStarted? = heard { lostSaid = applied.sequence }
            }
        }
        let hearing = profiles.$busyProfileID.sink { busy in if busy == nil { hear() } }
        defer { hearing.cancel() }
        _ = await ask(for: profile, goingBack: back)
         
         
        while profiles.isAwaitedActivationInFlight, !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
            await profiles.waitForPendingActivation()
        }
        hear()
         
        let inUse = profiles.activeProfileID
        return Self.ending(heard: heard, isLast: mine == last && (inUse == id || inUse == before), isInUse: inUse == id)
    }

     
     
     
    private func goesBack(to id: String) -> Bool {
        id == profiles.activeProfileID && profiles.isAwaitedActivationInFlight
            && (profiles.busyProfileID != id || (lastID ?? id) != id)
    }

     
     
     
     
    func select(_ profile: Profile) async -> Bool {
        await ask(for: profile, goingBack: goesBack(to: profile.id))
    }

    private func ask(for profile: Profile, goingBack: Bool) async -> Bool {
        guard goingBack else { return await profiles.selectAndWait(profile) }
        guard !profiles.isActivating else { return await profiles.selectAndWait(profile, force: true) }
         
         
        profiles.startActivation(profile, applyToTunnel: false, preferCachedSource: true, runtimeCarriesChange: true)
        return true
    }

     
     
     
    static func ending(heard: Failure?, isLast: Bool, isInUse: Bool) -> Ending {
        switch heard {
        case .notStarted(let words)?: return .failed(.notStarted(words))
        case .refused(let failure)? where isLast: return .failed(.refused(failure))
        case .kept(let words)? where isLast && isInUse: return .failed(.kept(words))
        default: return isLast && isInUse ? .switched : .superseded
        }
    }

     
     
    static func failure(of outcome: TunnelApplyOutcome?) -> Failure? {
        switch outcome {
        case .keptRunning(let reason)?: return .kept(reason)
        case .failed(let reason)?: return .notStarted(reason)
        case .applied?, .restarted?, .savedForNext?, .pending?, nil: return nil
        }
    }
}

extension ClashMacMenuProfileSwitch.Failure {
     
    func presentation(for label: String, locale: Locale) -> ClashFeedbackPresentation {
        switch self {
        case .refused(let failure):
            return ClashMacFeedbackSentences.couldNotSwitch(
                to: label, reason: ProfileSwitchAlertFailure(failure, locale: locale).messageText, id: "menu.profile")
        case .kept(let words):
             
             
            let reason = ConfigurationRefusalReason.reading(words)
            return ClashMacFeedbackSentences.couldNotSwitch(
                to: label, reason: reason.isRecognized ? reason.alertMessage(locale: locale) : words, id: "menu.profile")
        case .notStarted(let words):
             
            return .error(title: .copy("Connection failed"),
                          message: ProfilesViewModel.statusLine(label: label, outcome: .failed(words)),
                          accessibilityIdentifier: "feedback.menu.profile.failed")
        }
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
@MainActor
final class ClashMacStatusMenuController: NSObject, NSMenuDelegate {
    let menu = NSMenu()

    private let snapshot: () -> ClashMacStatusMenuSnapshot
    private let actions: ClashMacStatusMenuActions
    private let locale: Locale
    private let optionIsHeld: () -> Bool
    private let tunnelIsUp: () -> Bool
    private let latency: AnyPublisher<[String: [String: ClashProxyLatencyState]], Never>?
    private let testing: AnyPublisher<Bool, Never>?
    private let listenerUpdates: AnyPublisher<Void, Never>?
    private var listening: Set<AnyCancellable> = []

     
     
    var isListening: Bool { !listening.isEmpty }
     
     
    var onOpen: (() -> Void)?
    var onClose: (() -> Void)?
     
     
    private var latestLatency: [String: [String: ClashProxyLatencyState]] = [:]

    init(
        snapshot: @escaping () -> ClashMacStatusMenuSnapshot,
        actions: ClashMacStatusMenuActions,
        locale: Locale = .current,
        optionIsHeld: @escaping () -> Bool = { NSEvent.modifierFlags.contains(.option) },
        tunnelIsUp: @escaping () -> Bool = { false },
        latency: AnyPublisher<[String: [String: ClashProxyLatencyState]], Never>? = nil,
        testing: AnyPublisher<Bool, Never>? = nil,
        listenerUpdates: AnyPublisher<Void, Never>? = nil
    ) {
        self.snapshot = snapshot
        self.actions = actions
        self.locale = locale
        self.optionIsHeld = optionIsHeld
        self.tunnelIsUp = tunnelIsUp
        self.latency = latency
        self.testing = testing
        self.listenerUpdates = listenerUpdates
        super.init()
        menu.autoenablesItems = false
        menu.delegate = self
    }

     
     
     
     
     
     
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu.items.isEmpty else { return }
        var current = snapshot()
        current.offersQuitLeavingTunnel = optionIsHeld() && tunnelIsUp()
         
        current.prefersLoopbackShellCommand = optionIsHeld()
        let built = ClashMacStatusMenuBuilder.makeMenu(current, actions: actions, locale: locale)
        for item in built.items {
            built.removeItem(item)
            menu.addItem(item)
            if let submenu = item.representedObject as? ClashMacProxySubmenuController,
               let name = submenu.groupName {
                submenu.latestReadings = { [weak self] in self?.latestLatency[name] }
            }
        }
    }

     
     
     
    func menuWillOpen(_ menu: NSMenu) {
        onOpen?()
         
         
         
         
        if let container = ClashAppIdentifiers.appGroupContainer, ModuleEngineReadinessSource.observesInThisProcess {
            ModuleEngineReadinessSource.shared(container).scheduleRecheck()
        }
        listening.removeAll()
        listenerUpdates?
            .sink { [weak self] in self?.refreshCopyCommand() }
            .store(in: &listening)
         
        if listenerUpdates != nil { refreshCopyCommand() }
        latency?
            .sink { [weak self] latency in self?.apply(latency: latency) }
            .store(in: &listening)
        testing?
            .sink { [weak self] isTesting in self?.setTesting(isTesting) }
            .store(in: &listening)
    }

    private func refreshCopyCommand() {
        guard let item = menu.items.first(where: {
            ["menu-bar.copy-shell-command", "menu-bar.copy-shell-command-loopback"].contains($0.accessibilityIdentifier())
        }) else { return }
        let current = snapshot()
        let external = item.accessibilityIdentifier() != "menu-bar.copy-shell-command-loopback"
            && current.offersExternalShellCommand
        let copy = actions.copyShellCommand
        let target = ClashMacMenuRowAction { copy(external) }
        item.target = target
        item.representedObject = target
        item.isEnabled = current.offersShellCommand
    }

     
     
     
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        for case let row as ClashMacTrailingMenuItem in menu.items {
            row.isUnderHighlight = row === item
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        listening.removeAll()
        latestLatency = [:]
        menu.removeAllItems()
        onClose?()
    }

     
     
     
     
    func apply(latency: [String: [String: ClashProxyLatencyState]]) {
        latestLatency = latency
        for item in menu.items {
            guard let submenu = item.representedObject as? ClashMacProxySubmenuController,
                  let name = submenu.groupName else { continue }
            submenu.apply(latency: latency[name] ?? [:])
             
             
             
            let member = actions.currentMember(name) ?? submenu.checkedName
            if let member, let fresh = latency[name]?[member], fresh != .testing {
                ClashMacStatusMenuBuilder.setGroupTrailing(member: member, reading: fresh, on: item)
            }
        }
    }

     
    func setTesting(_ isTesting: Bool) {
        for item in menu.items {
            (item.representedObject as? ClashMacProxySubmenuController)?.setTesting(isTesting)
        }
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
@MainActor
enum ClashMacStatusItemLabel {
     
     
    static let dimmedCatAlpha: CGFloat = 0.5

    static func image(
        showsSpeed: Bool, upLine: String, downLine: String, tunnelIsUp: Bool, mode: AppleClientOutboundMode
    ) -> NSImage? {
        let catAlpha: CGFloat = tunnelIsUp ? 1 : dimmedCatAlpha
        guard let cat = NSImage(named: asset(of: mode).rawValue) else { return nil }
        if showsSpeed,
           let drawn = ClashMacMenuBarSpeed.menuBarImage(cat: cat, upLine: upLine, downLine: downLine, catAlpha: catAlpha) {
            drawn.isTemplate = true
            return drawn
        }
         
         
        cat.isTemplate = true
        if catAlpha == 1 { return cat }
        let dimmed = NSImage(size: cat.size, flipped: false) { rect in
            cat.draw(in: rect, from: .zero, operation: .sourceOver, fraction: catAlpha)
            return true
        }
        dimmed.isTemplate = true
        return dimmed
    }

     
     
    private static func asset(of mode: AppleClientOutboundMode) -> ClashMacAsset {
        switch mode {
        case .rule: ClashMacAsset.menuBarTemplate
        case .global: ClashMacAsset.menuBarGlobal
        case .direct: ClashMacAsset.menuBarDirect
        }
    }

     
    static func accessibilityLabel(
        showsSpeed: Bool, upLine: String, downLine: String, mode: AppleClientOutboundMode, locale: Locale
    ) -> String {
        let name = ["Clash", ClashCopy.string("Mode", locale: locale), ClashCopy.string(mode.menuTitle, locale: locale)]
            .joined(separator: ", ")
        return showsSpeed ? "\(name) — \(upLine), \(downLine)" : name
    }
}

 
 
 
 
struct ClashMacStatusItemMode: Equatable {
    private(set) var mode = AppleClientOutboundMode.rule
    private(set) var locale = Locale.current

     
     
     
    mutating func hear(_ known: Profile.OutboundMode?, locale: Locale) -> Bool {
        let before = self
        mode = known.flatMap { AppleClientOutboundMode(rawValue: $0.rawValue) } ?? mode
        self.locale = locale
        return self != before
    }
}

extension ClashMacStatusMenuSnapshot {
     
    static let empty = ClashMacStatusMenuSnapshot(
        phase: .unavailable,
        primaryIntent: nil,
        outboundMode: .rule,
        selectedRouteName: nil,
        proxies: ClashMacMenuProxyCatalog(groups: []),
        showsSpeedInMenuBar: false,
        hidesDockIcon: false,
        upLine: "",
        downLine: "",
        offersQuitLeavingTunnel: false,
        offersShellCommand: false,
        offersExternalShellCommand: false,
        prefersLoopbackShellCommand: false
    )
}



 
 
 
 
 
 
 
 
 
 
 
 
 
 
@MainActor
final class ClashMacTrailingMenuItem: NSMenuItem {
     
    let spokenName: String
    var name: NSAttributedString
    var plain: String?
    var spokenPlain: String?
     
     
    var member: String?
     
     
    var nodeSourceLabels: [String: String] = [:]
     
     
     
    var memberTitle: String? {
        member.map { ClashMacMenuProxyCatalog.title(of: $0, sourceLabels: nodeSourceLabels) }
    }
    var reading: ClashProxyLatencyState?
     
    var reserved: CGFloat = 0
     
    var stop: CGFloat = 0
    var isUnderHighlight = false {
        didSet { if isUnderHighlight != oldValue { compose(rewriting: true) } }
    }

    init(title: String) {
        spokenName = title
        name = NSAttributedString(string: title, attributes: [.font: ClashMacMenuRowMetrics.font])
        super.init(title: title, action: nil, keyEquivalent: "")
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("not archived")
    }

     
    var trailingText: String {
        if let plain { return plain }
        let room = stop - ClashMacMenuRowMetrics.trailingGap - name.size().width
        return ClashMacStatusMenuBuilder.trailingText(member: memberTitle, reading: reading, room: room)
    }

    func compose(rewriting: Bool = false) {
         
        guard stop > 0 else {
            attributedTitle = name
            return
        }
        let text = trailingText
         
        let spokenTrailing = spokenPlain ?? plain ?? ((memberTitle ?? "") + ClashMacStatusMenuBuilder.readingSuffix(reading))
        setAccessibilityTitle(spokenTrailing.isEmpty ? spokenName : "\(spokenName), \(spokenTrailing)")
         
        if !rewriting, attributedTitle?.string == name.string + (text.isEmpty ? "" : "\t" + text) { return }
        guard !text.isEmpty else {
            attributedTitle = name
            return
        }
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .right, location: stop)]
        style.lineBreakMode = .byClipping
        let title = NSMutableAttributedString(attributedString: name)
        let font = ClashMacMenuRowMetrics.trailingFont
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
             
            .baselineOffset: (ClashMacMenuRowMetrics.font.capHeight - font.capHeight) / 2,
        ]
         
         
        if isEnabled, !isUnderHighlight { attributes[.foregroundColor] = NSColor.secondaryLabelColor }
        title.append(NSAttributedString(string: "\t" + text, attributes: attributes))
        title.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: title.length))
        attributedTitle = title
    }
}

 

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
enum ClashMacStatusMenuSpace {
    struct Window: Equatable {
        var ownerPID: pid_t
        var ownerName: String
        var layer: Int
         
        var bounds: CGRect
         
         
        var stackedCount = 1
        var tallestStackedHeight: CGFloat?
    }

     
     
    static let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow))

     
    static let splitGap: CGFloat = 24

     
     
     
     
     
     
    static func coveringWindow(
        policy: NSApplication.ActivationPolicy,
        appIsActive: Bool,
        display: CGRect,
        topAllowance: CGFloat,
        windows: [Window]?,
        ownPID: pid_t,
        desktopOwnerPID: pid_t?
    ) -> Window? {
        guard policy == .regular, !appIsActive, let windows, !display.isEmpty else { return nil }
        let slack: CGFloat = 1
        let desktopShown = windows.contains { window in
            window.layer == desktopLevel && window.ownerPID == desktopOwnerPID
                && window.bounds.insetBy(dx: -slack, dy: -slack).contains(display)
        }
        guard !desktopShown else { return nil }
         
         
         
         
        let onThisDisplay = windows.filter { window in
            window.layer == 0 && window.ownerPID != ownPID
                && display.insetBy(dx: -slack, dy: -slack).contains(window.bounds)
        }
        let tall = stacked(onThisDisplay, slack: slack).filter { window in
            let b = window.bounds
            return abs(b.maxY - display.maxY) <= slack && b.minY - display.minY <= max(0, topAllowance) + slack
                && (window.tallestStackedHeight ?? b.height) >= display.height * stackedContentShare
        }
         
         
         
        var reach = display.minX
        for window in tall.sorted(by: { $0.bounds.minX < $1.bounds.minX }) {
            guard window.bounds.minX - reach <= (reach == display.minX ? slack : splitGap) else { break }
            reach = max(reach, window.bounds.maxX)
        }
        guard display.maxX - reach <= slack, let first = tall.max(by: { $0.bounds.width < $1.bounds.width }) else { return nil }
        return first
    }

     
     
     
     
     
     
     
    static func stacked(_ windows: [Window], slack: CGFloat) -> [Window] {
        var joined: [Window] = []
        for window in windows.sorted(by: { $0.bounds.minY < $1.bounds.minY }) {
            if let index = joined.firstIndex(where: { group in
                group.ownerPID == window.ownerPID
                    && abs(group.bounds.minX - window.bounds.minX) <= slack
                    && abs(group.bounds.maxX - window.bounds.maxX) <= slack
                    && window.bounds.minY <= group.bounds.maxY + slack
            }) {
                let tallest = max(joined[index].tallestStackedHeight ?? joined[index].bounds.height, window.bounds.height)
                joined[index].bounds = joined[index].bounds.union(window.bounds)
                joined[index].stackedCount += 1
                joined[index].tallestStackedHeight = tallest
            } else {
                joined.append(window)
            }
        }
        return joined
    }

     
     
     
     
    static let stackedContentShare: CGFloat = 0.75

     
     
    static func onScreenWindows() -> [Window]? {
         
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        return list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let raw = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: raw) else { return nil }
            return Window(ownerPID: pid, ownerName: info[kCGWindowOwnerName as String] as? String ?? "",
                          layer: layer, bounds: bounds)
        }
    }

     
     
     
    static let minimumTopAllowance: CGFloat = 44

     
     
     
     
     
     
     
     
     
     
     
     
     
    @MainActor
    static func coveringWindow(for button: NSStatusBarButton?, application: NSApplication = .shared) -> Window? {
        guard application.activationPolicy() == .regular, !application.isActive else { return nil }
        let event = application.currentEvent
        let byMouse = (event?.type == .leftMouseDown || event?.type == .rightMouseDown)
            && ProcessInfo.processInfo.systemUptime - (event?.timestamp ?? 0) < 1
        let pointer = NSEvent.mouseLocation
        guard let screen = (byMouse ? NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) : nil)
                ?? NSScreen.main ?? button?.window?.screen,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return coveringWindow(
            policy: .regular,
            appIsActive: false,
            display: CGDisplayBounds(CGDirectDisplayID(number.uint32Value)),
            topAllowance: max(screen.safeAreaInsets.top, minimumTopAllowance),
            windows: onScreenWindows(),
            ownPID: ProcessInfo.processInfo.processIdentifier,
            desktopOwnerPID: NSRunningApplication.runningApplications(withBundleIdentifier: finderBundleID).first?.processIdentifier
        )
    }

     
    static let finderBundleID = "com.apple.finder"
}

 
 
 
 
 
 
 
 
 
 
 
 
@MainActor
final class ClashMacStatusMenuOpener: NSObject {
    private weak var item: NSStatusItem?
    private let menu: NSMenu
    private let covering: () -> ClashMacStatusMenuSpace.Window?
     
    private let setPolicy: (NSApplication.ActivationPolicy) -> Bool
    private let open: (NSStatusItem, NSMenu) -> Void
    private let log: (String) -> Void
     
     
    private(set) var openedAsAccessory = false
     
     
    private var press = 0
     
    private var opened = -1
     
     
     
    var openDeadline: TimeInterval = 1.0

    init(
        item: NSStatusItem,
        menu: NSMenu,
        covering: (() -> ClashMacStatusMenuSpace.Window?)? = nil,
        setPolicy: @escaping (NSApplication.ActivationPolicy) -> Bool = { NSApplication.shared.setActivationPolicy($0) },
        open: @escaping (NSStatusItem, NSMenu) -> Void = { item, menu in
            item.menu = menu
            item.button?.performClick(nil)
        },
        log: @escaping (String) -> Void = { ClashLogStore.shared.append($0, stream: .app) }
    ) {
        self.item = item
        self.menu = menu
        self.covering = covering ?? { [weak item] in ClashMacStatusMenuSpace.coveringWindow(for: item?.button) }
        self.setPolicy = setPolicy
        self.open = open
        self.log = log
        super.init()
    }

     
     
    func attach() {
        guard let button = item?.button else { return }
        button.target = self
        button.action = #selector(pressed(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc func pressed(_ sender: Any?) {
         
        guard let item, item.menu == nil else { return }
        press &+= 1
        let thisPress = press
        if let window = covering() {
            ClashMacDockIcon.heldByStatusMenu = true
            if setPolicy(.accessory) {
                openedAsAccessory = true
                 
                 
                 
                let stack = window.stackedCount > 1 ? ", \(window.stackedCount) of its windows stacked" : ""
                log("status menu: opened without the Dock icon, over \(window.ownerName) (pid \(window.ownerPID)) "
                    + "filling the display at \(window.bounds)\(stack) -- a Dock app's menu does not show in another app's fullscreen space")
            } else {
                 
                ClashMacDockIcon.heldByStatusMenu = false
                log("status menu: the system refused the switch without the Dock icon, over \(window.ownerName) "
                    + "(pid \(window.ownerPID)); the menu opens as a Dock app's")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + openDeadline) { [weak self] in
            guard let self, self.press == thisPress, self.opened != thisPress else { return }
            if self.openedAsAccessory { self.log("status menu: no menu came within \(self.openDeadline) s") }
            self.menuDidClose()
        }
        open(item, menu)
    }

     
    func menuDidOpen() {
        opened = press
    }

     
    func menuDidClose() {
        putTheDockAppBack()
         
        DispatchQueue.main.async { [weak self] in
            guard let self, let item = self.item, item.menu === self.menu else { return }
            item.menu = nil
        }
    }

     
     
     
     
     
     
     
     
    func putTheDockAppBack() {
        if openedAsAccessory {
            openedAsAccessory = false
            if setPolicy(.regular) {
                log(#"status menu: the Dock icon is back"#)
            } else {
                log(#"status menu: the system refused the Dock icon's return; the next update tries again"#)
            }
        }
        ClashMacDockIcon.heldByStatusMenu = false
    }
}
