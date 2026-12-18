import ClashClientKit
import ClashClientUI
import SwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

enum CodeEditorLanguage {
    case yaml
    case json
    case javascript
}

enum CodeHighlightKind: Hashable {
    case key
    case string
    case number
    case literal
    case comment
    case keyword
}

struct CodeHighlightToken: Equatable {
    let range: NSRange
    let kind: CodeHighlightKind
}

struct CodeHighlightResult: Equatable {
    let inspectedRange: NSRange
    let tokens: [CodeHighlightToken]
}

enum CodeEditorPolicy {
    static let highlightWindowUTF16 = 32_768
    static let maximumSearchMatches = 500
    static let largeFileUTF16 = 200_000
}

 
 
 
 
 
 
 
 
 
 
struct CodeEditorTextMirror {
    private(set) var text: String
    private(set) var resyncs = 0

    init(text: String) {
        self.text = text
    }

    mutating func reset(to text: String) {
        self.text = text
    }

     
     
     
    mutating func apply(editedRange: NSRange, changeInLength delta: Int, storage: NSString) {
        let replaced = NSRange(location: editedRange.location, length: editedRange.length - delta)
        if replaced.location >= 0, replaced.length >= 0,
           replaced.location + replaced.length <= text.utf16.count,
           let range = Range(replaced, in: text) {
            text.replaceSubrange(range, with: storage.substring(with: editedRange))
            if text.utf16.count == storage.length { return }
        }
        resyncs += 1
        text = CodeEditorSearch.nativeCopy(of: storage)
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
enum CodeEditorTextScale {
    static let range: ClosedRange<CGFloat> = 0.7...2.4
    private static let key = "clash.editor.textScale"

    static var factor: CGFloat {
        get {
            let stored = UserDefaults.standard.double(forKey: key)
            guard stored > 0 else { return 1 }
            return min(max(CGFloat(stored), range.lowerBound), range.upperBound)
        }
        set {
            UserDefaults.standard.set(
                Double(min(max(newValue, range.lowerBound), range.upperBound)),
                forKey: key
            )
        }
    }
}

 
 
enum CodeEditorSoftWrap {
    private static let key = "clash.editor.softWrap"

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

enum CodeEditorLineNumbers {
    private static let key = "clash.editor.lineNumbers"

    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

enum CodeEditorChrome: Equatable {
    case full
    case minimal

    func showsFindRow(requested: Bool) -> Bool {
        switch self {
        case .full: return true
        case .minimal: return requested
        }
    }

    var showsStatusRow: Bool { self == .full }

     
    var findRowIsDismissible: Bool { self == .minimal }
}

enum CodeSyntaxHighlighter {
    private struct Pattern {
        let expression: NSRegularExpression
         
         
        let kinds: [CodeHighlightKind]

        init(_ pattern: String, kind: CodeHighlightKind, options: NSRegularExpression.Options = []) {
            expression = try! NSRegularExpression(pattern: pattern, options: options)
            kinds = [kind]
        }

         
         
         
         
         
         
        init(groups pattern: String, kinds: [CodeHighlightKind], options: NSRegularExpression.Options = []) {
            expression = try! NSRegularExpression(pattern: pattern, options: options)
            self.kinds = kinds
        }

        func kind(of match: NSTextCheckingResult) -> CodeHighlightKind {
            guard kinds.count > 1 else { return kinds[0] }
            for (index, kind) in kinds.enumerated()
            where match.range(at: index + 1).location != NSNotFound {
                return kind
            }
            return kinds[0]
        }
    }

    static func highlight(
        _ text: String,
        language: CodeEditorLanguage,
        around visibleRange: NSRange
    ) -> CodeHighlightResult {
        let length = (text as NSString).length
        guard length > 0 else {
            return CodeHighlightResult(inspectedRange: NSRange(location: 0, length: 0), tokens: [])
        }
        let inspectedRange = inspectedRange(for: visibleRange, length: length)
        let tokens = patterns(for: language).flatMap { pattern in
            pattern.expression.matches(in: text, range: inspectedRange).map {
                CodeHighlightToken(range: $0.range, kind: pattern.kind(of: $0))
            }
        }
        return CodeHighlightResult(inspectedRange: inspectedRange, tokens: tokens)
    }

     
     
     
     
     
     
     
     
    static func inspectedRange(for visibleRange: NSRange, length: Int) -> NSRange {
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        let visibleLocation = min(max(0, visibleRange.location), length)
        let desiredLength = min(CodeEditorPolicy.highlightWindowUTF16, length)
        let leadingContext = max(0, (desiredLength - min(visibleRange.length, desiredLength)) / 2)
        let start = min(max(0, visibleLocation - leadingContext), length - desiredLength)
        return NSRange(location: start, length: desiredLength)
    }

    private static func patterns(for language: CodeEditorLanguage) -> [Pattern] {
        let anchors: NSRegularExpression.Options = [.anchorsMatchLines]
        switch language {
        case .yaml:
            return [
                 
                 
                 
                 
                Pattern(
                    groups: "(\\\"(?:\\\\.|[^\\\"])*\\\"|'(?:''|[^'])*')|((?:^|(?<=\\s))#.*$)",
                    kinds: [.string, .comment], options: anchors
                ),
                Pattern("\\b(?:true|false|null|yes|no|on|off)\\b", kind: .literal,
                        options: [.caseInsensitive]),
                Pattern("(?<![A-Za-z0-9_.])-?\\d+(?:\\.\\d+)?\\b", kind: .number),
                 
                 
                 
                Pattern("^[ \\t-]*[A-Za-z0-9_.\\\"']+(?=\\s*:(?:\\s|$))", kind: .key, options: anchors)
            ]
        case .json:
            return [
                Pattern("\\\"(?:\\\\.|[^\\\"])*\\\"", kind: .string),
                Pattern("\\b(?:true|false|null)\\b", kind: .literal),
                Pattern("(?<![A-Za-z0-9_.])-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?\\b", kind: .number),
                Pattern("\\\"(?:\\\\.|[^\\\"])*\\\"(?=\\s*:)", kind: .key)
            ]
        case .javascript:
            return [
                Pattern(
                    groups: "(\\\"(?:\\\\.|[^\\\"])*\\\"|'(?:\\\\.|[^'])*'|`(?:\\\\.|[^`])*`)|(//.*$|/\\*[\\s\\S]*?\\*/)",
                    kinds: [.string, .comment], options: anchors
                ),
                Pattern("\\b(?:break|case|catch|class|const|continue|default|delete|do|else|export|extends|false|finally|for|function|if|import|in|instanceof|let|new|null|return|switch|this|throw|true|try|typeof|undefined|var|void|while|yield)\\b",
                        kind: .keyword),
                Pattern("(?<![A-Za-z0-9_$])-?\\d+(?:\\.\\d+)?\\b", kind: .number)
            ]
        }
    }
}

struct CodeEditorPosition: Equatable {
    let line: Int
    let column: Int
}

enum CodeEditorSearch {
    static func ranges(
        of query: String,
        in text: String,
        limit: Int = CodeEditorPolicy.maximumSearchMatches
    ) -> [NSRange] {
        guard !query.isEmpty, limit > 0 else { return [] }
        let source = text as NSString
        var result: [NSRange] = []
        var searchRange = NSRange(location: 0, length: source.length)
        while result.count < limit, searchRange.length > 0 {
            let match = source.range(of: query, options: [.caseInsensitive], range: searchRange)
            guard match.location != NSNotFound else { break }
            result.append(match)
            let next = NSMaxRange(match)
            searchRange = NSRange(location: next, length: source.length - next)
        }
        return result
    }

    static func lineAndColumn(at utf16Offset: Int, in text: String) -> CodeEditorPosition {
        let source = text as NSString
        let offset = min(max(0, utf16Offset), source.length)
        let prefix = source.substring(to: offset) as NSString
        var line = 1
        var lastLineStart = 0
        for index in 0..<prefix.length where prefix.character(at: index) == 10 {
            line += 1
            lastLineStart = index + 1
        }
        return CodeEditorPosition(line: line, column: offset - lastLineStart + 1)
    }

     
     
     
     
     
     
     
     
    static func lineAndColumn(
        at utf16Offset: Int, lineStarts: [Int], length: Int
    ) -> CodeEditorPosition {
        guard !lineStarts.isEmpty else {
            return CodeEditorPosition(line: 1, column: max(1, utf16Offset + 1))
        }
        let offset = min(max(0, utf16Offset), length)
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return CodeEditorPosition(line: low + 1, column: offset - lineStarts[low] + 1)
    }

     
     
     
     
     
     
     
     
     
     
     
     
    static func lineStarts(in text: String) -> [Int] {
        if let starts = text.utf8.withContiguousStorageIfAvailable(Self.lineStarts(utf8:)) {
            return starts
        }
        let source = text as NSString
        var starts = [0]
        let length = source.length
        guard length > 0 else { return starts }
        var units = [unichar](repeating: 0, count: length)
        source.getCharacters(&units, range: NSRange(location: 0, length: length))
        for index in 0..<length where units[index] == 10 {
            starts.append(index + 1)
        }
        return starts
    }

     
     
     
     
     
     
     
    static func nativeCopy(of storage: NSString) -> String {
        let length = storage.length
        guard length > 0 else { return "" }
        var units = [unichar](repeating: 0, count: length)
        storage.getCharacters(&units, range: NSRange(location: 0, length: length))
        return String(utf16CodeUnits: units, count: length)
    }

    private static func lineStarts(utf8 bytes: UnsafeBufferPointer<UInt8>) -> [Int] {
        var starts = [0]
        var offset = 0
        for byte in bytes {
            if byte == 0x0A { starts.append(offset + 1) }
            if byte & 0xC0 != 0x80 {
                offset += byte >= 0xF0 ? 2 : 1
            }
        }
        return starts
    }

    static func range(ofLine line: Int, in text: String) -> NSRange? {
        guard line > 0 else { return nil }
        let source = text as NSString
        let starts = lineStarts(in: text)
        guard starts.indices.contains(line - 1) else { return nil }
        let start = starts[line - 1]
        let end = line < starts.count ? max(start, starts[line] - 1) : source.length
        return NSRange(location: start, length: end - start)
    }

    static func lineCount(in text: String) -> Int {
        let source = text as NSString
        guard source.length > 0 else { return 1 }
        var count = 1
        for index in 0..<source.length where source.character(at: index) == 10 { count += 1 }
        return count
    }
}

 
 
 
 
 
 
 
enum CodeEditorIndentation {
    static let unit = "  "

    struct Edit: Equatable {
        let text: String
        let selection: NSRange
        let replacedRange: NSRange
        let replacement: String
    }

    static func indent(_ text: String, selection: NSRange) -> Edit {
        transform(text, selection: selection) { line in (unit + line, unit.utf16.count) }
    }

    static func outdent(_ text: String, selection: NSRange) -> Edit {
        transform(text, selection: selection) { line in
            var rest = Substring(line)
            var removed = 0
            while removed < unit.utf16.count, rest.first == " " {
                rest = rest.dropFirst()
                removed += 1
            }
            return (String(rest), -removed)
        }
    }

     
     
    private static func transform(
        _ text: String,
        selection: NSRange,
        change: (String) -> (line: String, shift: Int)
    ) -> Edit {
        let whole = text as NSString
        let location = min(max(0, selection.location), whole.length)
        var end = min(location + max(0, selection.length), whole.length)
         
        if end > location, whole.character(at: end - 1) == 0x0A { end -= 1 }
        let blockStart = lineStart(before: location, in: whole)
        let blockEnd = lineEnd(from: max(end, location), in: whole)
        let replacedRange = NSRange(location: blockStart, length: blockEnd - blockStart)
        var lines = whole.substring(with: replacedRange).components(separatedBy: "\n")
        var caretShift = 0
        var lineStartOffset = blockStart
        for (index, line) in lines.enumerated() {
            let changed = change(line)
            let lineLength = (line as NSString).length
            if selection.length == 0,
               location >= lineStartOffset, location <= lineStartOffset + lineLength {
                 
                 
                let column = location - lineStartOffset
                caretShift = changed.shift < 0 ? -min(column, -changed.shift) : changed.shift
            }
            lineStartOffset += lineLength + 1
            lines[index] = changed.line
        }
        let replacement = lines.joined(separator: "\n")
        let newSelection = selection.length == 0
            ? NSRange(location: location + caretShift, length: 0)
            : NSRange(location: blockStart, length: (replacement as NSString).length)
        return Edit(
            text: whole.replacingCharacters(in: replacedRange, with: replacement),
            selection: newSelection,
            replacedRange: replacedRange,
            replacement: replacement
        )
    }

    private static func lineStart(before index: Int, in text: NSString) -> Int {
        var i = index
        while i > 0, text.character(at: i - 1) != 0x0A { i -= 1 }
        return i
    }

    private static func lineEnd(from index: Int, in text: NSString) -> Int {
        var i = index
        while i < text.length, text.character(at: i) != 0x0A { i += 1 }
        return i
    }
}

 
 
 
 
struct CodeEditorDiagnostic: Equatable {
    let id = UUID()
    let line: Int

     
     
    static func parsed(from description: String, in text: String) -> CodeEditorDiagnostic? {
        CodeEditorDiagnosticParser.line(in: description)
            .flatMap { CodeEditorDiagnosticParser.markableLine($0, in: text) }
            .map { CodeEditorDiagnostic(line: $0) }
    }
}

 
 
 
 
 
struct CodeEditorLineMark: Equatable {
     
    let id: UUID
     
    private(set) var anchor: Int

    init?(_ diagnostic: CodeEditorDiagnostic, in text: String) {
        guard let range = CodeEditorSearch.range(ofLine: diagnostic.line, in: text) else { return nil }
        id = diagnostic.id
        anchor = range.location
    }

     
     
    mutating func textEdited(_ edited: NSRange, changeInLength delta: Int, from old: NSString, to new: NSString) -> Bool {
        let replaced = NSRange(location: edited.location, length: edited.length - delta)
        guard replaced.length >= 0, NSMaxRange(replaced) <= old.length, NSMaxRange(edited) <= new.length,
              old.length + delta == new.length, anchor <= old.length else { return false }
        let line = line(in: old)
        anchor = line.location
        if NSMaxRange(replaced) <= anchor {
            anchor += delta
            return true
        }
        guard replaced.location <= anchor else { return true }
         
         
        if Self.lineEnds(in: replaced, of: old) == Self.lineEnds(in: edited, of: new) {
            let above = Self.lineEnds(
                in: NSRange(location: replaced.location, length: anchor - replaced.location), of: old)
            anchor = edited.location
            for _ in 0..<above {
                let rest = NSRange(location: anchor, length: NSMaxRange(edited) - anchor)
                anchor = NSMaxRange(new.range(of: "\n", options: .literal, range: rest))
            }
            return true
        }
        if NSMaxRange(replaced) >= NSMaxRange(line) { return false }
         
        anchor = NSMaxRange(edited)
        return true
    }

     
     
     
    mutating func textReplaced(_ old: String, with new: String) -> Bool {
        let before = Array(old.utf16), after = Array(new.utf16)
        let shorter = min(before.count, after.count)
        let end = min(NSMaxRange(line(in: old as NSString)) + 1, before.count)
        if end <= after.count, before[..<end] == after[..<end] { return true }
        var tail = 0
        while tail < shorter, before[before.count - 1 - tail] == after[after.count - 1 - tail] { tail += 1 }
        var head = 0
        while head < shorter - tail, before[head] == after[head] { head += 1 }
        return textEdited(NSRange(location: head, length: after.count - tail - head),
                          changeInLength: after.count - before.count, from: old as NSString, to: new as NSString)
    }

    private static func lineEnds(in range: NSRange, of text: NSString) -> Int {
        var count = 0
        for at in range.location..<NSMaxRange(range) where text.character(at: at) == 10 { count += 1 }
        return count
    }

     
     
    func keeps(_ selection: NSRange, in text: NSString) -> Bool {
        selection == NSRange(location: line(in: text).location, length: 0)
    }

     
    func line(in text: NSString) -> NSRange {
        let at = min(anchor, text.length)
        let before = text.range(of: "\n", options: [.literal, .backwards], range: NSRange(location: 0, length: at))
        let start = before.location == NSNotFound ? 0 : NSMaxRange(before)
        let after = text.range(of: "\n", options: .literal, range: NSRange(location: at, length: text.length - at))
        return NSRange(location: start, length: (after.location == NSNotFound ? text.length : after.location) - start)
    }
}

enum CodeEditorDiagnosticParser {
     
     
     
     
     
     
     
    static func markableLine(_ line: Int, in text: String) -> Int? {
        let lines = text.components(separatedBy: "\n")
        guard line > 0, line <= lines.count else { return nil }
        func holdsSomething(_ index: Int) -> Bool {
            lines[index].contains { $0 != " " && $0 != "\t" && $0 != "\r" }
        }
        if let next = (line - 1..<lines.count).first(where: holdsSomething) { return next + 1 }
        return lines.indices.last(where: holdsSomething).map { $0 + 1 }
    }

    static func line(in description: String) -> Int? {
        let expression = try! NSRegularExpression(
            pattern: "(?:at\\s+)?\\bline\\s*[:#]?\\s*(\\d+)",
            options: [.caseInsensitive]
        )
        let range = NSRange(description.startIndex..., in: description)
        guard let match = expression.firstMatch(in: description, range: range),
              match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: description)
        else { return nil }
        return Int(description[valueRange])
    }
}

 
 
 
 
 
 
private struct CodeEditorSnapshotStack {
    private(set) var texts: [String] = []
    private var bytes = 0

    mutating func append(_ text: String, capacity: Int, budget: Int) {
        guard texts.last != text else { return }
        texts.append(text)
        bytes += text.utf8.count
        while texts.count > capacity || (bytes > budget && texts.count > 1) {
            bytes -= texts.removeFirst().utf8.count
        }
    }

    mutating func popLast() -> String? {
        let text = texts.popLast()
        if let text { bytes -= text.utf8.count }
        return text
    }

    mutating func removeAll() {
        texts.removeAll()
        bytes = 0
    }
}

final class CodeEditorHistory: ObservableObject {
    private static let historyLimit = 100
    private static let historyByteBudget = 32 * 1024 * 1024
    private static let typingGroupDelay: TimeInterval = 0.4

    private var undoStack = CodeEditorSnapshotStack()
    private var redoStack = CodeEditorSnapshotStack()
    private var typingGroupBase: String?
    private var typingGroupWorkItem: DispatchWorkItem?
    private var currentText = ""
    private var isInitialized = false

    func attach(to text: String) {
        guard !isInitialized else { return }
        currentText = text
        isInitialized = true
    }

    func reset(to text: String) {
        typingGroupWorkItem?.cancel()
        typingGroupWorkItem = nil
        typingGroupBase = nil
        undoStack.removeAll()
        redoStack.removeAll()
        currentText = text
        isInitialized = true
    }

    func recordChange(from previousText: String, to text: String) {
        attach(to: previousText)
        if typingGroupBase == nil { typingGroupBase = previousText }
        typingGroupWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in self?.commitTypingGroup() }
        typingGroupWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + Self.typingGroupDelay,
            execute: workItem
        )
        currentText = text
        redoStack.removeAll()
    }

    func undo(from text: String) -> String? {
        let target: String?
        if let base = typingGroupBase {
            typingGroupWorkItem?.cancel()
            typingGroupWorkItem = nil
            typingGroupBase = nil
            target = base
        } else {
            target = undoStack.popLast()
        }
        guard let target, target != text else { return nil }
        append(text, to: &redoStack)
        currentText = target
        return target
    }

    func redo(from text: String) -> String? {
        commitTypingGroup()
        guard let target = redoStack.popLast(), target != text else { return nil }
        append(text, to: &undoStack)
        currentText = target
        return target
    }

    private func commitTypingGroup() {
        guard let base = typingGroupBase else { return }
        typingGroupBase = nil
        typingGroupWorkItem = nil
        guard base != currentText else { return }
        append(base, to: &undoStack)
    }

    private func append(_ text: String, to stack: inout CodeEditorSnapshotStack) {
        stack.append(
            text,
            capacity: Self.historyLimit,
            budget: Self.historyByteBudget
        )
    }
}

 
 
 
 
 
 
struct CodeEditorViewport: Codable, Equatable {
    var caret: Int
    var length: Int
    var topCharacter: Int
    var editing: Bool
}

struct CodeEditorCommand: Equatable {
    enum Action: Equatable {
        case undo
        case redo
        case cut
        case copy
        case paste
        case selectAll
        case select(NSRange)
         
         
         
