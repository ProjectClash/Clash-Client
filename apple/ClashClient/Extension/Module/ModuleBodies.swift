#if os(iOS) || os(macOS)
import Compression
import Darwin
import Foundation
import zlib

 
 
 
 
 
 
 
 

enum ModuleContentCoding: Equatable, Sendable {
    case identity
    case gzip
    case deflate
    case brotli
    case unsupported(String)

     
    static func parse(_ header: String?) -> [ModuleContentCoding] {
        guard let header else { return [] }
        return header.split(separator: ",").compactMap { raw in
            switch raw.trimmingCharacters(in: .whitespaces).lowercased() {
            case "", "identity": return nil
            case "gzip", "x-gzip": return .gzip
            case "deflate": return .deflate
            case "br": return .brotli
            case let other: return .unsupported(other)
            }
        }
    }
}

struct ModuleDecodeResult: Equatable, Sendable {
    let data: Data
     
    let outputLimitExceeded: Bool
}

enum ModuleBodyDecoderError: Error, Equatable, Sendable {
    case corrupt(String)
    case unsupported(String)
     
    case windowTooLarge(Int)

     
    var reason: String {
        switch self {
        case .corrupt(let why): return "corrupt: \(why)"
        case .unsupported(let coding): return "\(coding) is not decoded"
        case .windowTooLarge(let window): return "its brotli window is \(window) bytes"
        }
    }
}

enum ModuleBodyDecoder {
    static let chunkSize = 32 * 1024

     
     
     
    static func decode(_ body: Data, coding: ModuleContentCoding, maximumOutputLength: Int) throws -> ModuleDecodeResult {
        let maximumOutputLength = max(0, maximumOutputLength)
        switch coding {
        case .identity:
            #if os(iOS)
             
             
            guard body.count > maximumOutputLength else { return ModuleDecodeResult(data: body, outputLimitExceeded: false) }
            #endif
             
             
             
             
            return ModuleDecodeResult(data: Data(body.prefix(maximumOutputLength)), outputLimitExceeded: body.count > maximumOutputLength)
        case .gzip:
            return try inflateBody(body, windowBits: 15 + 16, maximumOutputLength: maximumOutputLength)
        case .deflate:
            do {
                return try inflateBody(body, windowBits: 15, maximumOutputLength: maximumOutputLength)
            } catch ModuleBodyDecoderError.corrupt {
                 
                return try inflateBody(body, windowBits: -15, maximumOutputLength: maximumOutputLength)
            }
        case .brotli:
            return try brotliBody(body, maximumOutputLength: maximumOutputLength)
        case .unsupported(let name):
            throw ModuleBodyDecoderError.unsupported(name)
        }
    }

     
     
    static func brotliWindowBytes(_ body: Data) -> Int? {
        guard let first = body.first else { return nil }
        let windowBits: Int
        if first & 0x01 == 0 {
            windowBits = 16
        } else if Int(first >> 1) & 0x07 != 0 {
            windowBits = 17 + Int(first >> 1) & 0x07
        } else {
            let extended = Int(first >> 4) & 0x07
            if extended == 1 { return nil }
            windowBits = extended == 0 ? 17 : 8 + extended
        }
        return (1 << windowBits) - 16
    }

    private static func inflateBody(_ body: Data, windowBits: Int32, maximumOutputLength: Int) throws -> ModuleDecodeResult {
         
        let stream = UnsafeMutablePointer<z_stream>.allocate(capacity: 1)
        stream.initialize(to: z_stream())
        defer {
            stream.deinitialize(count: 1)
            stream.deallocate()
        }
        guard inflateInit2_(stream, windowBits, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ModuleBodyDecoderError.corrupt("zlib could not start")
        }
        defer { inflateEnd(stream) }
        let chunk = UnsafeMutablePointer<Bytef>.allocate(capacity: chunkSize)
        defer { chunk.deallocate() }
        var output = Data()
        var exceeded = false
        var status: Int32 = Z_OK
         
        body.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
            stream.pointee.next_in = UnsafeMutablePointer(mutating: source.bindMemory(to: Bytef.self).baseAddress)
            stream.pointee.avail_in = uInt(source.count)
            reading: while true {
                stream.pointee.next_out = chunk
                stream.pointee.avail_out = uInt(chunkSize)
                status = zlib.inflate(stream, Z_NO_FLUSH)
                let produced = chunkSize - Int(stream.pointee.avail_out)
                if output.count + produced > maximumOutputLength {
                    exceeded = true
                    break reading
                }
                output.append(chunk, count: produced)
                switch status {
                case Z_OK:
                     
                    continue
                case Z_STREAM_END where windowBits > 15 && stream.pointee.avail_in > 0:
                     
                    guard inflateReset(stream) == Z_OK else {
                        status = Z_STREAM_ERROR
                        break reading
                    }
                default:
                    break reading
                }
            }
        }
        if exceeded { return ModuleDecodeResult(data: output, outputLimitExceeded: true) }
        guard status == Z_STREAM_END else { throw ModuleBodyDecoderError.corrupt("zlib status \(status)") }
        return ModuleDecodeResult(data: output, outputLimitExceeded: false)
    }

    private static func brotliBody(_ body: Data, maximumOutputLength: Int) throws -> ModuleDecodeResult {
        guard let window = brotliWindowBytes(body) else { throw ModuleBodyDecoderError.corrupt("not a brotli stream") }
        guard window <= maximumOutputLength else { throw ModuleBodyDecoderError.windowTooLarge(window) }
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_BROTLI) == COMPRESSION_STATUS_OK else {
            throw ModuleBodyDecoderError.unsupported("br")
        }
        defer { compression_stream_destroy(stream) }
        let chunk = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { chunk.deallocate() }
        var output = Data()
        var exceeded = false
        var status = COMPRESSION_STATUS_OK
        body.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
            guard let base = source.bindMemory(to: UInt8.self).baseAddress else { return }
            stream.pointee.src_ptr = base
            stream.pointee.src_size = source.count
             
             
            repeat {
                stream.pointee.dst_ptr = chunk
                stream.pointee.dst_size = chunkSize
                status = compression_stream_process(stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = chunkSize - stream.pointee.dst_size
                if output.count + produced > maximumOutputLength {
                    exceeded = true
                    break
                }
                output.append(chunk, count: produced)
            } while status == COMPRESSION_STATUS_OK
        }
        if exceeded { return ModuleDecodeResult(data: output, outputLimitExceeded: true) }
        guard status == COMPRESSION_STATUS_END else { throw ModuleBodyDecoderError.corrupt("brotli") }
        return ModuleDecodeResult(data: output, outputLimitExceeded: false)
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
struct ModuleBodyLimits: Equatable, Sendable {
     
     
     
     
     
     
     
