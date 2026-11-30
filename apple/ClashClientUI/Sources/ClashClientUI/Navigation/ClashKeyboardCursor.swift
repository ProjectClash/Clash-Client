#if os(macOS)
import SwiftUI

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
public struct ClashKeyboardCursor: Equatable {
     
    public private(set) var row: AnyHashable?
     
     
     
    private var at: Int?
     
     
    public private(set) var showsRing = false
    public private(set) var listFocused = false
     
     
     
    private var returnsFocus = false
     
     
    private var restoring = false

    public init() {}

     
    public var ringRow: AnyHashable? { listFocused && showsRing ? row : nil }

     
     
     
    public mutating func focusArrived(byKeyboard: Bool, order: [AnyHashable]) {
        listFocused = true
        if restoring {
            restoring = false
            place(in: order)
            showsRing = row != nil
            return
        }
        guard byKeyboard else {
            showsRing = false
            returnsFocus = false
            return
        }
        place(in: order)
        if row == nil { move(to: 0, in: order) }
        showsRing = row != nil
    }

    public mutating func focusLeft() {
        listFocused = false
    }

     
     
     
     
     
    public mutating func step(_ delta: Int, order: [AnyHashable]) -> AnyHashable? {
        guard listFocused, !order.isEmpty else { return nil }
        if let row, let index = order.firstIndex(of: row) {
            move(to: showsRing ? index + delta : index, in: order)
        } else {
            move(to: at ?? 0, in: order)
        }
        showsRing = true
        return row
    }

     
     
    public mutating func open(order: [AnyHashable]) -> AnyHashable? {
        guard listFocused, showsRing, let row, order.contains(row) else { return nil }
        return row
    }

     
     
    public mutating func pushed() {
        returnsFocus = true
    }

     
     
     
     
    public mutating func follow(order: [AnyHashable], successor: (AnyHashable) -> AnyHashable?) {
        guard let row, !order.contains(row), let next = successor(row),
              let index = order.firstIndex(of: next) else { return }
        self.row = next
        at = index
    }

     
     
    public mutating func settle(order: [AnyHashable]) {
        place(in: order)
    }

     
     
    public mutating func reappeared() -> Bool {
        guard returnsFocus else { return false }
        returnsFocus = false
        restoring = true
        return true
    }

     
     
    public mutating func restoreSettled() {
        restoring = false
    }

     
     
    private mutating func place(in order: [AnyHashable]) {
        guard !order.isEmpty else { return }
        if let row, let index = order.firstIndex(of: row) {
            at = index
        } else if let at {
            move(to: at, in: order)
        }
    }

    private mutating func move(to index: Int, in order: [AnyHashable]) {
        guard !order.isEmpty else { return }
        let held = max(0, min(order.count - 1, index))
        row = order[held]
        at = held
    }
}

 
 
 
 
 
public struct ClashFocusRestore: Equatable {
    private let startingAt: UInt64
    public private(set) var stopped = false

     
     
    public init(startingAt userEvents: UInt64) {
        startingAt = userEvents
    }

     
    public mutating func attempt(listFocused: Bool, userEvents: UInt64) -> Bool {
        guard !stopped else { return false }
        if listFocused || userEvents != startingAt {
            stopped = true
            return false
        }
        return true
    }
}

 
@MainActor
final class ClashKeyboardCursorActions {
     
    var open: [AnyHashable: () -> Void] = [:]
     
    var push: [AnyHashable: () -> Void] = [:]
    var fold: [AnyHashable: (Bool) -> Void] = [:]
}

private struct ClashKeyboardCursorRingKey: EnvironmentKey {
    static var defaultValue: AnyHashable? { nil }
}

private struct ClashKeyboardCursorActionsKey: EnvironmentKey {
    static let defaultValue: ClashKeyboardCursorActions? = nil
}

private struct ClashKeyboardCursorRowKey: EnvironmentKey {
    static var defaultValue: AnyHashable? { nil }
}

extension EnvironmentValues {
    var clashKeyboardCursorRing: AnyHashable? {
        get { self[ClashKeyboardCursorRingKey.self] }
        set { self[ClashKeyboardCursorRingKey.self] = newValue }
    }

    var clashKeyboardCursorActions: ClashKeyboardCursorActions? {
        get { self[ClashKeyboardCursorActionsKey.self] }
        set { self[ClashKeyboardCursorActionsKey.self] = newValue }
    }

     
    var clashKeyboardCursorRow: AnyHashable? {
        get { self[ClashKeyboardCursorRowKey.self] }
        set { self[ClashKeyboardCursorRowKey.self] = newValue }
    }
}

public extension View {
     
     
     
     
     
    func clashKeyboardCursor(
        order: @escaping () -> [AnyHashable],
        scrollTo: ((AnyHashable) -> Void)? = nil
    ) -> some View {
        modifier(ClashKeyboardCursorModifier(order: order, scrollTo: scrollTo))
    }

     
     
     
    func clashKeyboardCursor(
        order: @escaping () -> [AnyHashable],
        follows: AnyHashable,
        successor: @escaping (AnyHashable) -> AnyHashable?,
        scrollTo: ((AnyHashable) -> Void)? = nil
    ) -> some View {
        modifier(ClashKeyboardCursorModifier(order: order, scrollTo: scrollTo, follows: follows, successor: successor))
    }

     
     
     
     