        case mark(NSRange, takingFocus: Bool)

         
         
         
         
         
         
         
         
         
         
         
        var claimsFocus: Bool {
            switch self {
            case .select: false
            case .mark(_, let takingFocus): takingFocus
            default: true
            }
        }
    }

    let id = UUID()
    let action: Action
}

 
 
 
 
 
 
 
 
struct CodeEditorSearchState: Equatable {
    private(set) var query = ""
    private(set) var matches: [NSRange] = []
    private(set) var index = 0

     
    mutating func queryChanged(to query: String, in text: String) -> NSRange? {
        self.query = query
        matches = CodeEditorSearch.ranges(of: query, in: text)
        index = 0
        return matches.first
    }

     
     
    mutating func textChanged(to text: String) -> NSRange? {
        guard !query.isEmpty else {
            matches = []
            index = 0
            return nil
        }
        matches = CodeEditorSearch.ranges(of: query, in: text)
         
         
        index = min(index, max(0, matches.count - 1))
        return nil
    }

     
    mutating func step(by delta: Int) -> NSRange? {
        guard !matches.isEmpty else { return nil }
        index = (index + delta + matches.count) % matches.count
        return matches[index]
    }

    var currentMatch: Int? { matches.indices.contains(index) ? index : nil }
}

 
 
 
struct CodeEditorPanel: View {
    @Binding var text: String
    let language: CodeEditorLanguage
    var minHeight: CGFloat = 300
     
    var diagnostic: CodeEditorDiagnostic?
    var isEditable = true
    var expandsVertically = false
    var chrome: CodeEditorChrome = .full
     
    var showsLineNumbers = true
    var softWrap = true
     
     
    var findPresented: Binding<Bool>?
     
     
    var typing: Binding<Bool>?
     
     
     
     
    var position: CodeEditorViewport?
    var onPositionChange: ((CodeEditorViewport) -> Void)?