    var defaultBytes: Int
     
    var spillAbove: Int?
     
     
     
     
    var memoryGuard: ModuleBodyMemoryGuard? = nil

    static let iOS = ModuleBodyLimits(defaultBytes: 1 << 20, spillAbove: nil, memoryGuard: .iOS)
     
    static let macOS = ModuleBodyLimits(defaultBytes: 10 << 20, spillAbove: 1 << 20)

    static var current: ModuleBodyLimits {
        #if os(macOS)
        return .macOS
        #else
        return .iOS
        #endif
    }

     
     
     
    static let surgeRequestCap = 32 << 20
     
     
     
     
     
     
    static let unlimitedDecodeCap = surgeRequestCap
     
     
     
    static let shadowrocketDefault = 128 << 10

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    func scriptLimit(_ family: ModuleScriptFamily, maxSize: Int?, phase: ModuleRewritePhase) -> Int? {
        switch family {
        case .surge, .stash:
            let cap = phase == .request ? Self.surgeRequestCap : Int.max
            guard let written = maxSize, written != 0 else { return min(defaultBytes, cap) }
            guard written > 0 else { return phase == .request ? cap : nil }
            return min(written, cap)
        case .shadowrocket:
            guard let written = maxSize else { return Self.shadowrocketDefault }
            return written > 0 ? written : nil
        case .loon, .quantumultX:
            return nil
        }
    }

     
     
     
     
     
     
     
     
     
     
     
     
    func stepLimit(_ family: ModuleScriptFamily, script: (family: ModuleScriptFamily, limit: Int?)?,
                   phase: ModuleRewritePhase) -> Int? {
        switch family {
        case .surge, .stash:
            if let script, script.family == .surge || script.family == .stash { return script.limit }
            return scriptLimit(.surge, maxSize: nil, phase: phase)
        case .shadowrocket:
            return script?.family == .shadowrocket ? script?.limit : nil
        case .loon, .quantumultX:
            return nil
        }
    }
}

 
 
 
 
 
 
 
 
 
 
struct ModuleBodyMemoryGuard: Equatable, Sendable {
     
     
     
     
     
    var margin: Int64

    static let iOS = ModuleBodyMemoryGuard(margin: ModuleLadderThresholds.iOS.floor)
}

 
 
 
 
 
enum ModuleBodyWorkingSet {
     
     
     
    static let copies = 3.0
     
     
     
     
    static let jsonPerByte = Double(528 << 10) / 280_000
     
     
     
     
     
    static let heldPerByte = (7.48 - 5.52) / 5.52
     
     
     
     
     
     
     
     
     
     
    static let scriptRunPerByte = 3.2
     
     
     
     
     
     
     
     
    static let firstRunPerByte = 3.8
     
     
    static let rewritePerByte = copies - 1
     
     
     
     
    static let coldStartBytes = Int64((3.7 * 1_048_576).rounded(.up))
     
     
    static let restartBytes = Int64((1.6 * 1_048_576).rounded(.up))

     
    static func of(_ bytes: Int64, at perByte: Double) -> Int64 {
        Int64((Double(max(0, bytes)) * perByte).rounded(.up))
    }
}

 
struct ModuleBodyCost: Equatable, Sendable {
     
    var runPerByte: Double
     
    var script: Bool
     
     
     
    var startBytes: Int64 = 0
     
     
     
    var leastRunBytes: Int64 = 0

     
     
     
    var stepsPerByte: Double? = nil
     
     
     
    var firstRunPerByte: Double? = nil

     
     
    func run(at bytes: Int64, first: Bool = false) -> Int64 {
        let perByte = first ? firstRunPerByte ?? runPerByte : runPerByte
        return max(ModuleBodyWorkingSet.of(bytes, at: perByte), leastRunBytes) + startBytes
    }

     
    static let rewrite = ModuleBodyCost(runPerByte: ModuleBodyWorkingSet.rewritePerByte, script: false)
}

 
 
 
struct ModuleBodyPlan: Equatable {
     
     
    let collect: Int?
     
     
     
     
     
    let decodeCap: Int?
     
    let steps: [Int?]
     
    let script: Int?
     
     
     
     
    let cost: ModuleBodyCost

     
     
     
     
    init(steps: [ModuleBodyStep], script: ModuleScriptMatch?, phase: ModuleRewritePhase, limits: ModuleBodyLimits,
         observedRunPerByte: Double? = nil) {
        let reader = script.flatMap { $0.script.requiresBody ? $0 : nil }
        let scriptLimit = reader.flatMap { limits.scriptLimit($0.writtenFor, maxSize: $0.script.maxSize, phase: phase) }
        let beside = reader.map { (family: $0.writtenFor, limit: scriptLimit) }
        self.steps = steps.map { limits.stepLimit($0.writtenFor, script: beside, phase: phase) }
        self.script = scriptLimit
        let all = self.steps + (reader == nil ? [] : [scriptLimit])
        collect = all.contains { $0 == nil } ? nil : all.compactMap { $0 }.max()
        let families = steps.map(\.writtenFor) + (reader.map { [$0.writtenFor] } ?? [])
        let onlySurge = zip(families, all).allSatisfy { family, limit in limit != nil || family == .surge || family == .stash }
        decodeCap = collect ?? (onlySurge ? ModuleBodyLimits.unlimitedDecodeCap : nil)
        let json = steps.contains { step in
            switch step.work {
            case .json, .jq: return true
            case .replace, .body, .nothing: return false
            }
        }
        let stepsRun = steps.isEmpty ? 0 : ModuleBodyWorkingSet.rewritePerByte + (json ? ModuleBodyWorkingSet.jsonPerByte : 0)
         
         
         
        let start = ModuleMemoryLadder.scriptRunCost
        let observed = observedRunPerByte ?? 0
        cost = ModuleBodyCost(runPerByte: stepsRun + (reader == nil ? 0 : max(ModuleBodyWorkingSet.scriptRunPerByte, observed)),
                              script: script != nil, startBytes: script != nil && reader == nil ? start : 0,
                              leastRunBytes: reader == nil ? 0 : start,
                              stepsPerByte: reader == nil || steps.isEmpty ? nil : stepsRun,
                              firstRunPerByte: reader == nil ? nil : stepsRun + max(ModuleBodyWorkingSet.firstRunPerByte, observed))
    }

     
     
    func split(_ steps: [ModuleBodyStep], bytes: Int) -> (run: [ModuleBodyStep], over: [(step: ModuleBodyStep, limit: Int)]) {
        var run: [ModuleBodyStep] = []
        var over: [(step: ModuleBodyStep, limit: Int)] = []
        for (step, limit) in zip(steps, self.steps) {
            if let limit, bytes > limit { over.append((step, limit)) } else { run.append(step) }
        }
        return (run, over)
    }
}

 
final class ModuleBodyWait {
    private var onCancel: (() -> Void)?