    func clashKeyboardCursorRow(
        _ id: AnyHashable,
        open: (() -> Void)? = nil,
        fold: ((Bool) -> Void)? = nil
    ) -> some View {
        modifier(ClashKeyboardCursorRowModifier(id: id, open: open, fold: fold))
    }
}

struct ClashKeyboardCursorModifier: ViewModifier {
    let order: () -> [AnyHashable]
    let scrollTo: ((AnyHashable) -> Void)?
     
    var follows: AnyHashable? = nil
     
    var successor: ((AnyHashable) -> AnyHashable?)? = nil
    @State private var cursor = ClashKeyboardCursor()
    @State private var actions = ClashKeyboardCursorActions()
     
    @State private var pushDepth: Int?
     
    @State private var restore = ClashFocusRestore(startingAt: 0)
    @FocusState private var focused: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content
                .focused($focused)
                .environment(\.clashKeyboardCursorRing, cursor.ringRow)
                .environment(\.clashKeyboardCursorActions, actions)
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.rightArrow) { fold(true) }
                .onKeyPress(.leftArrow) { fold(false) }
                .onKeyPress(.return) { openStop() }
                .onKeyPress(.space) { openStop() }
                 
                 
                .onChange(of: follows) { _ in followStops() }
                .onChange(of: focused) { isFocused in
                    if isFocused {
                        cursor.focusArrived(
                            byKeyboard: ClashNavigationHooks.focusArrivedByKeyboard?() ?? true,
                            order: order()
                        )
                         
                         
                        if let row = cursor.ringRow { scrollTo?(row) }
                    } else {
                        cursor.focusLeft()
                    }
                }
                 
                 
                 
                 
                 
                .onReceive(NotificationCenter.default.publisher(for: ClashNavigationHooks.depthDidChangeNotification)) { _ in
                    let depth = ClashNavigationHooks.depth
                    guard let pushDepth, depth <= pushDepth else { return }
                    self.pushDepth = nil
                    guard depth == pushDepth, cursor.reappeared() else { return }
                    giveFocusBack()
                }
        } else {
            content
        }
    }

     
     

    private func followStops() {
        guard let successor else { return }
        cursor.follow(order: order(), successor: successor)
    }

    @available(macOS 14.0, *)
    private func move(_ delta: Int) -> KeyPress.Result {
        guard ClashNavigationHooks.editingText?() != true else { return .ignored }
        followStops()
        guard let row = cursor.step(delta, order: order()) else { return .ignored }
        scrollTo?(row)
        return .handled
    }

    @available(macOS 14.0, *)
    private func fold(_ open: Bool) -> KeyPress.Result {
        guard ClashNavigationHooks.editingText?() != true else { return .ignored }
        followStops()
        guard let row = cursor.ringRow, let fold = actions.fold[row] else { return .ignored }
        fold(open)
        settleSoon()
        return .handled
    }

     
     
    @available(macOS 14.0, *)
    private func openStop() -> KeyPress.Result {
        guard ClashNavigationHooks.editingText?() != true else { return .ignored }
        followStops()
        guard let row = cursor.open(order: order()) else { return .ignored }
        if let open = actions.open[row] {
            open()
            settleSoon()
        } else if let push = actions.push[row] {
            cursor.pushed()
            pushDepth = ClashNavigationHooks.depth
            push()
        } else {
            return .ignored
        }
        return .handled
    }

     
     
     
     
    private func giveFocusBack() {
        restore = ClashFocusRestore(startingAt: ClashNavigationHooks.userEventCount?() ?? 0)
        for delay in [0.05, 0.25, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if restore.attempt(listFocused: focused, userEvents: ClashNavigationHooks.userEventCount?() ?? 0) {
                    focused = true
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { cursor.restoreSettled() }
    }

     
     
    private func settleSoon() {
        DispatchQueue.main.async { cursor.settle(order: order()) }
    }
}

struct ClashKeyboardCursorRowModifier: ViewModifier {
    let id: AnyHashable
    let open: (() -> Void)?
    let fold: ((Bool) -> Void)?
    @Environment(\.clashKeyboardCursorRing) private var ring
    @Environment(\.clashKeyboardCursorActions) private var actions

    func body(content: Content) -> some View {
        let _ = register()
        content
            .environment(\.clashKeyboardCursorRow, id)
            .overlay {
                if ring == id {
                     
                     
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(ClashNavigationHooks.keyboardFocusColor, lineWidth: 3)
                        .padding(.horizontal, -6)
                        .padding(.vertical, -4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

     
     
    private func register() {
        guard let actions else { return }
        actions.open[id] = open
        actions.fold[id] = fold
    }
}
#endif