    @State private var query = ""
    @FocusState private var findFieldFocused: Bool
    @State private var search = CodeEditorSearchState()
    @State private var selection = NSRange(location: 0, length: 0)
    @State private var command: CodeEditorCommand?
     
     
    @State private var lineStarts: [Int] = [0]
    @State private var textLength = 0
    @State private var lineIndexTask: Task<Void, Never>?
    @StateObject private var history = CodeEditorHistory()
     
     
    @State private var lineTooLong = false

     
     
     
    @ViewBuilder
    private var searchBar: some View {
        HStack(spacing: ClashTheme.Spacing.compact) {
            Image(systemName: ClashSymbol.magnifyingglass.name)
                .foregroundStyle(CodeEditorPalette.secondaryText)
                .accessibilityHidden(true)
            TextField(
                "",
                text: $query,
                prompt: Text("Find in configuration")
                    .foregroundColor(CodeEditorPalette.secondaryText)
            )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(CodeEditorPalette.primaryText)
                .tint(CodeEditorPalette.accent)
                .focused($findFieldFocused)
                .accessibilityIdentifier("codeEditor.find")
            if !query.isEmpty {
                Text(search.matches.isEmpty ? "0" : "\(search.index + 1)/\(search.matches.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(CodeEditorPalette.secondaryText)
                    .fixedSize()
                    .accessibilityIdentifier("codeEditor.matchCount")
                Button { selectMatch(delta: -1) } label: {
                    Image(systemName: ClashSymbol.arrowUp.name)
                }
                .disabled(search.matches.isEmpty)
                .accessibilityLabel("Previous Match")
                Button { selectMatch(delta: 1) } label: {
                    Image(systemName: ClashSymbol.arrowDown.name)
                }
                .disabled(search.matches.isEmpty)
                .accessibilityLabel("Next Match")
            }
            if chrome.findRowIsDismissible {
                Button {
                    query = ""
                    findPresented?.wrappedValue = false
                } label: {
                    Image(systemName: ClashSymbol.xmarkCircle.name)
                }
                .accessibilityLabel("Done")
                .accessibilityIdentifier("codeEditor.find.done")
            }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(CodeEditorPalette.primaryText)
        .padding(.horizontal, ClashTheme.Spacing.row)
        .frame(
            minHeight: ClashClientUI.ClashTheme.Control.minimumHitTarget
        )
    }

     
     
     
     
    @ViewBuilder
    private var commandControls: some View {
        if isEditable {
            Button { send(.undo) } label: {
                Image(systemName: ClashSymbol.arrowUturnBackward.name)
            }
            .accessibilityLabel("Undo")
            .accessibilityIdentifier("codeEditor.undo")
            .keyboardShortcut("z", modifiers: .command)
            Button { send(.redo) } label: {
                Image(systemName: ClashSymbol.arrowUturnForward.name)
            }
            .accessibilityLabel("Redo")
            .accessibilityIdentifier("codeEditor.redo")
            .keyboardShortcut("z", modifiers: [.command, .shift])
            Menu {
                Button("Select All") { send(.selectAll) }
                Button("Copy") { send(.copy) }
                Button("Cut") { send(.cut) }
                Button("Paste") { send(.paste) }
            } label: {
                Label("Edit", systemImage: ClashSymbol.pencil.name)
            }
            .accessibilityIdentifier("codeEditor.editMenu")
        } else {
            Label("Read only", systemImage: ClashSymbol.eye.name)
                .font(.caption)
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        HStack(spacing: ClashTheme.Spacing.standard) {
            commandControls
            Spacer(minLength: ClashTheme.Spacing.compact)
            Text(clash: positionSummary)
                .font(.caption.monospacedDigit())
                .foregroundStyle(CodeEditorPalette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(CodeEditorPalette.secondaryText)
        .padding(.horizontal, ClashTheme.Spacing.row)
        .padding(.bottom, ClashTheme.Spacing.compact)
    }

    @ViewBuilder
    private var largeFileNotice: some View {
        if text.utf16.count > CodeEditorPolicy.largeFileUTF16 {
            Label("Large file mode · visible-range highlighting", systemImage: ClashSymbol.infoCircle.name)
                .font(.caption)
                .foregroundStyle(CodeEditorPalette.secondaryText)
                .padding(.horizontal, ClashTheme.Spacing.row)
                .padding(.bottom, ClashTheme.Spacing.compact)
        }
    }

    @ViewBuilder
    private var lineTooLongNotice: some View {
        if lineTooLong, !softWrap {
            Label("This line is too long, so it is shown wrapped.", systemImage: ClashSymbol.infoCircle.name)
                .font(.caption)
                .foregroundStyle(CodeEditorPalette.secondaryText)
                .padding(.horizontal, ClashTheme.Spacing.row)
                .padding(.vertical, ClashTheme.Spacing.compact)
        }
    }

    private var findRequested: Bool { findPresented?.wrappedValue ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if chrome.showsFindRow(requested: findRequested) {
                searchBar
            }

            if chrome.showsStatusRow {
                statusRow
            }

            largeFileNotice

            lineTooLongNotice

            CodeTextEditor(
                text: $text,
                language: language,
                selection: $selection,
                command: command,
                history: history,
                isEditable: isEditable,
                diagnostic: diagnostic,
                matches: search.matches,
                currentMatch: search.currentMatch,
                showsKeyBar: chrome == .minimal,
                showsLineNumbers: showsLineNumbers,
                softWrap: softWrap,
                onFind: { findPresented?.wrappedValue = true },
                typing: typing,
                position: position,
                onPositionChange: onPositionChange,
                onLineTooLong: { lineTooLong = $0 }
            )
            .frame(
                minHeight: minHeight,
                maxHeight: expandsVertically ? .infinity : nil
            )
            .accessibilityIdentifier("codeEditor.text")
        }
        .background(CodeEditorPalette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: ClashTheme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: ClashTheme.Radius.card, style: .continuous)
                .stroke(CodeEditorPalette.border, lineWidth: 0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            jump(to: search.queryChanged(to: query, in: text))
            refreshLineIndex()
        }
        .onChange(of: query) { newQuery in
            jump(to: search.queryChanged(to: newQuery, in: text))
        }
        .onChange(of: findRequested) { requested in
             
             
             
            if requested {
                findFieldFocused = true
            } else if !query.isEmpty {
                query = ""
            }
        }
        .onChange(of: text) { newText in
             
             
             
            lineIndexTask?.cancel()
            lineIndexTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled else { return }
                refreshLineIndex()
            }
             
            jump(to: search.textChanged(to: newText))
        }
        .onChange(of: diagnostic) { diagnostic in
            guard let diagnostic, let range = CodeEditorSearch.range(ofLine: diagnostic.line, in: text) else { return }
             
            command = CodeEditorCommand(action: .mark(range, takingFocus: !findFieldFocused))
        }
         
         
         
         
        .clashFrameWatch("Code Editor")
    }

     
     
     
     
     
     
    private var positionSummary: ClashDisplayText {
        let position = CodeEditorSearch.lineAndColumn(
            at: selection.location,
            lineStarts: lineStarts,
            length: textLength
        )
        return .format("Ln %@, Col %@ · %@ lines", [String(position.line), String(position.column), String(lineStarts.count)])
    }

    private func refreshLineIndex() {
        lineStarts = CodeEditorSearch.lineStarts(in: text)
        textLength = (text as NSString).length
    }

    private func jump(to range: NSRange?) {
        guard let range else { return }
        command = CodeEditorCommand(action: .select(range))
    }

    private func selectMatch(delta: Int) {
        jump(to: search.step(by: delta))
    }

    private func send(_ action: CodeEditorCommand.Action) {
        command = CodeEditorCommand(action: action)
    }
}

#if canImport(UIKit)
private struct CodeTextEditor: UIViewRepresentable {
    @Binding var text: String
    let language: CodeEditorLanguage
    @Binding var selection: NSRange
    let command: CodeEditorCommand?
    let history: CodeEditorHistory
    let isEditable: Bool
     
    var diagnostic: CodeEditorDiagnostic?
     
     
     
     
     
     
     
    var matches: [NSRange] = []
    var currentMatch: Int?
     
    var showsKeyBar = false
    var showsLineNumbers = true
    var softWrap = true
    var onFind: (() -> Void)?
     
    var typing: Binding<Bool>?
     
    var position: CodeEditorViewport?
    var onPositionChange: ((CodeEditorViewport) -> Void)?
     
    var onLineTooLong: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    static func dismantleUIView(_ across: CodeEditorAcrossView, coordinator: Coordinator) {
         
         
        coordinator.reportsPosition = false
        coordinator.positionWorkItem?.cancel()
    }

    func makeUIView(context: Context) -> CodeEditorAcrossView {
        let view = LineNumberTextView()
        let across = CodeEditorAcrossView(textView: view)
        view.delegate = context.coordinator
        view.language = language
        view.isEditable = isEditable
        view.isSelectable = true
        view.text = text
        view.selectedRange = selection
        history.attach(to: text)
        context.coordinator.lastEmittedText = text
        context.coordinator.mirror.reset(to: text)
         
        view.textStorage.delegate = context.coordinator
        context.coordinator.view = view
        view.onLineTooLongChange = { [weak coordinator = context.coordinator] tooLong in
             
            DispatchQueue.main.async { coordinator?.parent.onLineTooLong?(tooLong) }
        }
        view.showsLineNumbers = showsLineNumbers
        view.softWrap = softWrap
        view.rebuildLineStarts(exact: true)
        if showsKeyBar {
            view.inputAccessoryView = CodeEditorKeyBar(keys: context.coordinator.keys(for: view))
        }
        if let position {
            let length = (text as NSString).length
            let caret = min(max(0, position.caret), length)
            view.selectedRange = NSRange(location: caret, length: min(max(0, position.length), length - caret))
             
             
            view.pendingPosition = position
            view.onPositionRestored = { [weak coordinator = context.coordinator] in
                coordinator?.reportsPosition = true
            }
            context.coordinator.reportsPosition = false
            DispatchQueue.main.async { selection = view.selectedRange }
        }
        DispatchQueue.main.async { view.highlightVisibleSyntax() }
        return across
    }

    func updateUIView(_ across: CodeEditorAcrossView, context: Context) {
        let view = across.textView
        context.coordinator.parent = self
        view.language = language
        view.isEditable = isEditable
        view.showsLineNumbers = showsLineNumbers
        view.softWrap = softWrap
        view.searchMatches = matches
        view.currentSearchMatch = currentMatch
        var externallyReplacedText = false
         
         
        if text != context.coordinator.lastEmittedText,
           !view.isFirstResponder || context.coordinator.markedSinceTyping {
            context.coordinator.isUpdating = true
            view.moveMark { $0.textReplaced(context.coordinator.lastEmittedText, with: text) }
            view.text = text
            view.rebuildLineStarts(exact: true)
            view.undoManager?.removeAllActions()
            history.reset(to: text)
            context.coordinator.lastEmittedText = text
            context.coordinator.mirror.reset(to: text)
            context.coordinator.isUpdating = false
            externallyReplacedText = true
        }
         
         
        if context.coordinator.markedID != diagnostic?.id,
           diagnostic == nil || text == context.coordinator.lastEmittedText {
            context.coordinator.markedID = diagnostic?.id
            view.lineMark = diagnostic.flatMap { CodeEditorLineMark($0, in: text) }
        }
        if let command, context.coordinator.lastCommandID != command.id {
            context.coordinator.lastCommandID = command.id
            let action = command.action
            DispatchQueue.main.async { [weak view, weak coordinator = context.coordinator] in
                guard let view, let coordinator else { return }
                coordinator.perform(action, in: view)
            }
        }
        if externallyReplacedText { view.highlightVisibleSyntax() }
    }

    final class Coordinator: NSObject, UITextViewDelegate, NSTextStorageDelegate {
        var mirror = CodeEditorTextMirror(text: "")

        func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorage.EditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            guard !isUpdating, editedMask.contains(.editedCharacters) else { return }
             
            view?.moveMark {
                $0.textEdited(editedRange, changeInLength: delta, from: mirror.text as NSString, to: textStorage.mutableString)
            }
            mirror.apply(
                editedRange: editedRange,
                changeInLength: delta,
                storage: textStorage.mutableString
            )
             
             
            editedSinceChange = SourceLineWidth.edited(editedSinceChange, then: editedRange, changeInLength: delta)
            view?.noteCharactersChanged(editedRange: editedRange, changeInLength: delta)
        }

         
        var editedSinceChange: NSRange?
         
        weak var view: LineNumberTextView?
        var parent: CodeTextEditor
        var lastCommandID: UUID?
         
        var markedID: UUID?
        var isUpdating = false
        var highlightWorkItem: DispatchWorkItem?
        var scrollHighlightWorkItem: DispatchWorkItem?
        var lastEmittedText = ""
         
         
         
        var markedSinceTyping = false
         
         
        var reportsPosition = true
        var positionWorkItem: DispatchWorkItem?

        init(parent: CodeTextEditor) { self.parent = parent }

         
        func reportPosition(of view: LineNumberTextView, after delay: TimeInterval = 0) {
            guard reportsPosition, let onPositionChange = parent.onPositionChange else { return }
            positionWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self, weak view] in
                guard let self, let view, self.reportsPosition else { return }
                onPositionChange(CodeEditorViewport(
                    caret: view.selectedRange.location,
                    length: view.selectedRange.length,
                    topCharacter: view.topVisibleCharacter(),
                    editing: view.isFirstResponder))
            }
            positionWorkItem = work
            if delay == 0 { work.perform() } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if let view = textView as? LineNumberTextView { reportPosition(of: view) }
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !isUpdating, let view = textView as? LineNumberTextView else { return }
             
             
             
            let emitted = mirror.text
            markedSinceTyping = false
            parent.history.recordChange(from: lastEmittedText, to: emitted)
            lastEmittedText = emitted
            parent.text = emitted
            if parent.showsKeyBar, view.isFirstResponder, parent.typing?.wrappedValue == false {
                parent.typing?.wrappedValue = true
            }
            if let edited = editedSinceChange {
                editedSinceChange = nil
                view.measureEdit(edited)
                if view.isFirstResponder {
                    view.revealAcross(NSRange(location: NSMaxRange(view.selectedRange), length: 0))
                }
            }
            highlightWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self, weak view] in
                 
                 
                self?.highlightWorkItem = nil
                view?.rebuildLineStarts()
                view?.highlightVisibleSyntax()
            }
            highlightWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isUpdating else { return }
            parent.selection = textView.selectedRange
            if let view = textView as? LineNumberTextView {
                 
                 
                if view.isFirstResponder {
                    view.revealAcross(NSRange(location: NSMaxRange(view.selectedRange), length: 0))
                }
                reportPosition(of: view, after: 0.2)
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.typing?.wrappedValue == true { parent.typing?.wrappedValue = false }
            if let view = textView as? LineNumberTextView { reportPosition(of: view) }
        }