    init(_ onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
    }

    func cancel() {
        let pending = onCancel
        onCancel = nil
        pending?()
    }
}

 
enum ModuleBodySkip: Error, Equatable, Sendable {
    case declaredTooLarge(Int64, Int)
    case grewTooLarge(Int)
     
    case spillFailed
    case decodedTooLarge(Int)
    case notDecodable(String)
    case notText
    case scriptsStopped
     
     
    case partialContent
     
     
     
     
     
     
    case memory(needed: Int64, others: Int64, available: Int64, margin: Int64, bytes: Int64 = 0)

     
    var judgedBytes: Int64? {
        if case .memory(_, _, _, _, let bytes) = self { return bytes }
        return nil
    }

     
    func judged(at bytes: Int64) -> ModuleBodySkip {
        guard case .memory(let needed, let others, let available, let margin, _) = self else { return self }
        return .memory(needed: needed, others: others, available: available, margin: margin, bytes: bytes)
    }

     
    var isOverALimit: Bool {
        switch self {
        case .declaredTooLarge, .grewTooLarge, .decodedTooLarge: return true
        default: return false
        }
    }

    var description: String {
        switch self {
        case .declaredTooLarge(let length, let limit): return "Content-Length \(length) is over the \(limit)-byte limit"
        case .grewTooLarge(let limit): return "the body grew past the \(limit)-byte limit"
        case .spillFailed: return "the disk would not hold it while it was collected"
        case .decodedTooLarge(let limit): return "it decodes past the \(limit)-byte limit"
        case .notDecodable(let why): return "its encoding cannot be read here (\(why))"
        case .notText: return "it is not UTF-8 text"
        case .scriptsStopped: return "scripts are paused"
        case .partialContent: return "it is a part of a body (206 or Content-Range), which is never rewritten"
        case .memory(let needed, let others, let available, let margin, _):
            let mib = { (bytes: Int64) in String(format: #"%.1f MiB"#, Double(bytes) / 1_048_576) }
            let beside = others > 0 ? #" beside the \#(mib(others)) the other bodies take"# : ""
            return #"working on it takes about \#(mib(needed))\#(beside), and \#(mib(available)) is left, \#(mib(margin)) of it kept free"#
        }
    }
}

 
 
 
 
final class ModuleBodyBudget {
    let limits: ModuleBodyLimits
    private let metrics: ModuleEngineMetrics
    private let spillDirectory: URL?
     
     
    private let availableMemory: () -> Int64?
     
     
     
    private let relieve: () -> Void
     
     
     
    private let reclaim: () -> Void
     
    static let reclaimSpacing: TimeInterval = 5
     
     
     
    static let reclaimDrain: TimeInterval = 1.5
    private var reclaimedAt: TimeInterval?
     
     
    private let scriptsWarm: () -> Bool
     
     
     
     
    private let scriptsStarted: () -> Bool
     
     
     
     
     
    private let scriptsRanALargeBody: () -> Bool
     
     
    private let later: ((TimeInterval, @escaping () -> Void) -> Void)?
     
     
    private let say: (String) -> Void
     
    private let now: () -> TimeInterval
    private(set) var active = 0
     
    private var slots: [ObjectIdentifier: ModuleBodySlot] = [:]

    init(limits: ModuleBodyLimits, metrics: ModuleEngineMetrics, spillDirectory: URL?,
         availableMemory: @escaping () -> Int64? = ModuleMemoryProbe.available, relieve: @escaping () -> Void = {},
         reclaim: @escaping () -> Void = {},
         scriptsWarm: @escaping () -> Bool = { false },
         scriptsStarted: @escaping () -> Bool = { false },
         scriptsRanALargeBody: @escaping () -> Bool = { true },
         later: ((TimeInterval, @escaping () -> Void) -> Void)? = nil,
         say: @escaping (String) -> Void = { _ in },
         now: @escaping () -> TimeInterval = ModuleEngine.monotonicNow) {
        self.limits = limits
        self.metrics = metrics
        self.spillDirectory = spillDirectory
        self.availableMemory = availableMemory
        self.relieve = relieve
        self.reclaim = reclaim
        self.scriptsWarm = scriptsWarm
        self.scriptsStarted = scriptsStarted
        self.scriptsRanALargeBody = scriptsRanALargeBody
        self.later = later
        self.say = say
        self.now = now
    }

     
     
    var waiting: Int { waiters.count }

     
     
     
    private final class Waiter {
        enum Answer {
            case begin(limit: Int?, (Result<ModuleBodyCollection, ModuleBodySkip>) -> Void)
            case grow((Bool) -> Void)
             
            case start(() -> Void)
        }
        let slot: ModuleBodySlot
        let bytes: Int64
        let since: TimeInterval
        var answer: Answer?
        init(slot: ModuleBodySlot, bytes: Int64, since: TimeInterval, answer: Answer) {
            self.slot = slot
            self.bytes = bytes
            self.since = since
            self.answer = answer
        }
         
        var begins: Bool {
            if case .begin? = answer { return true }
            return false
        }
        var starts: Bool {
            if case .start? = answer { return true }
            return false
        }
        var grows: Bool {
            if case .grow? = answer { return true }
            return false
        }
    }

    private var waiters: [Waiter] = []
    private var reconsidering = false
    private var rechecking = false
     
    private var spell: (count: Int, longest: Int)?

     
     
     
     
     
     
     
     
     
     
    @discardableResult
    func begin(declaredLength: Int64?, limit: Int?, cost: ModuleBodyCost,
               then: @escaping (Result<ModuleBodyCollection, ModuleBodySkip>) -> Void) -> ModuleBodyWait? {
        guard canWait else {
            then(begin(declaredLength: declaredLength, limit: limit, cost: cost))
            return nil
        }
        if let limit, let declaredLength, declaredLength > Int64(limit) {
            then(.failure(metrics.skipped(.declaredTooLarge(declaredLength, limit))))
            return nil
        }
        let slot = ModuleBodySlot(budget: self, cost: cost, expected: max(0, declaredLength ?? 0), saidLength: declaredLength != nil)
         
         
         
         
         
         
        if !waiters.contains(where: { ($0.begins && !waitsItsTurn($0)) || $0.starts }), !waitsItsTurn(slot) {
            switch room(slot, growingTo: slot.expected) {
            case .go:
                then(.success(register(slot, limit: limit)))
                return nil
            case .refused(let why):
                then(.failure(metrics.skipped(why)))
                return nil
            case .wait:
                break
            }
        }
        return wait(Waiter(slot: slot, bytes: slot.expected, since: now(), answer: .begin(limit: limit, then)))
    }

     
     
     
     
     
     
     
     
     
     
    @discardableResult
    func whenScriptMayStart(holdingABody: Bool, _ go: @escaping () -> Void) -> ModuleBodyWait? {
        guard !holdingABody else {
            go()
            return nil
        }
        return whenScriptMayStart(go)
    }

    @discardableResult
    func whenScriptMayStart(_ go: @escaping () -> Void) -> ModuleBodyWait? {
        guard canWait else {
            go()
            return nil
        }
        let slot = ModuleBodySlot(budget: self, cost: ModuleBodyCost(runPerByte: 0, script: true),
                                  expected: ModuleMemoryLadder.scriptRunCost, saidLength: true)
         
         
        switch room(slot, growingTo: slot.expected, aScriptStart: true) {
        case .go:
            go()
            return nil
        case .refused:
            startsShort()
            go()
            return nil
        case .wait:
            return wait(Waiter(slot: slot, bytes: slot.expected, since: now(), answer: .start(go)))
        }
    }

     
    private var saidStartsShortAt: TimeInterval?

    private func startsShort() {
        let at = now()
        if let said = saidStartsShortAt, at - said < 10 { return }
        saidStartsShortAt = at
        let mib = { (bytes: Int64) in String(format: #"%.1f MiB"#, Double(bytes) / 1_048_576) }
        say(#"a script starts with \#(mib(availableMemory() ?? 0)) left: nothing else is being worked on to wait for"#)
    }

     
     
     
     
    fileprivate func roomToGrow(_ slot: ModuleBodySlot, to bytes: Int64, then: @escaping (Bool) -> Void) -> ModuleBodyWait? {
        switch room(slot, growingTo: bytes) {
        case .go:
            return nil
        case .refused(let why):
            slot.refuse(metrics.skipped(why))
            final class Pending { var ended = false }
            let pending = Pending()
            later?(0) { if !pending.ended { then(false) } }
            return ModuleBodyWait { pending.ended = true }
        case .wait:
            slot.waiting = true
            return wait(Waiter(slot: slot, bytes: bytes, since: now(), answer: .grow(then)))
        }
    }

    private func wait(_ waiter: Waiter) -> ModuleBodyWait {
        enqueue(waiter)
        return ModuleBodyWait { [weak self, weak waiter] in
            guard let self, let waiter else { return }
            self.cancel(waiter)
        }
    }

    private enum Room {
        case go
        case wait
        case refused(ModuleBodySkip)
    }

     
     
     
     
    private weak var chosen: ModuleBodySlot?

     
     
    private func room(_ slot: ModuleBodySlot, growingTo bytes: Int64, aScriptStart: Bool = false) -> Room {
        guard let memoryGuard = limits.memoryGuard, let available = availableMemory() else { return .go }
        if fits(slot, at: bytes, in: available, margin: memoryGuard.margin) { return .go }
        if slots.values.contains(where: { $0 !== slot }) { return .wait }
        judging = slot
        relieve()
        judging = nil
        guard let again = availableMemory(), !fits(slot, at: bytes, in: again, margin: memoryGuard.margin) else { return .go }
         
         
         
         
         
        if !aScriptStart, canWait {
            if reclaimedAt.map({ now() - $0 >= Self.reclaimSpacing }) ?? true {
                reclaimedAt = now()
                reclaim()
                return .wait
            }
            if let at = reclaimedAt, now() - at < Self.reclaimDrain { return .wait }
        }
        let after = figures(slot, at: bytes, fresh: slot.fresh(at: bytes))
        return .refused(.memory(needed: after.needed, others: after.others, available: again, margin: memoryGuard.margin,
                                bytes: bytes))
    }

    private func fits(_ slot: ModuleBodySlot, at bytes: Int64, in available: Int64, margin: Int64, ignoringPaused: Bool = false) -> Bool {
        let rest = count(leavingOut: slot, ignoringPaused: ignoringPaused || slot === chosen)
        let needed = needed(slot, at: bytes, fresh: slot.fresh(at: bytes), beside: rest)
        return available - total(rest) - needed >= margin
    }

     
    private var unsaidBeingRead: Bool {
        slots.values.contains { !$0.saidLength && $0.collecting }
    }

     
     
     
     
    private func waitsItsTurn(_ slot: ModuleBodySlot) -> Bool {
        guard !slot.saidLength, unsaidBeingRead, let memoryGuard = limits.memoryGuard, let available = availableMemory() else { return false }
        return !fits(slot, at: Int64(limits.defaultBytes), in: available, margin: memoryGuard.margin)
    }

    private func waitsItsTurn(_ waiter: Waiter) -> Bool {
        guard case .begin? = waiter.answer else { return false }
        return waitsItsTurn(waiter.slot)
    }

    private func register(_ slot: ModuleBodySlot, limit: Int?) -> ModuleBodyCollection {
        active += 1
        slots[ObjectIdentifier(slot)] = slot
        metrics.update { $0.bodyCollectionsTotal += 1 }
        return ModuleBodyCollection(limit: limit, slot: slot, spillAbove: limits.spillAbove, spillDirectory: spillDirectory,
                                    metrics: metrics)
    }

    private func enqueue(_ waiter: Waiter) {
        if spell == nil {
            spell = (0, 0)
            let mib = { (bytes: Int64) in String(format: #"%.1f MiB"#, Double(bytes) / 1_048_576) }
            say(#"memory is short: bodies wait for room (\#(mib(availableMemory() ?? 0)) left, \#(mib(reserved)) still to come for the \#(slots.count) being worked on)"#)
        }
        waiters.append(waiter)
        reconsiderSoon()
    }

     
     
    fileprivate func reconsiderSoon() {
        guard !waiters.isEmpty, !reconsidering, let later else { return }
        reconsidering = true
        later(0) { [weak self] in
            guard let self else { return }
            self.reconsidering = false
            self.reconsider()
        }
    }

    private func reconsider() {
        guard let memoryGuard = limits.memoryGuard else { return }
        var moved = true
        while moved {
            moved = false
            guard let available = availableMemory() else {
                 
                if let first = waiters.first(where: { !waitsItsTurn($0) }) {
                    admit(first)
                    moved = true
                }
                continue
            }
             
             
             
             
             
            let fitting = { (waiter: Waiter) in self.fits(waiter.slot, at: waiter.bytes, in: available, margin: memoryGuard.margin) }
            if let growing = waiters.first(where: { $0.grows && fitting($0) }) {
                admit(growing)
                moved = true
            } else if let start = waiters.first(where: { $0.starts && fitting($0) }) {
                admit(start)
                moved = true
            } else if !waiters.contains(where: \.starts), let next = waiters.first(where: { $0.begins && !waitsItsTurn($0) }), fitting(next) {
                admit(next)
                moved = true
            }
        }
         
         
         
         
         
         
         
         
         
         
         
        if let oldest = waiters.first(where: \.grows) ?? waiters.first(where: { !waitsItsTurn($0) }),
           slots.values.allSatisfy({ $0.paused || $0 === oldest.slot }),
           let available = availableMemory() {
            if fits(oldest.slot, at: oldest.bytes, in: available, margin: memoryGuard.margin, ignoringPaused: true) {
                chosen = oldest.slot
                admit(oldest)
            } else if !slots.values.contains(where: { $0 !== oldest.slot }) {
                switch room(oldest.slot, growingTo: oldest.bytes, aScriptStart: oldest.starts) {
                case .go: admit(oldest)
                case .refused(let why): refuse(oldest, why)
                case .wait: break
                }
            } else if reclaimedAt.map({ now() - $0 >= Self.reclaimSpacing }) ?? true {
                 
                 
                 
                reclaimedAt = now()
                reclaim()
            }
        }
        guard !waiters.isEmpty else { return endSpell() }
        guard !rechecking, let later else { return }
        rechecking = true
        later(1) { [weak self] in
            guard let self else { return }
            self.rechecking = false
            self.reconsider()
        }
    }

    private func admit(_ waiter: Waiter) {
        guard waiter.answer != nil else { return }
        finish(waiter)
        switch waiter.answer {
        case .begin(let limit, let then)?:
            waiter.answer = nil
            then(.success(register(waiter.slot, limit: limit)))
        case .grow(let then)?:
            waiter.answer = nil
            waiter.slot.waiting = false
            then(true)
        case .start(let go)?:
            waiter.answer = nil
            go()
        case nil:
            break
        }
    }

    private func refuse(_ waiter: Waiter, _ why: ModuleBodySkip) {
        guard waiter.answer != nil else { return }
        finish(waiter)
        switch waiter.answer {
        case .begin(_, let then)?:
            waiter.answer = nil
            then(.failure(metrics.skipped(why)))
        case .grow(let then)?:
            waiter.answer = nil
            waiter.slot.waiting = false
            waiter.slot.refuse(metrics.skipped(why))
            then(false)
        case .start(let go)?:
             
            waiter.answer = nil
            startsShort()
            go()
        case nil:
            break
        }
    }

     
    private func cancel(_ waiter: Waiter) {
        guard waiter.answer != nil else { return }
        let what = waiter.starts ? "a script waited %.1f s for memory to start" : "a body waited %.1f s for memory"
        let waited = finish(waiter)
        waiter.answer = nil
        waiter.slot.waiting = false
        say(String(format: what + " and its connection ended first", Double(waited) / 1_000))
        if waiters.isEmpty { endSpell() }
        reconsiderSoon()
    }

     
    @discardableResult
    private func finish(_ waiter: Waiter) -> Int {
        waiters.removeAll { $0 === waiter }
        let waited = Int(((now() - waiter.since) * 1_000).rounded())
        metrics.update {
            $0.bodyMemoryWaitsTotal += 1
            $0.bodyMemoryWaitMsPeak = max($0.bodyMemoryWaitMsPeak, waited)
        }
        if let current = spell { spell = (current.count + 1, max(current.longest, waited)) }
        return waited
    }

    private func endSpell() {
        guard waiters.isEmpty, let ended = spell else { return }
        spell = nil
        say(#"bodies no longer wait for memory: \#(ended.count) waited, the longest \#(ended.longest) ms"#)
    }

     
     
     
     
     
     
     
    var reserved: Int64 { total(count(leavingOut: nil)) }

     
     
     
    var waitsForScript: Bool {
        count(leavingOut: nil).script || judging.map { $0.cost.script && !$0.hasRun } == true
            || waiters.contains(where: \.starts)
    }

     
    private var judging: ModuleBodySlot?

     
     
     
     
     
    func begin(declaredLength: Int64?, limit: Int?, cost: ModuleBodyCost = .rewrite) -> Result<ModuleBodyCollection, ModuleBodySkip> {
        if let limit, let declaredLength, declaredLength > Int64(limit) {
            return .failure(metrics.skipped(.declaredTooLarge(declaredLength, limit)))
        }
        let slot = ModuleBodySlot(budget: self, cost: cost, expected: max(0, declaredLength ?? 0), saidLength: declaredLength != nil)
         
        if let why = memoryRefusal(slot, growingTo: slot.expected) { return .failure(metrics.skipped(why)) }
        return .success(register(slot, limit: limit))
    }

     
     
     
    private func count(leavingOut excluded: ModuleBodySlot?, ignoringPaused: Bool = false)
        -> (pending: Int64, held: Int64, run: Int64, script: Bool) {
        var pending: Int64 = 0, held: Int64 = 0, run: Int64 = 0, script = false
        let first = firstRun()
        for slot in slots.values where slot !== excluded && !(ignoringPaused && slot.paused) {
            pending += slot.pending
            held += slot.heldBeside
            guard !slot.hasRun else { continue }
            run = max(run, slot.cost.run(at: slot.size, first: first))
            script = script || slot.cost.script
        }
        return (pending, held, run, script)
    }

    private func total(_ count: (pending: Int64, held: Int64, run: Int64, script: Bool)) -> Int64 {
        count.pending + count.held + count.run + coldStart(count.script)
    }

     
     
    private func firstRun() -> Bool {
        !scriptsWarm() || !scriptsRanALargeBody()
    }

     
    private func coldStart(_ script: Bool) -> Int64 {
        guard script, !scriptsWarm() else { return 0 }
        return scriptsStarted() ? ModuleBodyWorkingSet.restartBytes : ModuleBodyWorkingSet.coldStartBytes
    }

     
     
     
     
     
    private func figures(_ slot: ModuleBodySlot, at bytes: Int64, fresh: Int64) -> (others: Int64, needed: Int64) {
        let rest = count(leavingOut: slot)
        return (total(rest), needed(slot, at: bytes, fresh: fresh, beside: rest))
    }

    private func needed(_ slot: ModuleBodySlot, at bytes: Int64, fresh: Int64,
                        beside rest: (pending: Int64, held: Int64, run: Int64, script: Bool)) -> Int64 {
        let size = max(bytes, slot.expected)
        let run = slot.hasRun ? 0 : slot.cost.run(at: size, first: firstRun())
        let start = rest.script || slot.hasRun || !slot.cost.script ? 0 : coldStart(true)
        return max(0, fresh) + ModuleBodyWorkingSet.of(size, at: ModuleBodyWorkingSet.heldPerByte) + run + start
    }

     
     
     
     
     
    fileprivate func memoryRefusal(_ slot: ModuleBodySlot, growingTo bytes: Int64) -> ModuleBodySkip? {
        guard let memoryGuard = limits.memoryGuard, let available = availableMemory() else { return nil }
        let fresh = slot.fresh(at: bytes)
        let first = figures(slot, at: bytes, fresh: fresh)
        guard available - first.others - first.needed < memoryGuard.margin else { return nil }
        judging = slot
        relieve()
         
         
         
         
        if reclaimedAt.map({ now() - $0 >= Self.reclaimSpacing }) ?? true {
            reclaimedAt = now()
            reclaim()
        }
        judging = nil
        guard let again = availableMemory() else { return nil }
        let after = figures(slot, at: bytes, fresh: fresh)
        guard again - after.others - after.needed < memoryGuard.margin else { return nil }
        return .memory(needed: after.needed, others: after.others, available: again, margin: memoryGuard.margin, bytes: bytes)
    }

     
     
     
    fileprivate func decodeAllowance(_ slot: ModuleBodySlot) -> Int? {
        guard let memoryGuard = limits.memoryGuard, let available = availableMemory() else { return nil }
        let rest = count(leavingOut: slot, ignoringPaused: slot === chosen)
        let room = available - memoryGuard.margin - total(rest)
        let fits = { (bytes: Int64) -> Bool in self.needed(slot, at: bytes, fresh: bytes, beside: rest) <= room }
        guard fits(0) else { return 0 }
        var low: Int64 = 0, high = max(0, room)
        while low < high {
            let middle = low + (high - low + 1) / 2
            if fits(middle) { low = middle } else { high = middle - 1 }
        }
        return Int(clamping: low)
    }

     
     
     
     
     
     
     
    func jsonAllowance(_ held: ModuleHeldBody, bytes: Int) -> Int? {
        guard let slot = held.slot, let memoryGuard = limits.memoryGuard, let available = availableMemory() else { return nil }
        let framedCopy = 1.0
         
         
        let reads = slot.cost.leastRunBytes > 0
        let steps = max(0, (slot.cost.stepsPerByte ?? (slot.cost.runPerByte - (reads ? ModuleBodyWorkingSet.scriptRunPerByte : 0))) - framedCopy)
         
         
        let left = available - memoryGuard.margin
            - ModuleBodyWorkingSet.of(Int64(bytes), at: ModuleBodyWorkingSet.heldPerByte) - ModuleBodyWorkingSet.of(Int64(bytes), at: steps)
        return Int(clamping: max(0, left))
    }

     
    fileprivate func memorySkip(_ slot: ModuleBodySlot, bytes: Int64) -> ModuleBodySkip {
        let figures = figures(slot, at: bytes, fresh: bytes)
        return .memory(needed: figures.needed, others: figures.others, available: availableMemory() ?? 0,
                       margin: limits.memoryGuard?.margin ?? 0, bytes: bytes)
    }

    fileprivate func giveBack(_ slot: ModuleBodySlot) {
        active -= 1
        slots[ObjectIdentifier(slot)] = nil
        reconsiderSoon()
    }

     
    fileprivate var canWait: Bool { later != nil && limits.memoryGuard != nil }

     
     
     
     
     
    @discardableResult
    func decode(_ held: ModuleHeldBody, _ body: Data, coding: ModuleContentCoding, cap: Int,
                then: @escaping (Result<Data, ModuleBodySkip>) -> Void) -> ModuleBodyWait? {
        guard canWait, coding != .identity, let slot = held.slot else {
            then(decode(held, body, coding: coding, cap: cap))
            return nil
        }
        let chain = DecodeChain(budget: self, held: held, slot: slot, body: body, coding: coding, cap: cap, then: then)
        chain.attempt(Self.decodedSize(body, coding))
         
         
        return chain.isOver ? nil : ModuleBodyWait { chain.cancel() }
    }

     
     
    private static func decodedSize(_ body: Data, _ coding: ModuleContentCoding) -> Int64? {
        guard case .gzip = coding, body.count >= 18 else { return nil }
        let tail = body.suffix(4)
        return tail.reversed().reduce(Int64(0)) { $0 << 8 | Int64($1) }
    }

     
    private final class DecodeChain {
        private weak var budget: ModuleBodyBudget?
        private let held: ModuleHeldBody
        private let slot: ModuleBodySlot
        private let body: Data
        private let coding: ModuleContentCoding
        private let cap: Int
        private var then: ((Result<Data, ModuleBodySkip>) -> Void)?
        private var wait: ModuleBodyWait?

        init(budget: ModuleBodyBudget, held: ModuleHeldBody, slot: ModuleBodySlot, body: Data, coding: ModuleContentCoding, cap: Int,
             then: @escaping (Result<Data, ModuleBodySkip>) -> Void) {
            self.budget = budget
            self.held = held
            self.slot = slot
            self.body = body
            self.coding = coding
            self.cap = cap
            self.then = then
        }

        var isOver: Bool { then == nil }

        private func answer(_ result: Result<Data, ModuleBodySkip>) {
            let pending = then
            then = nil
            wait = nil
            slot.stoppedDecoding()
            pending?(result)
        }

         
         
         
        func attempt(_ wanted: Int64?) {
            guard then != nil, let budget else { return }
            guard let allowance = budget.decodeAllowance(slot), allowance < cap else {
                return answer(budget.decode(held, body, coding: coding, cap: cap))
            }
            do {
                let decoded = try ModuleBodyDecoder.decode(body, coding: coding, maximumOutputLength: allowance)
                guard decoded.outputLimitExceeded else {
                    slot.hold(raw: body.count, decoded: decoded.data.count)
                    return answer(.success(decoded.data))
                }
            } catch let error as ModuleBodyDecoderError {
                return answer(.failure(budget.metrics.skipped(.notDecodable(error.reason))))
            } catch {
                return answer(.failure(budget.metrics.skipped(.notDecodable("\(error)"))))
            }
            let past = Int64(allowance) + 1
            let next = min(Int64(cap), max(past, wanted.flatMap { $0 > Int64(allowance) ? $0 : nil } ?? 2 * past))
             
             
             
            slot.decodes()
            wait = budget.roomToGrow(slot, to: next) { [self] ok in
                wait = nil
                guard then != nil else { return }
                guard ok else {
                     
                     
                     
                     
                    let skip = slot.refused ?? budget.memorySkip(slot, bytes: next)
                    return answer(.failure(skip.judged(at: ModuleBodyBudget.decodedSize(body, coding).map { max(past, $0) } ?? 0)))
                }
                attempt(2 * next)
            }
            if wait == nil { attempt(2 * next) }
        }

        func cancel() {
            then = nil
            slot.stoppedDecoding()
            let pending = wait
            wait = nil
            pending?.cancel()
        }
    }

     
     
    func decode(_ body: Data, coding: ModuleContentCoding, maximumOutputLength: Int) -> Result<Data, ModuleBodySkip> {
        do {
            let decoded = try ModuleBodyDecoder.decode(body, coding: coding, maximumOutputLength: maximumOutputLength)
            guard !decoded.outputLimitExceeded else { return .failure(metrics.skipped(.decodedTooLarge(max(0, maximumOutputLength)))) }
            return .success(decoded.data)
        } catch let error as ModuleBodyDecoderError {
            return .failure(metrics.skipped(.notDecodable(error.reason)))
        } catch {
            return .failure(metrics.skipped(.notDecodable("\(error)")))
        }
    }

     
     
     
     
    func decode(_ held: ModuleHeldBody, _ body: Data, coding: ModuleContentCoding, cap: Int) -> Result<Data, ModuleBodySkip> {
        guard coding != .identity, let slot = held.slot else { return decode(body, coding: coding, maximumOutputLength: cap) }
        let allowance = decodeAllowance(slot)
        guard let allowance, allowance < cap else {
            let decoded = decode(body, coding: coding, maximumOutputLength: cap)
            if case .success(let data) = decoded { slot.hold(raw: body.count, decoded: data.count) }
            return decoded
        }
        do {
            let decoded = try ModuleBodyDecoder.decode(body, coding: coding, maximumOutputLength: allowance)
            guard !decoded.outputLimitExceeded else {
                let past = Int64(allowance) + 1
                let size = Self.decodedSize(body, coding)
                return .failure(metrics.skipped(memorySkip(slot, bytes: max(past, size ?? past)).judged(at: size.map { max(past, $0) } ?? 0)))
            }
            slot.hold(raw: body.count, decoded: decoded.data.count)
            return .success(decoded.data)
        } catch let error as ModuleBodyDecoderError {
            return .failure(metrics.skipped(.notDecodable(error.reason)))
        } catch {
            return .failure(metrics.skipped(.notDecodable("\(error)")))
        }
    }
}

extension ModuleEngineMetrics {
     
    fileprivate func skipped(_ why: ModuleBodySkip) -> ModuleBodySkip {
        update {
            $0.bodySkippedTotal += 1
            if why.isOverALimit { $0.bodyLimitExceeded += 1 }
        }
        return why
    }
}

 
 
 
fileprivate final class ModuleBodySlot {
    private weak var budget: ModuleBodyBudget?
    let cost: ModuleBodyCost
     
     
    let expected: Int64
    let saidLength: Bool
     
    private(set) var bytes: Int64 = 0
     
    private(set) var inReading: Int64 = 0
     
     
    private(set) var decoding = false
     
    private(set) var hasRun = false
     
    var collecting = true
     
    var waiting = false
     
     
    private(set) var waitsForUpstream = false
     
     
    var paused: Bool { waiting || waitsForUpstream }
     
    private(set) var refused: ModuleBodySkip?
    private var given = false

    fileprivate init(budget: ModuleBodyBudget, cost: ModuleBodyCost, expected: Int64 = 0, saidLength: Bool = false) {
        self.budget = budget
        self.cost = cost
        self.expected = expected
        self.saidLength = saidLength
    }

     
    var size: Int64 { max(bytes, expected) }
     
     
     
     
     
    func fresh(at bytes: Int64) -> Int64 { decoding ? bytes : max(bytes, expected) - inReading }
     
    var pending: Int64 { max(0, size - inReading) }
     
    var heldBeside: Int64 { ModuleBodyWorkingSet.of(size, at: ModuleBodyWorkingSet.heldPerByte) }
     
    fileprivate func memoryRefusal(growingTo bytes: Int64) -> ModuleBodySkip? {
        guard !given else { return nil }
        return budget?.memoryRefusal(self, growingTo: bytes)
    }

    fileprivate var canWait: Bool { budget?.canWait ?? false }

     
    fileprivate func roomToGrow(to bytes: Int64, then: @escaping (Bool) -> Void) -> ModuleBodyWait? {
        guard !given else { return nil }
        return budget?.roomToGrow(self, to: bytes, then: then)
    }

    fileprivate func refuse(_ why: ModuleBodySkip) {
        refused = why
    }

     
    fileprivate func hold(_ bytes: Int64) {
        guard !given else { return }
        self.bytes = bytes
        inReading = bytes
    }

     
     
    fileprivate func decodes() {
        guard !given else { return }
        decoding = true
    }

     
     
    fileprivate func stoppedDecoding() {
        decoding = false
    }

     
    fileprivate func hold(raw: Int, decoded: Int) {
        guard !given else { return }
        decoding = false
        bytes = Int64(decoded)
        inReading = Int64(raw) + Int64(decoded)
    }

     
    fileprivate func stoppedCollecting() {
        collecting = false
        budget?.reconsiderSoon()
    }

    fileprivate func ran() {
        guard !hasRun else { return }
        hasRun = true
        budget?.reconsiderSoon()
    }

    fileprivate func upstreamQueued(_ queued: Bool) {
        guard !given, waitsForUpstream != queued else { return }
        waitsForUpstream = queued
        budget?.reconsiderSoon()
    }

    func giveBack() {
        guard !given else { return }
        given = true
        collecting = false
        budget?.giveBack(self)
    }
}

 
 
 
final class ModuleHeldBody {
    private var bytes: Data?
    private var giveBack: (() -> Void)?
     
    fileprivate let slot: ModuleBodySlot?

    fileprivate init(_ bytes: Data, slot: ModuleBodySlot?, giveBack: @escaping () -> Void) {
        self.bytes = bytes
        self.slot = slot
        self.giveBack = giveBack
    }

     
    func take() -> Data {
        defer { bytes = nil }
        return bytes ?? Data()
    }

    var isReleased: Bool { giveBack == nil }

     
     
    func ran() { slot?.ran() }

     
     
     
    func waitsForUpstream(_ waiting: Bool) { slot?.upstreamQueued(waiting) }

    func release() {
        bytes = nil
        let pending = giveBack
        giveBack = nil
        pending?()
    }

    deinit { release() }
}

 
enum ModuleBodyCollected {
    case memory(Data)
     
    case spilled(ModuleSpillReader)
}

 
 
final class ModuleSpillReader {
    static let piece = 64 * 1024
     
    let count: Int
    private var handle: FileHandle?
    private let file: URL
    private var offset = 0
     
    private(set) var largestRead = 0

    fileprivate init(handle: FileHandle, file: URL, count: Int) {
        self.handle = handle
        self.file = file
        self.count = count
    }

    deinit { close() }

     
     
     
     
    func next() -> Data? {
        guard let handle else { return nil }
        guard offset < count else { return Data() }
        let wanted = min(Self.piece, count - offset)
        let read: Data? = autoreleasepool {
            do {
                if offset == 0 { try handle.seek(toOffset: 0) }
                guard let data = try handle.read(upToCount: wanted), data.count == wanted else { return nil }
                return Data(data)
            } catch {
                return nil
            }
        }
        guard let read else { return nil }
        offset += wanted
        largestRead = max(largestRead, wanted)
        return read
    }

    func close() {
        guard let handle else { return }
        self.handle = nil
        try? handle.close()
        try? FileManager.default.removeItem(at: file)
    }
}

 
final class ModuleBodyCollection {
     
    let limit: Int?
    private let slot: ModuleBodySlot
    private(set) var count = 0
    private let spillAbove: Int?
    private let spillDirectory: URL?
    private let metrics: ModuleEngineMetrics
    private var release: (() -> Void)?
     
    private var wait: ModuleBodyWait?
    private var memory = Data()
     
    private var spillTried = false
    private var spillFile: URL?
    private var spillHandle: FileHandle?
     
    private var spilled = 0
     
     
    private(set) var refusal: ModuleBodySkip?

    fileprivate init(limit: Int?, slot: ModuleBodySlot, spillAbove: Int?, spillDirectory: URL?, metrics: ModuleEngineMetrics) {
        self.limit = limit
        self.slot = slot
        self.spillAbove = spillAbove
        self.spillDirectory = spillDirectory
        self.metrics = metrics
        release = { slot.giveBack() }
    }

    deinit { end() }

     
    var checksRoom: Bool { slot.canWait }

     
    var waitsForRoom: Bool { wait != nil }

     
     
     
     
     
    func roomToAppend(_ count: Int, then: @escaping (Bool) -> Void) -> Bool {
        guard release != nil, refusal == nil, checksRoom else { return true }
        if let limit, self.count + count > limit { return true }
        guard let wait = slot.roomToGrow(to: Int64(self.count + count), then: { [weak self] ok in
            guard let self else { return }
            self.wait = nil
            if !ok { self.refusal = self.slot.refused }
            then(ok)
        }) else { return true }
        self.wait = wait
        return false
    }

     
     
     
    func append<Bytes: DataProtocol>(_ data: Bytes, admitted: Bool = false) -> Bool {
        guard release != nil, refusal == nil else { return false }
        if let limit, count + data.count > limit { return refuse(.grewTooLarge(limit)) }
         
         
        if !admitted, let why = slot.memoryRefusal(growingTo: Int64(count + data.count)) { return refuse(why) }
        if spillHandle == nil, !spillTried, let threshold = spillAbove, let directory = spillDirectory, memory.count + data.count > threshold {
            spillTried = true
            startSpilling(in: directory)
        }
        if let spillHandle {
            do {
                try spillHandle.write(contentsOf: data)
            } catch {
                return refuse(.spillFailed)
            }
            spilled += data.count
            count += data.count
            slot.hold(Int64(count))
            metrics.update { $0.bodyCollectBytesTotal += data.count }
        } else {
            memory.append(contentsOf: data)
            count += data.count
            slot.hold(Int64(count))
            metrics.update {
                $0.bodyCollectBytesTotal += data.count
                $0.bodyCollectBytes += data.count
                $0.bodyCollectBytesPeak = max($0.bodyCollectBytesPeak, $0.bodyCollectBytes)
            }
        }
        return true
    }

     
     
     
     
    func finish() -> Data? {
        guard refusal == nil else { return nil }
        return giveBack()
    }

     
     
    func abandon() -> Data? { giveBack() }

     
     
     
     
     
    func giveWay() -> ModuleBodyCollected? {
        guard release != nil else { return nil }
        guard let handle = spillHandle, let file = spillFile else {
            let bytes = memory
            end()
            return .memory(bytes)
        }
         
        spillHandle = nil
        spillFile = nil
        let reader = ModuleSpillReader(handle: handle, file: file, count: spilled)
        end()
        return .spilled(reader)
    }

     
    func discard() { end() }

     
     
     
     
     
     
    func finishHeld() -> ModuleHeldBody? {
        guard refusal == nil, let slot = release else { return nil }
        let bytes: Data
        if spillHandle == nil {
            bytes = memory
        } else {
            guard let read = spilledBytes() else {
                end()
                return nil
            }
            bytes = read
            metrics.update {
                $0.bodyCollectBytes += read.count
                $0.bodyCollectBytesPeak = max($0.bodyCollectBytesPeak, $0.bodyCollectBytes)
            }
        }
         
        release = nil
        self.slot.stoppedCollecting()
        memory = Data()
        try? spillHandle?.close()
        spillHandle = nil
        if let spillFile { try? FileManager.default.removeItem(at: spillFile) }
        spillFile = nil
        let metrics = self.metrics
        let counted = bytes.count
        return ModuleHeldBody(bytes, slot: self.slot) {
            metrics.update { $0.bodyCollectBytes -= counted }
            slot()
        }
    }

    private func refuse(_ why: ModuleBodySkip) -> Bool {
        refusal = metrics.skipped(why)
        return false
    }

    private func giveBack() -> Data? {
        guard release != nil else { return nil }
        let bytes = spillHandle == nil ? memory : spilledBytes()
        end()
        return bytes
    }

     
     
    private func startSpilling(in directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(UUID().uuidString + ".body")
        let descriptor = open(file.path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        do {
            try handle.write(contentsOf: memory)
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: file)
            return
        }
        spillFile = file
        spillHandle = handle
        spilled = memory.count
        metrics.update { $0.bodyCollectBytes -= memory.count }
        memory = Data()
    }

    private func spilledBytes() -> Data? {
        guard let spillHandle else { return nil }
        do {
            try spillHandle.seek(toOffset: 0)
            let bytes = try spillHandle.read(upToCount: spilled) ?? Data()
            return bytes.count == spilled ? bytes : nil
        } catch {
            return nil
        }
    }

    private func end() {
        wait?.cancel()
        wait = nil
        guard let release else { return }
        self.release = nil
        metrics.update { $0.bodyCollectBytes -= memory.count }
        memory = Data()
        try? spillHandle?.close()
        spillHandle = nil
        if let spillFile { try? FileManager.default.removeItem(at: spillFile) }
        spillFile = nil
        release()
    }
}
#endif