        private var lastContentOffsetY: CGFloat = 0

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let view = scrollView as? LineNumberTextView else { return }
             
             
            let offsetY = scrollView.contentOffset.y
            if scrollView.isTracking, offsetY < lastContentOffsetY - 6,
               parent.typing?.wrappedValue == true {
                parent.typing?.wrappedValue = false
            }
            lastContentOffsetY = offsetY
             
             
            view.layoutGutter()
            scrollHighlightWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self, weak view] in
                 
                 
                view?.highlightVisibleSyntax(whileTyping: self?.highlightWorkItem != nil)
            }
            scrollHighlightWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: workItem)
            reportPosition(of: view, after: 0.25)
        }

        func perform(_ action: CodeEditorCommand.Action, in view: LineNumberTextView) {
            switch action {
            case .undo:
                view.becomeFirstResponder()
                undo(in: view)
            case .redo:
                view.becomeFirstResponder()
                redo(in: view)
            case .cut:
                view.becomeFirstResponder()
                view.cut(nil)
            case .copy:
                view.becomeFirstResponder()
                view.copy(nil)
            case .paste:
                view.becomeFirstResponder()
                view.paste(nil)
            case .selectAll:
                view.becomeFirstResponder()
                view.selectAll(nil)
            case .select(let range), .mark(let range, _):
                let safeLocation = min(max(0, range.location), (view.text as NSString).length)
                let safeLength = min(max(0, range.length), (view.text as NSString).length - safeLocation)
                let safeRange = NSRange(location: safeLocation, length: safeLength)
                if case .mark = action {
                     
                    view.selectedRange = NSRange(location: safeLocation, length: 0)
                } else {
                    view.selectedRange = safeRange
                }
                view.scrollRangeToVisible(safeRange)
                 
                 
                if case .mark(_, takingFocus: true) = action {
                    markedSinceTyping = true
                    view.becomeFirstResponder()
                }
            }
        }

        private func undo(in view: LineNumberTextView) {
            guard let target = parent.history.undo(from: view.text) else { return }
            restore(target, in: view)
        }

        private func redo(in view: LineNumberTextView) {
            guard let target = parent.history.redo(from: view.text) else { return }
            restore(target, in: view)
        }

        private func restore(_ text: String, in view: LineNumberTextView) {
            isUpdating = true
            let selectedLocation = min(view.selectedRange.location, (text as NSString).length)
            view.moveMark { $0.textReplaced(lastEmittedText, with: text) }
            view.text = text
            mirror.reset(to: text)
            view.selectedRange = NSRange(location: selectedLocation, length: 0)
            view.rebuildLineStarts()
            lastEmittedText = text
            parent.text = text
            parent.selection = view.selectedRange
            isUpdating = false
            view.highlightVisibleSyntax()
        }

         

         
         
        func keys(for view: LineNumberTextView) -> [CodeEditorKeyBar.Key] {
            [
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.indent", label: String(localized: "Indent"), symbol: .arrowRightToLine, title: nil) { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.apply(CodeEditorIndentation.indent(view.text, selection: view.selectedRange), in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.outdent", label: String(localized: "Outdent"), symbol: .arrowLeftToLine, title: nil) { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.apply(CodeEditorIndentation.outdent(view.text, selection: view.selectedRange), in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.dash", label: "-", symbol: nil, title: "-") { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.insert("-", in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.colon", label: ":", symbol: nil, title: ":") { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.insert(":", in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.quote", label: "\"", symbol: nil, title: "\"") { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.insert("\"", in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.hash", label: "#", symbol: nil, title: "#") { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.insert("#", in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.undo", label: String(localized: "Undo"), symbol: .arrowUturnBackward, title: nil) { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.undo(in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.redo", label: String(localized: "Redo"), symbol: .arrowUturnForward, title: nil) { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.redo(in: view)
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.find", label: String(localized: "Find"), symbol: .magnifyingglass, title: nil) { [weak self] in
                    self?.parent.onFind?()
                },
                CodeEditorKeyBar.Key(identifier: "codeEditor.keyBar.hideKeyboard", label: String(localized: "Hide Keyboard"), symbol: .keyboardChevronCompactDown, title: nil) { [weak view] in
                    view?.resignFirstResponder()
                },
            ]
        }

         
         
         
        private func apply(_ edit: CodeEditorIndentation.Edit, in view: LineNumberTextView) {
            guard let start = view.position(from: view.beginningOfDocument, offset: edit.replacedRange.location),
                  let end = view.position(from: start, offset: edit.replacedRange.length),
                  let range = view.textRange(from: start, to: end) else { return }
            view.replace(range, withText: edit.replacement)
            view.selectedRange = edit.selection
            if lastEmittedText != mirror.text { textViewDidChange(view) }
        }

        private func insert(_ token: String, in view: LineNumberTextView) {
            view.insertText(token)
            if lastEmittedText != mirror.text { textViewDidChange(view) }
        }
    }
}

 
 
 
 
private final class CodeEditorKeyBar: UIInputView {
    struct Key {
        let identifier: String
        let label: String
        let symbol: ClashSymbol?
        let title: String?
        let action: () -> Void
    }

    static let height: CGFloat = 44

    init(keys: [Key]) {
        super.init(
            frame: CGRect(x: 0, y: 0, width: 0, height: Self.height),
            inputViewStyle: .keyboard
        )
        allowsSelfSizing = true
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: Self.height).isActive = true

        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        let stack = UIStackView(arrangedSubviews: keys.map(Self.button(for:)))
        stack.axis = .horizontal
         
         
         
        stack.distribution = .fillEqually
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
             
            stack.widthAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.widthAnchor, constant: -16),
            stack.widthAnchor.constraint(greaterThanOrEqualToConstant: CGFloat(keys.count) * 34),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func button(for key: Key) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        if let symbol = key.symbol {
            configuration.image = UIImage(
                systemName: symbol.name,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            )
        } else if let title = key.title {
            var attributed = AttributedString(title)
            attributed.font = UIFont.monospacedSystemFont(ofSize: 17, weight: .regular)
            configuration.attributedTitle = attributed
        }
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 4, bottom: 6, trailing: 4)
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in key.action() })
        button.tintColor = .label
        button.accessibilityIdentifier = key.identifier
        button.accessibilityLabel = key.label
        return button
    }
}

 
 
 
struct CodeEditorGutterLabel: Equatable {
    let number: Int
    let top: CGFloat
}

 
 
 
protocol CodeEditorGutterReporting: AnyObject {
     
    func gutterLabels() -> [CodeEditorGutterLabel]
     
    var gutterFrame: CGRect { get }
     
    var gutterDraws: Int { get }
     
    var drawnGutterLabels: [CodeEditorGutterLabel] { get }
     
     
    var lineTooLongToScroll: Bool { get }
     
     
    var highlightPasses: Int { get }
}

private final class LineNumberTextView: UITextView, CodeEditorGutterReporting {
    private let gutterWidth: CGFloat = 42
     
     
    private var pinchBaseline: CGFloat = 1

     
     
     
    var softWrap = CodeEditorSoftWrap.isOn {
        didSet {
            guard softWrap != oldValue else { return }
            applyWrapping()
        }
    }

    var textScale = CodeEditorTextScale.factor {
        didSet {
            guard textScale != oldValue else { return }
            applyFont()
        }
    }

    var showsLineNumbers = CodeEditorLineNumbers.isOn {
        didSet {
            guard showsLineNumbers != oldValue else { return }
            applyGutterInset()
            gutterView.isHidden = !showsLineNumbers
            layoutGutter()
        }
    }
    private var lineStarts = [0]
    private var highlightedRange = NSRange(location: 0, length: 0)
     
     
    private var changedSinceHighlight = 0

     
     
     
    func noteCharactersChanged(editedRange: NSRange, changeInLength delta: Int) {
        changedSinceHighlight += editedRange.length + max(0, editedRange.length - delta)
    }
     
     
    private var lastHighlightedVisibleRange: NSRange?
     
     
    var searchMatches: [NSRange] = [] {
        didSet {
            guard searchMatches != oldValue else { return }
            lastHighlightedVisibleRange = nil
            highlightVisibleSyntax()
        }
    }
    var currentSearchMatch: Int? {
        didSet {
            guard currentSearchMatch != oldValue else { return }
            lastHighlightedVisibleRange = nil
            highlightVisibleSyntax()
        }
    }
     
     
    var lineMark: CodeEditorLineMark? {
        didSet {
            guard lineMark != oldValue else { return }
            setNeedsLayout()
        }
    }

     
    func moveMark(_ edit: (inout CodeEditorLineMark) -> Bool) {
        guard var mark = lineMark else { return }
        lineMark = edit(&mark) ? mark : nil
    }
    private let markView = UIView()
    var language: CodeEditorLanguage = .yaml
    fileprivate let gutterView = GutterView()

    init() {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        layout.allowsNonContiguousLayout = true
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        super.init(frame: .zero, textContainer: container)
        configure()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configure() {
        backgroundColor = CodeEditorPalette.uiCanvas
        textColor = CodeEditorPalette.uiPrimaryText
        keyboardDismissMode = .interactive
        applyGutterInset()
        textContainer.lineFragmentPadding = 0
        alwaysBounceVertical = true
        autocorrectionType = .no
        autocapitalizationType = .none
        smartQuotesType = .no
        smartDashesType = .no
        spellCheckingType = .no
        adjustsFontForContentSizeCategory = true
        applyFont()
        applyWrapping()
        addGestureRecognizer(
            UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        )
        accessibilityLabel = "Code Editor"
        accessibilityIdentifier = "codeEditor.text"
         
        markView.backgroundColor = CodeEditorPalette.uiMark
        markView.isUserInteractionEnabled = false
        markView.isHidden = true
        insertSubview(markView, at: 0)
        gutterView.owner = self
        gutterView.isHidden = !showsLineNumbers
        gutterView.backgroundColor = .clear
        gutterView.isOpaque = false
        gutterView.isUserInteractionEnabled = false
        gutterView.contentMode = .redraw
        addSubview(gutterView)
    }

     
    var pendingPosition: CodeEditorViewport?
    var onPositionRestored: (() -> Void)?

     
     
     
     
     
     
     
     
     
     
     
     
     
    private(set) var documentWidth: CGFloat = 0

     
    static let widestDrawnWidth = CGFloat(SourceLineWidth.widestScrolledWidth)

     
     
    private(set) var lineTooLongToScroll = false {
        didSet {
            guard lineTooLongToScroll != oldValue else { return }
            onLineTooLongChange?(lineTooLongToScroll)
        }
    }
    var onLineTooLongChange: ((Bool) -> Void)?

     
     
    var wraps: Bool { softWrap || lineTooLongToScroll }

     
     
     
    var horizontalOffset: CGFloat = 0 {
        didSet {
            guard horizontalOffset != oldValue else { return }
            layoutGutter(redraws: false)
        }
    }

     
     
     
    override func scrollRangeToVisible(_ range: NSRange) {
        super.scrollRangeToVisible(range)
        revealAcross(range)
    }

     
     
    func revealAcross(_ range: NSRange) {
        guard !wraps, let across = superview as? CodeEditorAcrossView,
              range.location != NSNotFound, NSMaxRange(range) <= textStorage.length else { return }
         
        across.layoutIfNeeded()
        let span: CGRect
        if range.length == 0 {
            guard let position = position(from: beginningOfDocument, offset: range.location) else { return }
            span = caretRect(for: position)
        } else {
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            span = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
                .offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
        }
        guard span.minX.isFinite, span.maxX.isFinite else { return }
        across.reveal(from: span.minX - textContainerInset.left, to: span.maxX + textContainerInset.right)
    }

     
    private func markedBand(in rect: CGRect) -> CGRect? {
        guard let lineMark, textStorage.length > 0, rect.width > 0, rect.height > 0 else { return nil }
        let line = lineMark.line(in: textStorage.mutableString)
         
        let container = CGRect(x: 0, y: rect.minY - textContainerInset.top, width: max(1, textContainer.size.width), height: rect.height)
        let shown = layoutManager.characterRange(
            forGlyphRange: layoutManager.glyphRange(forBoundingRect: container, in: textContainer), actualGlyphRange: nil)
        guard line.location <= NSMaxRange(shown), NSMaxRange(line) >= shown.location,
              let rows = layoutManager.rows(ofLine: line, length: textStorage.length) else { return nil }
        return CGRect(x: 0, y: rows.minY + textContainerInset.top, width: max(bounds.width, contentSize.width), height: rows.height)
    }

     
     
    private func layoutMark() {
        let seen = CGRect(origin: contentOffset, size: bounds.size)
        let band = markedBand(in: seen)
        markView.isHidden = band == nil
        if let band, markView.frame != band { markView.frame = band }
         
         
        let clear = bounds.inset(by: adjustedContentInset)
        defer { lastClear = clear }
        guard clear.height < lastClear.height - 0.5, let lineMark,
              lineMark.keeps(selectedRange, in: textStorage.mutableString), let was = markedBand(in: lastClear),
              lastClear.insetBy(dx: 0, dy: -1).contains(CGRect(x: lastClear.minX, y: was.minY, width: 1, height: was.height)),
              was.maxY > clear.maxY + 0.5 else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let mark = self.lineMark, mark.keeps(self.selectedRange, in: self.textStorage.mutableString) else { return }
            self.scrollRangeToVisible(mark.line(in: self.textStorage.mutableString))
        }
    }

     
    private var lastClear = CGRect.zero

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutGutter(redraws: false)
        layoutMark()
        if let position = pendingPosition, bounds.width > 0, window != nil {
            pendingPosition = nil
            restore(position)
        }
    }

    private func restore(_ position: CodeEditorViewport) {
        let length = textStorage.length
        if length > 0 {
            let index = min(max(0, position.topCharacter), length - 1)
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: index, length: 1))
            let glyph = layoutManager.glyphIndexForCharacter(at: index)
            let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let top = -adjustedContentInset.top
            setContentOffset(
                CGPoint(x: contentOffset.x, y: max(top, line.minY + textContainerInset.top + top)),
                animated: false)
        }
         
         
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if position.editing, self.isEditable, self.window != nil {
                self.becomeFirstResponder()
                 
                 
                 
                 
                self.revealAcross(NSRange(location: NSMaxRange(self.selectedRange), length: 0))
            }
            self.onPositionRestored?()
        }
    }

     
    func topVisibleCharacter() -> Int {
        guard textStorage.length > 0 else { return 0 }
        let point = CGPoint(
            x: 0,
            y: contentOffset.y + adjustedContentInset.top - textContainerInset.top)
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        return min(character, textStorage.length - 1)
    }

     
     
     
     
     
     
     
    private func applySearchHighlight(in inspected: NSRange) {
        textStorage.removeAttribute(.backgroundColor, range: inspected)
        guard !searchMatches.isEmpty else { return }
        for (index, match) in searchMatches.enumerated() {
            let visible = NSIntersectionRange(match, inspected)
            guard visible.length > 0 else { continue }
            textStorage.addAttribute(
                .backgroundColor,
                value: index == currentSearchMatch
                    ? UIColor.systemYellow.withAlphaComponent(0.65)
                    : UIColor.systemYellow.withAlphaComponent(0.28),
                range: visible
            )
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory {
             
             
            applyFont()
        }
        highlightVisibleSyntax()
        gutterView.setNeedsDisplay()
    }

     
     
    func rebuildLineStarts(exact: Bool = false) {
        let began = DispatchTime.now().uptimeNanoseconds
        defer {
            ClashPerf.span(
                "editor.lineStarts",
                milliseconds: Double(
                    DispatchTime.now().uptimeNanoseconds - began
                ) / 1_000_000,
                detail: "lines=\(lineStarts.count)"
            )
        }
         
         
        lastHighlightedVisibleRange = nil
        let source = text as NSString
        lineStarts = [0]
        if softWrap {
            if source.length > 0 {
                for index in 0..<source.length where source.character(at: index) == 10 {
                    lineStarts.append(index + 1)
                }
            }
        } else {
             
            widestLineColumns = SourceLineWidth.widestColumns(in: source, range: NSRange(location: 0, length: source.length)) {
                self.lineStarts.append($0)
            }
            applyDocumentWidth(exact: exact)
        }
        gutterView.setNeedsDisplay()
    }

     
     
     
     
    func measureEdit(_ edited: NSRange) {
         
         
         
        guard !softWrap, !lineTooLongToScroll else { return }
        let source = textStorage.mutableString as NSString
        let widest = SourceLineWidth.widestColumns(in: source, range: SourceLineWidth.linesToMeasure(in: source, edited: edited))
        guard widest > widestLineColumns else { return }
        widestLineColumns = widest
        applyDocumentWidth(exact: false)
    }

     
     
    private var widestLineColumns = 0

     
    private var columnWidth: CGFloat {
        guard let font else { return 0 }
        return ("0" as NSString).size(withAttributes: [.font: font]).width
    }

     
     
     
     
     
     
     
     
     
     
    private func applyDocumentWidth(exact: Bool) {
        var wanted: CGFloat = 0
        var tooLong = false
        if !softWrap {
             
            if let next = SourceLineWidth.nextDocumentWidth(
                current: Double(documentWidth), columns: widestLineColumns, columnWidth: Double(columnWidth),
                insets: Double(textContainerInset.left + textContainerInset.right), exact: exact
            ) {
                wanted = CGFloat(next)
            } else {
                tooLong = true
            }
        }
        guard wanted != documentWidth || tooLong != lineTooLongToScroll else { return }
        documentWidth = wanted
        lineTooLongToScroll = tooLong
        superview?.setNeedsLayout()
        superview?.layoutIfNeeded()
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    func highlightVisibleSyntax(whileTyping: Bool = false) {
        let began = DispatchTime.now().uptimeNanoseconds
        defer {
            ClashPerf.span(
                "editor.highlight",
                milliseconds: Double(
                    DispatchTime.now().uptimeNanoseconds - began
                ) / 1_000_000,
                detail: "chars=\(text.utf16.count)"
            )
        }
        guard window != nil, !text.isEmpty else { return }
        let visible = CGRect(origin: contentOffset, size: bounds.size)
         
         
         
         
         
         
         
         
        layoutManager.ensureLayout(forBoundingRect: visible, in: textContainer)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: textContainer)
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let colouredFrom = highlightedRange.location + changedSinceHighlight
        let colouredTo = NSMaxRange(highlightedRange) - changedSinceHighlight
        if whileTyping, colouredFrom < colouredTo,
           characters.location >= colouredFrom,
           NSMaxRange(characters) <= colouredTo {
            return
        }
         
         
         
         
         
         
         
         
         
         
         
         
        let inspected = CodeSyntaxHighlighter.inspectedRange(
            for: characters, length: textStorage.length
        )
        if let lastInspected = lastHighlightedVisibleRange,
           NSEqualRanges(lastInspected, inspected) {
            return
        }
        lastHighlightedVisibleRange = inspected
        highlightPasses += 1
        let result = CodeSyntaxHighlighter.highlight(text, language: language, around: characters)
        let storageLength = textStorage.length
        let oldLocation = min(highlightedRange.location, storageLength)
        let oldLength = min(highlightedRange.length, storageLength - oldLocation)
        undoManager?.disableUndoRegistration()
        textStorage.beginEditing()
        if oldLength > 0 {
            textStorage.addAttribute(
                .foregroundColor,
                value: CodeEditorPalette.uiPrimaryText,
                range: NSRange(location: oldLocation, length: oldLength)
            )
        }
        highlightedRange = result.inspectedRange
        changedSinceHighlight = 0
        for token in result.tokens {
            textStorage.addAttribute(
                .foregroundColor,
                value: color(for: token.kind),
                range: token.range
            )
        }
        applySearchHighlight(in: result.inspectedRange)
        textStorage.endEditing()
        undoManager?.enableUndoRegistration()
        typingAttributes[.foregroundColor] = CodeEditorPalette.uiPrimaryText
    }

     
     
     
     
     
     
     
    final class GutterView: UIView {
        weak var owner: LineNumberTextView?

        override func draw(_ rect: CGRect) {
            guard let owner, let context = UIGraphicsGetCurrentContext() else { return }
            owner.gutterDraws += 1
            owner.drawGutter(in: context, bounds: bounds)
        }
    }

    func drawGutter(in context: CGContext, bounds gutterBounds: CGRect) {
        let began = DispatchTime.now().uptimeNanoseconds
        defer {
            ClashPerf.span(
                "editor.gutter",
                milliseconds: Double(
                    DispatchTime.now().uptimeNanoseconds - began
                ) / 1_000_000,
                detail: "lines=\(lineStarts.count)"
            )
        }
        context.setFillColor(CodeEditorPalette.uiGutter.cgColor)
        context.fill(gutterBounds)
        context.setFillColor(UIColor.separator.cgColor)
        context.fill(
            CGRect(x: gutterBounds.maxX - 0.5, y: gutterBounds.minY,
                   width: 0.5, height: gutterBounds.height)
        )

        let numberFont = UIFont.monospacedDigitSystemFont(
            ofSize: max(9, (font?.pointSize ?? 12) - 2),
            weight: .regular
        )
        let attributes: [NSAttributedString.Key: Any] = [
            .font: numberFont,
            .foregroundColor: CodeEditorPalette.uiSecondaryText
        ]
        let labels = gutterLabels()
        drawnGutterLabels = labels
        for label in labels {
            let value = "\(label.number)" as NSString
            let size = value.size(withAttributes: attributes)
            value.draw(
                 
                 
                at: CGPoint(x: gutterWidth - size.width - 7, y: label.top - contentOffset.y),
                withAttributes: attributes
            )
        }
    }

    var gutterFrame: CGRect { gutterView.frame }
    fileprivate(set) var gutterDraws = 0
    private(set) var highlightPasses = 0
    private(set) var drawnGutterLabels: [CodeEditorGutterLabel] = []

     
     
    func gutterLabels() -> [CodeEditorGutterLabel] {
         
         
        let source = text as NSString
        guard source.length > 0 else {
            return [CodeEditorGutterLabel(number: 1, top: textContainerInset.top)]
        }
        let visible = CGRect(origin: contentOffset, size: bounds.size)
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visible, in: textContainer)
        let characterRange = layoutManager.characterRange(
            forGlyphRange: glyphRange,
            actualGlyphRange: nil
        )
        let firstLine = max(0, lowerBound(lineStarts, characterRange.location) - 1)
        let end = NSMaxRange(characterRange)
        let lastCharacter = source.length - 1
        var labels: [CodeEditorGutterLabel] = []
        for lineIndex in firstLine..<lineStarts.count {
            let character = lineStarts[lineIndex]
            if character > end { break }
            let glyph = layoutManager.glyphIndexForCharacter(at: min(character, lastCharacter))
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
             
             
             
             
             
            let top = character > lastCharacter ? fragment.maxY : fragment.minY
            labels.append(CodeEditorGutterLabel(
                number: lineIndex + 1,
                top: top + textContainerInset.top
            ))
        }
        return labels
    }

     
     
     
     
     
    private func applyFont() {
        let size = UIFont.preferredFont(forTextStyle: .caption1).pointSize * textScale
        font = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        typingAttributes = [
            .font: font as Any,
            .foregroundColor: CodeEditorPalette.uiPrimaryText
        ]
        lastHighlightedVisibleRange = nil
        highlightVisibleSyntax()
         
         
        if !isPinching { applyDocumentWidth(exact: true) }
        layoutGutter()
    }

    private var isPinching = false

     
     
    private func applyWrapping() {
        if softWrap {
            widestLineColumns = 0
            applyDocumentWidth(exact: true)
        } else {
            rebuildLineStarts(exact: true)
        }
        superview?.setNeedsLayout()
    }

     
     
    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            pinchBaseline = textScale
            isPinching = true
        case .changed:
            textScale = min(
                max(pinchBaseline * gesture.scale, CodeEditorTextScale.range.lowerBound),
                CodeEditorTextScale.range.upperBound
            )
        case .ended, .cancelled, .failed:
            isPinching = false
            applyDocumentWidth(exact: true)
            CodeEditorTextScale.factor = textScale
        default:
            break
        }
    }

    private func applyGutterInset() {
        textContainerInset = UIEdgeInsets(
            top: 12,
            left: showsLineNumbers ? gutterWidth + 8 : ClashTheme.Spacing.row,
            bottom: 12,
            right: 12
        )
        applyDocumentWidth(exact: true)
    }

     
     
     
    private struct GutterBasis: Equatable {
        var top: CGFloat
        var size: CGSize
        var content: CGSize
    }

    private var drawnBasis: GutterBasis?

     
     
     
     
     
     
     
    func layoutGutter(redraws: Bool = true) {
        guard showsLineNumbers else { return }
         
         
        let frame = CGRect(x: contentOffset.x + horizontalOffset, y: contentOffset.y,
                           width: gutterWidth, height: bounds.height)
        if gutterView.frame != frame {
            gutterView.frame = frame
        }
        let basis = GutterBasis(top: contentOffset.y, size: bounds.size, content: contentSize)
        if redraws || basis != drawnBasis {
            drawnBasis = basis
            gutterView.setNeedsDisplay()
        }
    }

    private func lowerBound(_ values: [Int], _ target: Int) -> Int {
        var low = 0
        var high = values.count
        while low < high {
            let mid = (low + high) / 2
            if values[mid] < target { low = mid + 1 } else { high = mid }
        }
        return low
    }

    private func color(for kind: CodeHighlightKind) -> UIColor {
        switch kind {
        case .key: return CodeEditorPalette.uiKey
        case .string: return CodeEditorPalette.uiString
        case .number: return CodeEditorPalette.uiNumber
        case .literal: return CodeEditorPalette.uiLiteral
        case .comment: return CodeEditorPalette.uiComment
        case .keyword: return CodeEditorPalette.uiLiteral
        }
    }
}
 
 
 
 
 
 
private final class CodeEditorAcrossView: UIScrollView, UIScrollViewDelegate {
    let textView: LineNumberTextView

    init(textView: LineNumberTextView) {
        self.textView = textView
        super.init(frame: .zero)
        delegate = self
         
         
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        alwaysBounceVertical = false
        backgroundColor = CodeEditorPalette.uiCanvas
        addSubview(textView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let unwrapped = !textView.wraps
        let width = unwrapped ? max(bounds.width, textView.documentWidth) : bounds.width
        let frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
        if textView.frame != frame { textView.frame = frame }
        let size = CGSize(width: width, height: bounds.height)
        if contentSize != size { contentSize = size }
        alwaysBounceHorizontal = unwrapped
        if !unwrapped, contentOffset.x != 0 { contentOffset.x = 0 }
        follow()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        follow()
    }

    private func follow() {
        textView.horizontalOffset = contentOffset.x
        let right = max(0, textView.bounds.width - contentOffset.x - bounds.width)
        if textView.verticalScrollIndicatorInsets.right != right {
            textView.verticalScrollIndicatorInsets.right = right
        }
    }

     
     
    func reveal(from minX: CGFloat, to maxX: CGFloat) {
        var x = contentOffset.x
        if minX < x || maxX - minX >= bounds.width {
            x = minX
        } else if maxX > x + bounds.width {
            x = maxX - bounds.width
        }
        x = min(max(0, x), max(0, contentSize.width - bounds.width))
        if x != contentOffset.x {
            setContentOffset(CGPoint(x: x, y: contentOffset.y), animated: false)
        }
    }
}
#else
private struct CodeTextEditor: NSViewRepresentable {
    @Binding var text: String
    let language: CodeEditorLanguage
    @Binding var selection: NSRange
    let command: CodeEditorCommand?
    let history: CodeEditorHistory
    let isEditable: Bool
     
    var diagnostic: CodeEditorDiagnostic?
     
     
    var matches: [NSRange] = []
    var currentMatch: Int?
     
    var showsKeyBar = false
     
    var showsLineNumbers = true
    var softWrap = true
    var onFind: (() -> Void)?
    var typing: Binding<Bool>?
     
    var position: CodeEditorViewport?
    var onPositionChange: ((CodeEditorViewport) -> Void)?
     
     
    var onLineTooLong: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

     
     
     
     
     
    func makeNSView(context: Context) -> NSScrollView {
        ClashPerf.measure("editor.makeNSView") { madeNSView(context: context) }
    }

    private func madeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = CodeEditorPalette.uiCanvas
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        let view = LineNumberTextView(frame: .zero)
        view.delegate = context.coordinator
        view.language = language
        view.isEditable = isEditable
        view.isSelectable = true
        view.minSize = .zero
        view.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainer?.containerSize = NSSize(
            width: scrollView.contentSize.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        view.textContainer?.widthTracksTextView = true
        scrollView.documentView = view
        view.onLineTooLongChange = { [weak coordinator = context.coordinator] tooLong in
             
            DispatchQueue.main.async { coordinator?.parent.onLineTooLong?(tooLong) }
        }
         
         
        scrollView.verticalRulerView = ClashMacLineNumberRuler(
            textView: view, scrollView: scrollView
        )
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = showsLineNumbers
         
         
         
         
         
         
         
         
        view.string = text
         
         
         
         
        view.softWrap = softWrap
        view.measureLines()
        view.setSelectedRange(selection)
        context.coordinator.observeScrolling(of: scrollView, textView: view)

        history.attach(to: text)
        context.coordinator.lastEmittedText = text
        context.coordinator.mirror.reset(to: text)
         
        view.textStorage?.delegate = context.coordinator
        DispatchQueue.main.async { view.highlightVisibleSyntax() }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        ClashPerf.measure("editor.updateNSView") {
            updatedNSView(scrollView, context: context)
        }
    }

    private func updatedNSView(
        _ scrollView: NSScrollView, context: Context
    ) {
        guard let view = scrollView.documentView as? LineNumberTextView else {
            return
        }
        context.coordinator.parent = self
        view.language = language
        view.isEditable = isEditable
        view.searchMatches = matches
        view.currentSearchMatch = currentMatch
        if scrollView.rulersVisible != showsLineNumbers {
            scrollView.rulersVisible = showsLineNumbers
        }
        var externallyReplacedText = false
         
         
         
         
         
        if text != context.coordinator.lastEmittedText,
           view.window?.firstResponder !== view || context.coordinator.markedSinceTyping
        {
            context.coordinator.isUpdating = true
            view.moveMark { $0.textReplaced(context.coordinator.lastEmittedText, with: text) }
            view.string = text
            view.undoManager?.removeAllActions()
            history.reset(to: text)
            context.coordinator.lastEmittedText = text
            context.coordinator.mirror.reset(to: text)
            context.coordinator.isUpdating = false
             
             
            view.invalidateHighlightCache()
            externallyReplacedText = true
        }
         
         
        if context.coordinator.markedID != diagnostic?.id,
           diagnostic == nil || text == context.coordinator.lastEmittedText {
            context.coordinator.markedID = diagnostic?.id
            view.lineMark = diagnostic.flatMap { CodeEditorLineMark($0, in: text) }
        }
         
        if view.softWrap != softWrap || externallyReplacedText {
            view.softWrap = softWrap
            view.measureLines()
        }
        if let command, context.coordinator.lastCommandID != command.id {
            context.coordinator.lastCommandID = command.id
            let action = command.action
            DispatchQueue.main.async {
                [weak view, weak coordinator = context.coordinator] in
                guard let view, let coordinator else { return }
                coordinator.perform(action, in: view)
            }
        }
        if externallyReplacedText { view.highlightVisibleSyntax() }
    }

    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var parent: CodeTextEditor
        var mirror = CodeEditorTextMirror(text: "")

        func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorageEditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            guard !isUpdating, editedMask.contains(.editedCharacters) else { return }
             
            observedTextView?.moveMark {
                $0.textEdited(editedRange, changeInLength: delta, from: mirror.text as NSString, to: textStorage.mutableString)
            }
            mirror.apply(
                editedRange: editedRange,
                changeInLength: delta,
                storage: textStorage.mutableString
            )
             
             
            editedSinceChange = SourceLineWidth.edited(editedSinceChange, then: editedRange, changeInLength: delta)
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            (textView as? LineNumberTextView)?.noteReplacement(of: affectedCharRange, with: replacementString)
            return true
        }
         
        var editedSinceChange: NSRange?
        var lastCommandID: UUID?
         
        var markedID: UUID?
        var isUpdating = false
        var highlightWorkItem: DispatchWorkItem?
        var scrollHighlightWorkItem: DispatchWorkItem?
        var lastEmittedText = ""
         
         
         
        var markedSinceTyping = false
        weak var observedTextView: LineNumberTextView?

        init(parent: CodeTextEditor) { self.parent = parent }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

         
         
         
         
         
         
        func observeScrolling(
            of scrollView: NSScrollView,
            textView: LineNumberTextView
        ) {
            NotificationCenter.default.removeObserver(
                self,
                name: NSView.boundsDidChangeNotification,
                object: nil
            )
            NotificationCenter.default.removeObserver(
                self,
                name: NSView.frameDidChangeNotification,
                object: nil
            )
            observedTextView = textView
             
             
            scrollView.contentView.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(visibleFrameDidChange(_:)),
                name: NSView.frameDidChangeNotification,
                object: scrollView.contentView
            )
            scrollView.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(visibleBoundsDidChange(_:)),
                name: NSView.boundsDidChangeNotification,
                object: scrollView.contentView
            )
        }

        @objc private func visibleFrameDidChange(_ notification: Notification) {
            observedTextView?.seenRectDidChange()
            seenWidthMayHaveChanged(notification.object as? NSClipView)
        }

         
         
         
        private var lastSeenWidth: CGFloat = -1
        private var seenWidthPass: DispatchWorkItem?
        private func seenWidthMayHaveChanged(_ clip: NSClipView?) {
            guard let clip else { return }
            let seen = clip.bounds.width - clip.contentInsets.left - clip.contentInsets.right
            guard seen != lastSeenWidth, seenWidthPass == nil else { return }
            let pass = DispatchWorkItem { [weak self, weak clip] in
                guard let self else { return }
                seenWidthPass = nil
                if let clip { lastSeenWidth = clip.bounds.width - clip.contentInsets.left - clip.contentInsets.right }
                observedTextView?.visibleWidthDidChange()
            }
            seenWidthPass = pass
            DispatchQueue.main.async(execute: pass)
        }

         
         
        @objc private func visibleBoundsDidChange(_ notification: Notification) {
            guard notification.object is NSClipView else { return }
             
             
            seenWidthMayHaveChanged(notification.object as? NSClipView)
            observedTextView?.seenRectDidChange()
            scrollHighlightWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak view = observedTextView] in
                view?.highlightVisibleSyntax()
            }
            scrollHighlightWorkItem = workItem
            DispatchQueue.main.asyncAfter(
                deadline: .now() + 0.04,
                execute: workItem
            )
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdating,
                  let view = notification.object as? LineNumberTextView
            else { return }
             
             
             
             
             
             
             
            let emitted = mirror.text
            parent.history.recordChange(
                from: lastEmittedText,
                to: emitted
            )
            markedSinceTyping = false
            lastEmittedText = emitted
            parent.text = emitted
             
             
             
             
            view.invalidateHighlightCache()
             
             
             
            if let edited = editedSinceChange {
                editedSinceChange = nil
                view.measureEdit(edited)
            }
            highlightWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak view] in
                 
                 
                view?.measureAtPause()
                view?.highlightVisibleSyntax()
            }
            highlightWorkItem = workItem
            DispatchQueue.main.asyncAfter(
                deadline: .now() + 0.12,
                execute: workItem
            )
        }

        func textViewDidChangeSelection(
            _ notification: Notification
        ) {
            guard !isUpdating,
                  let view = notification.object as? NSTextView
            else { return }
            parent.selection = view.selectedRange()
        }

        func perform(
            _ action: CodeEditorCommand.Action,
            in view: LineNumberTextView
        ) {
            if action.claimsFocus {
                view.window?.makeFirstResponder(view)
            }
            switch action {
            case .undo:
                undo(in: view)
            case .redo:
                redo(in: view)
            case .cut:
                view.cut(nil)
            case .copy:
                view.copy(nil)
            case .paste:
                view.paste(nil)
            case .selectAll:
                view.selectAll(nil)
            case .select(let range), .mark(let range, _):
                let length = (view.string as NSString).length
                let safeLocation = min(max(0, range.location), length)
                let safeLength = min(
                    max(0, range.length),
                    length - safeLocation
                )
                let safeRange = NSRange(
                    location: safeLocation,
                    length: safeLength
                )
                if case .mark = action {
                     
                    view.setSelectedRange(NSRange(location: safeLocation, length: 0))
                } else {
                    view.setSelectedRange(safeRange)
                }
                view.scrollRangeToVisible(safeRange)
                if action.claimsFocus { markedSinceTyping = true }
            }
        }

        private func undo(in view: LineNumberTextView) {
            guard let target = parent.history.undo(from: view.string) else {
                return
            }
            restore(target, in: view)
        }

        private func redo(in view: LineNumberTextView) {
            guard let target = parent.history.redo(from: view.string) else {
                return
            }
            restore(target, in: view)
        }

        private func restore(
            _ text: String,
            in view: LineNumberTextView
        ) {
            isUpdating = true
            let selectedLocation = min(
                view.selectedRange().location,
                (text as NSString).length
            )
            view.moveMark { $0.textReplaced(lastEmittedText, with: text) }
            view.string = text
            mirror.reset(to: text)
             
            editedSinceChange = nil
            view.measureLines()
            let selectedRange = NSRange(
                location: selectedLocation,
                length: 0
            )
            view.setSelectedRange(selectedRange)
            lastEmittedText = text
            parent.text = text
            parent.selection = selectedRange
            isUpdating = false
             
             
             
            view.invalidateHighlightCache()
            view.highlightVisibleSyntax()
        }
    }
}

private final class LineNumberTextView: NSTextView {
    private var highlightedRange = NSRange(location: 0, length: 0)
     
     
     
     
     
     
     
    private var lastHighlightedInspectedRange: NSRange?

     
     
     
     
     
     
     
    var softWrap = true

     
     
     
    private(set) var lineTooLongToScroll = false {
        didSet {
            guard lineTooLongToScroll != oldValue else { return }
            onLineTooLongChange?(lineTooLongToScroll)
        }
    }
    var onLineTooLongChange: ((Bool) -> Void)?

     
     
    var wraps: Bool { softWrap || lineTooLongToScroll }

     
    private var widestLineColumns = 0

     
     
    private(set) var documentWidth: CGFloat = 0

     
    private var columnWidth: CGFloat {
        let font = self.font ?? NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize(for: .small), weight: .regular)
        return ("0" as NSString).size(withAttributes: [.font: font]).width
    }

     
     
     
    func measureLines() {
        if softWrap {
            widestLineColumns = 0
        } else {
            let source = (textStorage?.mutableString ?? NSMutableString()) as NSString
            widestLineColumns = SourceLineWidth.widestColumns(in: source, range: NSRange(location: 0, length: source.length))
        }
        widestMayBeShorter = false
        applyDocumentWidth(exact: true)
    }

     
     
     
     
     
    func measureEdit(_ edited: NSRange) {
         
         
        guard !softWrap, !lineTooLongToScroll, let storage = textStorage else { return }
        let source = storage.mutableString as NSString
        let widest = SourceLineWidth.widestColumns(in: source, range: SourceLineWidth.linesToMeasure(in: source, edited: edited))
        guard widest > widestLineColumns else { return }
        widestLineColumns = widest
        applyDocumentWidth(exact: false)
    }

     
     
    private(set) var widestMayBeShorter = false

     
     
     
     
     
     
     
    func noteReplacement(of range: NSRange, with replacement: String?) {
        guard !softWrap, !lineTooLongToScroll, !widestMayBeShorter,
              let storage = textStorage, NSMaxRange(range) <= storage.length else { return }
        let breaksTheLine = replacement?.unicodeScalars.contains { [0x0A, 0x0D, 0x2028, 0x2029].contains($0.value) } == true
        guard range.length > 0 || breaksTheLine else { return }
        let source = storage.mutableString as NSString
        let touched = SourceLineWidth.widestColumns(in: source, range: SourceLineWidth.linesToMeasure(in: source, edited: range))
        if touched >= widestLineColumns { widestMayBeShorter = true }
    }

     
     
     
     
     
     
    func measureAtPause() {
        guard !softWrap, lineTooLongToScroll || widestMayBeShorter else { return }
        measureLines()
    }

     
     
    private var seenWidth: CGFloat {
        guard let clip = enclosingScrollView?.contentView else { return 0 }
        return max(clip.bounds.width - clip.contentInsets.left - clip.contentInsets.right, 0)
    }

     
    func visibleWidthDidChange() {
        guard appliedWraps == false else { return }
        setWidth(max(documentWidth, seenWidth))
    }

    private func setWidth(_ width: CGFloat) {
        guard width > 0, abs(frame.width - width) > 0.5 else { return }
        setFrameSize(NSSize(width: width, height: frame.height))
    }

    private var appliedWraps: Bool?

    private func applyDocumentWidth(exact: Bool) {
        var wanted: CGFloat = 0
        var tooLong = false
        if !softWrap {
             
            let padding = (textContainer?.lineFragmentPadding ?? 0) * 2
            if let next = SourceLineWidth.nextDocumentWidth(
                current: Double(documentWidth), columns: widestLineColumns, columnWidth: Double(columnWidth),
                insets: Double(textContainerInset.width * 2 + padding), exact: exact
            ) {
                wanted = CGFloat(next)
            } else {
                tooLong = true
            }
        }
        documentWidth = wanted
        lineTooLongToScroll = tooLong
        guard let scrollView = enclosingScrollView else { return }
        guard appliedWraps != wraps else {
            if !wraps { setWidth(max(documentWidth, seenWidth)) }
            return
        }
        if appliedWraps == nil {
             
             
            appliedWraps = wraps
            if !wraps { unwrap(in: scrollView) }
            return
        }
        appliedWraps = wraps
        let clip = scrollView.contentView
         
         
         
        let top = topRow()
        let before = clip.bounds.minY
        if wraps {
            scrollView.hasHorizontalScroller = false
            autoresizingMask = [.width]
            textContainer?.widthTracksTextView = true
            setWidth(seenWidth)
            textContainer?.containerSize = NSSize(width: max(frame.width - textContainerInset.width * 2, 0), height: .greatestFiniteMagnitude)
        } else {
            unwrap(in: scrollView)
        }
         
         
         
        var origin = clip.bounds.origin
        if let top, let layoutManager, let container = textContainer, top.character < (textStorage?.length ?? 0) {
            let now = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: top.character), effectiveRange: nil)
             
             
            layoutManager.ensureLayout(forBoundingRect: NSRect(x: 0, y: now.minY, width: 1, height: clip.bounds.height), in: container)
            sizeToFit()
            origin.y = before + now.minY - top.y
        }
        clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin)
        scrollView.reflectScrolledClipView(clip)
        scrollView.verticalRulerView?.needsDisplay = true
    }

     
     
     
     
     
     
     
     
     
    private func unwrap(in scrollView: NSScrollView) {
        scrollView.hasHorizontalScroller = true
        autoresizingMask = []
        textContainer?.widthTracksTextView = false
        textContainer?.containerSize = NSSize(width: CGFloat(SourceLineWidth.widestScrolledWidth), height: .greatestFiniteMagnitude)
        setWidth(max(documentWidth, seenWidth))
    }

     
    private func topRow() -> (character: Int, y: CGFloat)? {
        guard let layoutManager, let container = textContainer, (textStorage?.length ?? 0) > 0 else { return nil }
        let point = NSPoint(x: 0, y: max(visibleRect.minY - textContainerOrigin.y, 0))
        let glyph = layoutManager.glyphIndex(for: point, in: container)
        let row = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        return (layoutManager.characterIndexForGlyph(at: glyph), row.minY)
    }

     
     
     
     
    func invalidateHighlightCache() {
        lastHighlightedInspectedRange = nil
    }
    var language: CodeEditorLanguage = .yaml

     
    var lineMark: CodeEditorLineMark? {
        didSet {
            guard lineMark != oldValue else { return }
            needsDisplay = true
        }
    }

     
    func moveMark(_ edit: (inout CodeEditorLineMark) -> Bool) {
        guard var mark = lineMark else { return }
        lineMark = edit(&mark) ? mark : nil
    }

     
    private func markedBand(in rect: NSRect) -> NSRect? {
        guard let lineMark, let layoutManager, let textContainer, let textStorage,
              textStorage.length > 0, rect.width > 0, rect.height > 0 else { return nil }
        let origin = textContainerOrigin
        let line = lineMark.line(in: textStorage.mutableString)
        let shown = layoutManager.characterRange(
            forGlyphRange: layoutManager.glyphRange(
                 
                forBoundingRect: NSRect(x: 0, y: rect.minY - origin.y, width: max(1, textContainer.size.width), height: rect.height),
                in: textContainer),
            actualGlyphRange: nil)
        guard line.location <= NSMaxRange(shown), NSMaxRange(line) >= shown.location,
              let rows = layoutManager.rows(ofLine: line, length: textStorage.length) else { return nil }
        return NSRect(x: 0, y: rows.minY + origin.y, width: bounds.width, height: rows.height)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let band = markedBand(in: rect)?.intersection(rect), !band.isEmpty else { return }
        CodeEditorPalette.uiMark.setFill()
        band.fill(using: .sourceOver)
    }

     
    private var lastSeen = NSRect.zero

     
     
    func seenRectDidChange() {
        let seen = visibleRect
        defer { lastSeen = seen }
        guard seen.height < lastSeen.height - 0.5, let lineMark, let textStorage,
              lineMark.keeps(selectedRange(), in: textStorage.mutableString), let was = markedBand(in: lastSeen),
              was.minY >= lastSeen.minY - 1, was.maxY <= lastSeen.maxY + 1, was.maxY > seen.maxY + 0.5 else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let text = self.textStorage?.mutableString, let mark = self.lineMark,
                  mark.keeps(self.selectedRange(), in: text) else { return }
            self.scrollRangeToVisible(mark.line(in: text))
        }
    }

     
     
     
     
     
     
     
    var searchMatches: [NSRange] = [] {
        didSet {
            guard searchMatches != oldValue else { return }
            lastHighlightedInspectedRange = nil
            highlightVisibleSyntax()
        }
    }

    var currentSearchMatch: Int? {
        didSet {
            guard currentSearchMatch != oldValue else { return }
            lastHighlightedInspectedRange = nil
            highlightVisibleSyntax()
        }
    }

    override init(frame frameRect: NSRect) {
         
         
        super.init(frame: frameRect)
    }

    override init(
        frame frameRect: NSRect,
        textContainer container: NSTextContainer?
    ) {
        super.init(frame: frameRect, textContainer: container)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

     
     
     
     
     
     
     
     
     
     
     
    private var timedFirstDraw = false

    override func viewDidMoveToWindow() {
        ClashPerf.measure("editor.viewDidMoveToWindow") {
            super.viewDidMoveToWindow()
        }
    }

    override func layout() {
        ClashPerf.measure("editor.layout") { super.layout() }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !timedFirstDraw else {
            super.draw(dirtyRect)
            return
        }
        timedFirstDraw = true
        ClashPerf.measure("editor.firstDraw") { super.draw(dirtyRect) }
    }

    private func configure() {
        drawsBackground = true
        backgroundColor = CodeEditorPalette.uiCanvas
        textColor = CodeEditorPalette.uiPrimaryText
        textContainerInset = NSSize(width: 12, height: 12)
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        font = NSFont.monospacedSystemFont(
            ofSize: NSFont.systemFontSize(for: .small),
            weight: .regular
        )
        typingAttributes = [
            .font: font as Any,
            .foregroundColor: CodeEditorPalette.uiPrimaryText,
        ]
        setAccessibilityLabel("Code Editor")
        setAccessibilityIdentifier("codeEditor.text")
    }

    func highlightVisibleSyntax() {
        guard window != nil, !string.isEmpty,
              let layoutManager,
              let textContainer,
              let textStorage
        else { return }
         
         
         
         
         
         
         
         
         
         
        layoutManager.ensureLayout(
            forBoundingRect: visibleRect,
            in: textContainer
        )
        let glyphs = layoutManager.glyphRange(
            forBoundingRect: visibleRect,
            in: textContainer
        )
        let characters = layoutManager.characterRange(
            forGlyphRange: glyphs,
            actualGlyphRange: nil
        )
         
         
         
         
         
         
        let inspected = CodeSyntaxHighlighter.inspectedRange(
            for: characters, length: textStorage.length
        )
        if let last = lastHighlightedInspectedRange,
           NSEqualRanges(last, inspected) {
            return
        }
        lastHighlightedInspectedRange = inspected
        let result = CodeSyntaxHighlighter.highlight(
            string,
            language: language,
            around: characters
        )
         
         
         
         
         
         
         
         
         
         
        let storageLength = textStorage.length
        let oldLocation = min(highlightedRange.location, storageLength)
        let oldLength = min(
            highlightedRange.length,
            storageLength - oldLocation
        )
        if oldLength > 0 {
            layoutManager.removeTemporaryAttribute(
                .foregroundColor,
                forCharacterRange: NSRange(
                    location: oldLocation, length: oldLength
                )
            )
        }
        highlightedRange = result.inspectedRange
        for token in result.tokens {
            layoutManager.addTemporaryAttribute(
                .foregroundColor,
                value: color(for: token.kind),
                forCharacterRange: token.range
            )
        }
        applySearchHighlight(in: inspected, layoutManager: layoutManager)
        typingAttributes[.foregroundColor] =
            CodeEditorPalette.uiPrimaryText
    }

     
     
     
    private func applySearchHighlight(
        in inspected: NSRange,
        layoutManager: NSLayoutManager
    ) {
        layoutManager.removeTemporaryAttribute(
            .backgroundColor, forCharacterRange: inspected
        )
        guard !searchMatches.isEmpty else { return }
        for (index, match) in searchMatches.enumerated() {
            let visible = NSIntersectionRange(match, inspected)
            guard visible.length > 0 else { continue }
            layoutManager.addTemporaryAttribute(
                .backgroundColor,
                value: index == currentSearchMatch
                    ? NSColor.systemYellow.withAlphaComponent(0.65)
                    : NSColor.systemYellow.withAlphaComponent(0.28),
                forCharacterRange: visible
            )
        }
    }

    private func color(for kind: CodeHighlightKind) -> NSColor {
        switch kind {
        case .key: CodeEditorPalette.uiKey
        case .string: CodeEditorPalette.uiString
        case .number: CodeEditorPalette.uiNumber
        case .literal, .keyword: CodeEditorPalette.uiLiteral
        case .comment: CodeEditorPalette.uiComment
        }
    }
}
#endif

private extension NSLayoutManager {
     
     
    func rows(ofLine line: NSRange, length: Int) -> CGRect? {
        guard line.location < length else {
            return extraLineFragmentRect.height > 0 ? extraLineFragmentRect : nil
        }
        let glyphs = glyphRange(
            forCharacterRange: NSRange(location: line.location, length: max(1, line.length)), actualCharacterRange: nil)
        guard glyphs.length > 0 else { return nil }
        return lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
            .union(lineFragmentRect(forGlyphAt: NSMaxRange(glyphs) - 1, effectiveRange: nil))
    }
}

 
 
private enum CodeEditorPalette {
#if canImport(UIKit)
    private static func adaptive(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light }
    }

    static let uiCanvas = adaptive(
        light: .secondarySystemGroupedBackground,
        dark: UIColor(red: 0.075, green: 0.075, blue: 0.085, alpha: 1)
    )
    static let uiGutter = adaptive(
        light: .systemGroupedBackground,
        dark: UIColor(red: 0.105, green: 0.105, blue: 0.115, alpha: 1)
    )
     
    static let uiMark = UIColor.systemRed.withAlphaComponent(0.24)
    static let uiPrimaryText = UIColor.label
    static let uiSecondaryText = UIColor.secondaryLabel
    static let uiKey = adaptive(
        light: UIColor(red: 0.55, green: 0.35, blue: 0.02, alpha: 1),
        dark: UIColor(red: 0.78, green: 0.57, blue: 0.13, alpha: 1)
    )
    static let uiString = adaptive(
        light: UIColor(red: 0.05, green: 0.48, blue: 0.18, alpha: 1),
        dark: UIColor(red: 0.20, green: 0.82, blue: 0.37, alpha: 1)
    )
    static let uiNumber = adaptive(
        light: UIColor(red: 0.72, green: 0.32, blue: 0.02, alpha: 1),
        dark: UIColor(red: 0.96, green: 0.63, blue: 0.16, alpha: 1)
    )
    static let uiLiteral = adaptive(
        light: UIColor(red: 0.00, green: 0.35, blue: 0.72, alpha: 1),
        dark: UIColor(red: 0.20, green: 0.68, blue: 0.91, alpha: 1)
    )
    static let uiComment = UIColor.tertiaryLabel

    static let canvas = Color(uiColor: uiCanvas)
    static let primaryText = Color(uiColor: uiPrimaryText)
    static let secondaryText = Color(uiColor: uiSecondaryText)
    static let accent = Color(uiColor: .systemBlue)
    static let border = Color(uiColor: .separator)
#else
    private static func adaptive(
        light: NSColor,
        dark: NSColor
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? dark
                : light
        }
    }

    static let uiCanvas = adaptive(
        light: .controlBackgroundColor,
        dark: NSColor(
            calibratedRed: 0.075,
            green: 0.075,
            blue: 0.085,
            alpha: 1
        )
    )
    static let uiGutter = adaptive(
        light: .windowBackgroundColor,
        dark: NSColor(
            calibratedRed: 0.105,
            green: 0.105,
            blue: 0.115,
            alpha: 1
        )
    )
     
     
    static let uiMark = NSColor.systemRed.withAlphaComponent(0.32)
    static let uiPrimaryText = NSColor.labelColor
    static let uiSecondaryText = NSColor.secondaryLabelColor
    static let uiKey = adaptive(
        light: NSColor(
            calibratedRed: 0.55,
            green: 0.35,
            blue: 0.02,
            alpha: 1
        ),
        dark: NSColor(
            calibratedRed: 0.78,
            green: 0.57,
            blue: 0.13,
            alpha: 1
        )
    )
    static let uiString = adaptive(
        light: NSColor(
            calibratedRed: 0.05,
            green: 0.48,
            blue: 0.18,
            alpha: 1
        ),
        dark: NSColor(
            calibratedRed: 0.20,
            green: 0.82,
            blue: 0.37,
            alpha: 1
        )
    )
    static let uiNumber = adaptive(
        light: NSColor(
            calibratedRed: 0.72,
            green: 0.32,
            blue: 0.02,
            alpha: 1
        ),
        dark: NSColor(
            calibratedRed: 0.96,
            green: 0.63,
            blue: 0.16,
            alpha: 1
        )
    )
    static let uiLiteral = adaptive(
        light: NSColor(
            calibratedRed: 0.00,
            green: 0.35,
            blue: 0.72,
            alpha: 1
        ),
        dark: NSColor(
            calibratedRed: 0.20,
            green: 0.68,
            blue: 0.91,
            alpha: 1
        )
    )
    static let uiComment = NSColor.tertiaryLabelColor

    static let canvas = Color(nsColor: uiCanvas)
    static let primaryText = Color(nsColor: uiPrimaryText)
    static let secondaryText = Color(nsColor: uiSecondaryText)
    static let accent = Color(nsColor: .systemBlue)
    static let border = Color(nsColor: .separatorColor)
#endif
}
