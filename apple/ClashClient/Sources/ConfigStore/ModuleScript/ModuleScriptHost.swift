#if os(iOS) || os(macOS)
import CryptoKit
import Darwin
import Foundation
import JavaScriptCore

 
 
enum ModuleScriptFootprint {
    static func current() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
    }
}

 
 
 
 
 
final class ModuleScriptPeakWatch: @unchecked Sendable {
    private let read: () -> Int64
    private let now: () -> UInt64
    private let deadline: UInt64
    private let lock = NSLock()
    private var highest: Int64
    private var stopped = false

    init(read: @escaping () -> Int64, now: @escaping () -> UInt64, limit: UInt64) {
        self.read = read
        self.now = now
        let start = now()
        deadline = start > UInt64.max - limit ? UInt64.max : start + limit
        highest = read()
    }

     
     
    @discardableResult
    func sample() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped, now() <= deadline else { return false }
        highest = max(highest, read())
        return true
    }

     
    func stop() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        if !stopped {
            stopped = true
            highest = max(highest, read())
        }
        return highest
    }

     
     
     
    static func start(_ read: @escaping () -> Int64, every: TimeInterval = 0.002,
                      for limit: TimeInterval = 5) -> () -> Int64 {
        let watch = ModuleScriptPeakWatch(read: read, now: { DispatchTime.now().uptimeNanoseconds },
                                          limit: UInt64(max(0, limit) * 1_000_000_000))
        let interval = DispatchTimeInterval.microseconds(max(1, Int(every * 1_000_000)))
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .microseconds(500))
        timer.setEventHandler { if !watch.sample() { timer.cancel() } }
        timer.resume()
        return {
            timer.cancel()
            return watch.stop()
        }
    }

     
    private static let queue = DispatchQueue(label: "clash.script.peak", qos: .utility)
}

 
 
 
struct ModuleScriptSourceCache {
    let byteLimit: Int
    private var entries: [String: (text: String, bytes: Int)] = [:]
    private var order: [String] = []
    private(set) var bytes = 0

    init(byteLimit: Int) { self.byteLimit = byteLimit }

    var count: Int { entries.count }

    mutating func text(for digest: String) -> String? {
        guard let entry = entries[digest] else { return nil }
        order.removeAll { $0 == digest }
        order.append(digest)
        return entry.text
    }

    mutating func insert(_ text: String, bytes size: Int, for digest: String) {
        guard size <= byteLimit, entries[digest] == nil else { return }
        while bytes + size > byteLimit, let oldest = order.first {
            order.removeFirst()
            bytes -= entries.removeValue(forKey: oldest)?.bytes ?? 0
        }
        entries[digest] = (text, size)
        order.append(digest)
        bytes += size
    }

    mutating func removeAll() {
        entries.removeAll()
        order.removeAll()
        bytes = 0
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
final class ModuleScriptHost: ModuleScriptHosting, @unchecked Sendable {
     
     
     
     
    struct Configuration: Equatable, Sendable {
         
        var idleTrimAfter: Double
         
        var residueReadAfter: Double = 5
        var sourceCacheBytes: Int
         
         
         
         
         
         
        var overrunGraceFloor: Double = 1
        var overrunGraceShare: Double = 0.2
         
         
         
        var heldThreadsStoppingRetries = 2

        func overrunGrace(forTimeout timeout: Double) -> Double {
            max(overrunGraceFloor, overrunGraceShare * timeout)
        }
        var session: ModuleScriptSessionLimits

         
        init(_ host: ModuleScriptLimitsTable.Host, run: ModuleScriptLimitsTable.Run) {
            idleTrimAfter = host.idleTrimAfter
            sourceCacheBytes = host.sourceCacheBytes
            session = ModuleScriptSessionLimits(run)
        }

         
        init() {
            let table = ModuleScriptLimitsTable.current
            self.init(table.tunnel, run: table.tunnelRun)
        }

         
        static var platformDefault: Configuration {
            let table = ModuleScriptLimitsTable.current
            return Configuration(table.tunnel, run: table.tunnelRun)
        }

         
        static var app: Configuration {
            let table = ModuleScriptLimitsTable.current
            return Configuration(table.app, run: table.appRun)
        }
    }

     
    private final class Job: @unchecked Sendable {
        let id: UUID
        let declaration: ModuleScriptDeclaration
        let phase: ModuleScriptPhase?
        let request: ModuleScriptHostRequest?
        let response: ModuleScriptHostResponse?
        let body: Data?
        let timeout: Double
        let deadline: UInt64
         
         
        let cancelled: ModuleScriptFlag
         
         
        var retrying: ModuleScriptQuarantine.Entry?
        private let lock = NSLock()
        private var completion: ((ModuleScriptHostOutcome) -> Void)?

        init(id: UUID, declaration: ModuleScriptDeclaration, phase: ModuleScriptPhase?,
             request: ModuleScriptHostRequest?, response: ModuleScriptHostResponse?, body: Data?,
             timeout: Double, deadline: UInt64, cancelled: ModuleScriptFlag,
             completion: @escaping (ModuleScriptHostOutcome) -> Void) {
            self.id = id
            self.cancelled = cancelled
            self.declaration = declaration
            self.phase = phase
            self.request = request
            self.response = response
            self.body = body
            self.timeout = timeout
            self.deadline = deadline
            self.completion = completion
        }

         
        func finish(_ outcome: ModuleScriptHostOutcome) {
            lock.lock()
            let completion = self.completion
            self.completion = nil
            lock.unlock()
            completion?(outcome)
        }
    }

     
     
    private final class Answer: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Int, Never>?

        init(_ continuation: CheckedContinuation<Int, Never>) { self.continuation = continuation }

        func give(_ value: Int) {
            lock.lock()
            let continuation = self.continuation
            self.continuation = nil
            lock.unlock()
            continuation?.resume(returning: value)
        }
    }

     
     
     
     
     
     
    private final class SessionHandle {
        var session: ModuleScriptSession?
        let settled = ModuleScriptFlag()
         
         
         
         
        var learnFrom: Int64?
         
         
         
        var peak: (() -> Int64)?

         
        func stopWatching() -> Int64? {
            let watch = peak
            peak = nil
            return watch?()
        }
    }

    private struct Running {
        let job: Job
        let handle: SessionHandle
         
        let lane: Lane
        let startedAt: UInt64
        let footprintAtStart: Int64
         
         
         
        let warmAndAlone: Bool
        let startsBefore: Int
        let sessionID: String
         
         
         
        var settled = false
    }

    private enum SourceLoad {
        case text(String)
        case refused(ModuleScriptSkipReason)
    }

     
    static let scriptsTracked = 64

     
     
    static let measuredBodyBytes = 256 << 10
     
     
     
    static let observedRunPerByteCap = 6.0

     
     
    static let readingsKept = 8

     
    static let readingsCounted = 4

     
     
     
     
     
     
    static func runPerByteFigure(_ readings: [Double]) -> Double? {
        guard readings.count >= readingsCounted else { return nil }
        return readings.sorted(by: >)[1]
    }

     
     
     
    static func metricsKey(_ declaration: ModuleScriptDeclaration) -> String {
        declaration.scriptPath.isEmpty ? "sha256:" + declaration.sourceSHA256 : declaration.scriptPath
    }

    let configuration: Configuration
    let store: ModuleScriptStore
    let quarantine: ModuleScriptQuarantine

     
     
    private let control = DispatchQueue(label: "modules.scripts.control", qos: .utility)

    private let services: ModuleScriptServices
    private let makeVirtualMachine: () -> JSVirtualMachine?
    private let footprint: () -> Int64
     
     
    private let watchPeak: (@escaping () -> Int64) -> () -> Int64
    private let now: () -> UInt64
     
     
    private let date: () -> Date
    private let onStop: (ModuleScriptStopReason) -> Void

     
     
     
    private var lane = Lane()
     
     
     
    private var heldLanes = 0
    private var stopReason: ModuleScriptStopReason?
    private var hasRuntime = false {
        didSet {
            if !hasRuntime {
                ranOnRuntime = false
                ranALargeBodyOnRuntime = false
            }
        }
    }
     
     
     
    private var ranOnRuntime = false {
        didSet {
            shared.lock()
            storedHasRuntime = ranOnRuntime
            shared.unlock()
        }
    }
     
     
    private var ranALargeBodyOnRuntime = false {
        didSet {
            shared.lock()
            storedRanALargeBody = ranALargeBodyOnRuntime
            shared.unlock()
        }
    }
     
     
    private var collecting = false
     
     
    private var baseline: Int64 = 0
    private var running: [UUID: Running] = [:]
     
     
    private var starts = 0
    private var sources: ModuleScriptSourceCache
    private var idleTrim: DispatchWorkItem?
    private var residueRead: DispatchWorkItem?

     
     
     
     
    private final class Lane {
        let thread = ModuleScriptThread(name: "modules.scripts")
        let monitor = ModuleScriptSliceMonitor()
        var runtime: ModuleScriptRuntime?
        let contexts = NSHashTable<JSContext>.weakObjects()
    }

     
    private let shared = NSLock()
    private var storedAvailability: ModuleScriptAvailability = .available
    private var storedMetrics = ModuleScriptHostMetrics()
    private var storedCollections = 0
    private var storedHasRuntime = false
    private var storedRanALargeBody = false

    init(
        configuration: Configuration = .platformDefault,
        services: ModuleScriptServices,
        store: ModuleScriptStore,
        quarantine: ModuleScriptQuarantine,
        makeVirtualMachine: @escaping () -> JSVirtualMachine? = { JSVirtualMachine() },
        footprint: @escaping () -> Int64 = ModuleScriptFootprint.current,
        watchPeak: @escaping (@escaping () -> Int64) -> () -> Int64 = { ModuleScriptPeakWatch.start($0) },
        now: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds },
        date: @escaping () -> Date = { Date() },
        onStop: @escaping (ModuleScriptStopReason) -> Void = { _ in }
    ) {
        self.configuration = configuration
        self.services = services
        self.store = store
        self.quarantine = quarantine
        self.makeVirtualMachine = makeVirtualMachine
        self.footprint = footprint
        self.watchPeak = watchPeak
        self.now = now
        self.date = date
        self.onStop = onStop
        sources = ModuleScriptSourceCache(byteLimit: configuration.sourceCacheBytes)
        storedMetrics.quarantined = quarantine.all.count
    }

     
    deinit {
        let lane = self.lane
        lane.thread.async { lane.runtime = nil }
    }

     
     
     
     
    static func timeout(for script: ModuleScriptDeclaration, configuration: Configuration) -> Double {
        max(script.timeoutSeconds, 0.05)
    }

     
     
    static func deadline(after timeout: Double, from start: UInt64) -> UInt64 {
        guard timeout < ModuleScriptDefaults.neverSeconds else { return UInt64.max >> 1 }
        return start + UInt64(timeout * 1_000_000_000)
    }

     

    func run(
        _ script: ModuleScriptDeclaration, phase: ModuleScriptPhase?,
        request: ModuleScriptHostRequest?, response: ModuleScriptHostResponse?, body: Data?
    ) async -> ModuleScriptHostOutcome {
        let timeout = Self.timeout(for: script, configuration: configuration)
        let id = UUID()
        let deadline = Self.deadline(after: timeout, from: now())
         
         
         
        let cancelled = ModuleScriptFlag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<ModuleScriptHostOutcome, Never>) in
                let job = Job(id: id, declaration: script, phase: phase, request: request, response: response,
                              body: body, timeout: timeout, deadline: deadline, cancelled: cancelled,
                              completion: { continuation.resume(returning: $0) })
                control.async { self.admit(job) }
            }
        } onCancel: {
            cancelled.raise()
            self.control.async { self.cancel(id) }
        }
    }

    var availability: ModuleScriptAvailability {
        shared.lock()
        defer { shared.unlock() }
        return storedAvailability
    }

    func stop(_ reason: ModuleScriptStopReason) {
        control.async { self.stopNow(reason) }
    }

     
     
     
     
    func trim() {
        control.async {
            guard self.running.isEmpty else { return self.collectGarbage() }
            self.trimNow()
        }
    }

     
     
     
    func trim(keepingTheVM: Bool) {
        guard keepingTheVM else { return trim() }
        control.async {
            guard !self.running.isEmpty else { return }
            self.collectGarbage()
        }
    }

     
     
    var garbageCollections: Int {
        shared.lock()
        defer { shared.unlock() }
        return storedCollections
    }

    func metrics() -> ModuleScriptHostMetrics {
        shared.lock()
        defer { shared.unlock() }
        return storedMetrics
    }

     
    var hasVirtualMachine: Bool {
        shared.lock()
        defer { shared.unlock() }
        return storedHasRuntime
    }

     
     
    var hasStartedAVirtualMachine: Bool {
        shared.lock()
        defer { shared.unlock() }
        return storedMetrics.virtualMachinesCreated > 0
    }

     
     
     
    var hasRunALargeBody: Bool {
        shared.lock()
        defer { shared.unlock() }
        return storedRanALargeBody
    }

     
     
     
    func liveContexts() async -> Int {
        await withCheckedContinuation { continuation in
            let answer = Answer(continuation)
            control.async { [self] in
                let lane = self.lane
                lane.thread.async { answer.give(lane.contexts.allObjects.count) }
            }
            control.asyncAfter(deadline: .now() + 2) { answer.give(-1) }
        }
    }

     

     
     
    private static func fits(_ job: Job) -> Bool {
        switch job.declaration.phase {
        case nil: return job.phase == nil && job.request == nil && job.response == nil
        case .request?: return job.phase == .request && job.request != nil
        case .response?: return job.phase == .response && job.request != nil && job.response != nil
        }
    }

    private func admit(_ job: Job) {
        if job.cancelled.isRaised { return end(job, .skipped(.cancelled), measured: nil) }
        if let stopReason { return end(job, .skipped(.stopped(stopReason)), measured: nil) }
        guard Self.fits(job) else { return end(job, .skipped(.phaseMismatch), measured: nil) }
        let digest = job.declaration.sourceSHA256.lowercased()
        if let paused = quarantine.entry(for: digest) {
            if let hold = retryHold(paused, digest: digest) {
                let pause = ModuleScriptPause(sha256: digest, since: paused.pausedSince, timeoutSeconds: paused.timeoutSeconds,
                                              waiting: hold)
                return end(job, .skipped(.paused(pause)), measured: nil)
            }
            job.retrying = paused
            services.log(#"[script] \#(job.declaration.name): retried after its pause (caught \#(paused.strikes) time(s) in a row)"#)
        }
         
         
         
        start(job)
    }

     
     
     
     
     
    private func retryHold(_ paused: ModuleScriptQuarantine.Entry, digest: String) -> ModuleScriptPause.Waiting? {
         
         
        if let retryAt = paused.retryAt, case let now = date(), now < retryAt,
           retryAt.timeIntervalSince(now) <= ModulePauseBackoff.delays.last ?? 0 {
            return .until(retryAt)
        }
         
         
        if running.values.contains(where: { !$0.settled && $0.job.retrying != nil && $0.job.declaration.sourceSHA256.lowercased() == digest }) {
            return .retryRunning
        }
        guard heldLanes < configuration.heldThreadsStoppingRetries else {
            if !paused.waitsForTunnelStart { quarantine.markWaitingForThreads(digest, log: services.log) }
            return .tunnelStart(heldThreads: heldLanes)
        }
        return nil
    }

    private func start(_ job: Job) {
        let source: String
        switch loadSource(job.declaration) {
        case .text(let text): source = text
         
         
        case .refused(let reason): return end(job, .skipped(reason), measured: nil)
        }
        idleTrim?.cancel()
        idleTrim = nil
        residueRead?.cancel()
        residueRead = nil
        let reading = footprint()
        if !hasRuntime {
            baseline = reading
            hasRuntime = true
        }
        let id = job.id
        let handle = SessionHandle()
        let sessionID = Self.sessionID()
        let lane = self.lane
        let warmAndAlone = ranOnRuntime && !running.values.contains { $0.lane === lane }
        starts &+= 1
        running[id] = Running(job: job, handle: handle, lane: lane, startedAt: now(), footprintAtStart: reading,
                              warmAndAlone: warmAndAlone, startsBefore: starts, sessionID: sessionID)
         
         
         
        if job.timeout < ModuleScriptDefaults.neverSeconds {
            let grace = min(configuration.overrunGrace(forTimeout: job.timeout), ModuleScriptDefaults.neverSeconds)
            let (watchAt, overflowed) = job.deadline.addingReportingOverflow(UInt64(grace * 1_000_000_000))
            if !overflowed {
                control.asyncAfter(deadline: DispatchTime(uptimeNanoseconds: watchAt)) { [weak self] in self?.watch(id) }
            }
        }
        let limits = configuration.session
        lane.thread.async { [weak self] in
            self?.open(job, handle: handle, lane: lane, source: source, limits: limits, sessionID: sessionID)
        }
    }

     
     
    private func open(_ job: Job, handle: SessionHandle, lane: Lane, source: String, limits: ModuleScriptSessionLimits,
                      sessionID: String) {
        let id = job.id
        guard !handle.settled.isRaised else {
            control.async { [weak self] in self?.released(id) }
            return
        }
        let cold = lane.runtime == nil
        if lane.runtime == nil {
            do {
                lane.runtime = try ModuleScriptRuntime(makeVirtualMachine: makeVirtualMachine)
                updateMetrics { $0.virtualMachinesCreated += 1 }
            } catch {
                let reason = ModuleScriptStopReason.javaScriptUnavailable(String(describing: error))
                control.async { [weak self] in
                    self?.stopNow(reason)
                    self?.released(id)
                }
                return
            }
        }
        guard let context = lane.runtime?.makeContext() else {
            let reason = ModuleScriptStopReason.javaScriptUnavailable(ModuleScriptRuntime.Failure.noContext.description)
            control.async { [weak self] in
                self?.stopNow(reason)
                self?.released(id)
            }
            return
        }
        lane.contexts.add(context)
        noteContexts(lane)
         
         
         
        if !cold, (job.body?.count ?? 0) >= Self.measuredBodyBytes {
            handle.learnFrom = footprint()
            handle.peak = watchPeak(footprint)
        }
        let session = ModuleScriptSession(
            declaration: job.declaration, request: job.request, response: job.response,
            body: job.body, context: context, thread: lane.thread, monitor: lane.monitor, runID: id, store: store,
            services: services, limits: limits, timeoutSeconds: job.timeout, deadline: job.deadline,
            sessionID: sessionID, settled: handle.settled, now: now,
            completion: { [weak self] outcome in
                guard let self else { return }
                self.control.async { self.sessionEnded(id, outcome) }
            })
        handle.session = session
        session.start(source: source)
    }

     
    private func cancel(_ id: UUID) {
        if running[id] != nil { settle(id, .skipped(.cancelled)) }
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    private func watch(_ id: UUID) {
        guard let entry = running[id] else { return }
        guard entry.lane.monitor.isInside(id) else {
            if !entry.settled { settle(id, .timedOut(seconds: entry.job.timeout)) }
            return
        }
        entry.handle.settled.raise()
        let declaration = entry.job.declaration
        let digest = declaration.sourceSHA256.lowercased()
        let seconds = entry.job.timeout
        _ = entry.handle.stopWatching()
        running[id] = nil
        let caught = date()
         
         
        let previous = quarantine.entry(for: digest).flatMap { $0.retryAt == nil ? nil : $0 }
        let strikes = (previous?.strikes ?? 0) + 1
        let retryAt = caught.addingTimeInterval(ModulePauseBackoff.delay(afterStrike: strikes))
        let module = declaration.module
        let url = entry.job.request?.url
        let grace = configuration.overrunGrace(forTimeout: seconds)
        let place = (module.map { #" of 「\#($0.name)」"# } ?? "") + (url.map { #" on \#($0)"# } ?? "")
        services.log(#"[Script Timeout] \#(declaration.name)\#(place): still running synchronous code \#(grace) s past its "#
                     + #"\#(seconds) s timeout; its body \#(digest) is paused for \#(ModulePauseBackoff.words(afterStrike: strikes)), "#
                     + #"retried at \#(ModuleScriptPause.timeText(retryAt)), and the other scripts go on on a new thread"#)
        quarantine.add(ModuleScriptQuarantine.Entry(
            sha256: digest, scriptName: declaration.name, scriptPath: declaration.scriptPath, at: caught,
            timeoutSeconds: seconds, reason: #"ran synchronous code past its \#(seconds) s timeout"#,
            moduleID: module?.id, moduleName: module?.name, url: url, since: previous?.pausedSince ?? caught,
            strikes: strikes, retryAt: retryAt), log: services.log)
        let count = quarantine.all.count
        updateMetrics { $0.quarantined = count }
        giveUp(entry.lane, held: entry.handle,
               stoppedBy: .overran(scriptName: declaration.name, sha256: digest, seconds: seconds))
         
        if !entry.settled { end(entry.job, .timedOut(seconds: seconds), measured: nil) }
    }

     
     
     
     
     
     
     
     
     
    private func giveUp(_ given: Lane, held: SessionHandle, stoppedBy reason: ModuleScriptStopReason) {
        var handles = [held]
        for (id, entry) in running where entry.lane === given {
            settle(id, .skipped(.stopped(reason)))
            _ = entry.handle.stopWatching()
            handles.append(entry.handle)
            running[id] = nil
        }
        if lane === given {
            lane = Lane()
            hasRuntime = false
        }
        heldLanes += 1
        services.log(#"[script] \#(heldLanes) script thread(s) held by a script past its timeout"#)
        given.thread.async { [weak self] in
            for handle in handles { handle.session = nil }
            given.runtime = nil
            self?.control.async { self?.laneCameBack() }
        }
    }

     
    private func laneCameBack() {
        heldLanes -= 1
        services.log(#"[script] a script past its timeout returned; \#(heldLanes) script thread(s) still held"#)
         
         
        if heldLanes < configuration.heldThreadsStoppingRetries { quarantine.threadsFreed(log: services.log) }
    }

     
     
     
     
    private func settle(_ id: UUID, _ outcome: ModuleScriptHostOutcome, say: Bool = true) {
        guard var entry = running[id], !entry.settled else { return }
        entry.settled = true
        running[id] = entry
        entry.handle.settled.raise()
        let milliseconds = Int((now() &- entry.startedAt) / 1_000_000)
        if say { log(outcome, entry.job.declaration.name, entry.sessionID, milliseconds) }
        end(entry.job, outcome, measured: say ? (milliseconds, footprint() - entry.footprintAtStart) : nil, say: false)
        let handle = entry.handle
        entry.lane.thread.async { handle.session?.end(outcome) }
    }

    private func endPause(of job: Job) {
        quarantine.remove(sha256: job.declaration.sourceSHA256, log: services.log,
                          saying: { #"[script] \#($0.scriptName) came back on its retry: no longer paused"# })
        let count = quarantine.all.count
        updateMetrics { $0.quarantined = count }
    }

     
    private func released(_ id: UUID) {
        guard let entry = running[id], entry.settled else { return }
        _ = entry.handle.stopWatching()
        running[id] = nil
        let lane = entry.lane
        lane.thread.async { [weak self] in self?.noteContexts(lane) }
        guard stopReason == nil else { return }
        scheduleIdleTrimIfIdle()
    }

    private func sessionEnded(_ id: UUID, _ outcome: ModuleScriptHostOutcome) {
        guard let entry = running[id] else { return }
         
         
        if entry.job.retrying != nil { endPause(of: entry.job) }
        let peak = entry.handle.stopWatching()
        if entry.settled { return released(id) }
        running[id] = nil
        if hasRuntime, entry.lane === lane {
            ranOnRuntime = true
            if (entry.job.body?.count ?? 0) >= Self.measuredBodyBytes { ranALargeBodyOnRuntime = true }
        }
        let milliseconds = Int((now() &- entry.startedAt) / 1_000_000)
        let current = footprint()
        log(outcome, entry.job.declaration.name, entry.sessionID, milliseconds)
        let over = current - baseline
        updateMetrics { metrics in
            metrics.footprintBytes = over
            metrics.footprintBytesPeak = max(metrics.footprintBytesPeak, over)
        }
        let alone = entry.warmAndAlone && starts == entry.startsBefore
         
         
        let learned = entry.handle.learnFrom.flatMap { from -> Double? in
            guard alone, let peak, let bytes = entry.job.body?.count, bytes > 0 else { return nil }
            return min(Double(max(0, peak - from)) / Double(bytes), Self.observedRunPerByteCap)
        }
        end(entry.job, outcome, measured: (milliseconds, current - entry.footprintAtStart), learned: learned)
        let lane = entry.lane
        lane.thread.async { [weak self] in self?.noteContexts(lane) }
        guard stopReason == nil else { return }
        scheduleIdleTrimIfIdle()
    }

    private func end(_ job: Job, _ outcome: ModuleScriptHostOutcome,
                     measured: (milliseconds: Int, footprintDelta: Int64)?, learned: Double? = nil, say: Bool = true) {
        if say, measured == nil, case .skipped(let reason) = outcome {
            services.log(#"[script] \#(job.declaration.name) not run: \#(Self.words(reason))"#)
        }
         
        let storeBytes = store.knownTotalBytes
        let path = Self.metricsKey(job.declaration)
        updateMetrics { metrics in
            metrics.runs += 1
            metrics.storeBytes = storeBytes
            if metrics.scripts[path] == nil, metrics.scripts.count >= Self.scriptsTracked,
               let dropped = metrics.scripts.keys.first {
                metrics.scripts[dropped] = nil
            }
            var script = metrics.scripts[path] ?? ModuleScriptHostMetrics.Script()
            script.runs += 1
            switch outcome {
            case .done:
                metrics.done += 1
                script.done += 1
            case .aborted:
                metrics.aborted += 1
                script.aborted += 1
            case .timedOut:
                metrics.timedOut += 1
                script.timedOut += 1
            case .skipped:
                metrics.skipped += 1
                script.skipped += 1
            }
            if let measured {
                script.lastMilliseconds = measured.milliseconds
                script.footprintDeltaPeakBytes = max(script.footprintDeltaPeakBytes, measured.footprintDelta)
                 
                if let learned {
                    script.runPerByteReadings = Array((script.runPerByteReadings + [learned]).suffix(Self.readingsKept))
                }
            }
            metrics.scripts[path] = script
        }
        job.finish(outcome)
    }

     
     
    static func words(_ reason: ModuleScriptSkipReason) -> String {
        if case .paused(let pause) = reason { return pause.description }
        return "\(reason)"
    }

     
    private func log(_ outcome: ModuleScriptHostOutcome, _ name: String, _ sessionID: String, _ milliseconds: Int) {
        let who = #"\#(name) \#(sessionID)"#
        switch outcome {
        case .done(let result): services.log(#"[script] \#(who) done in \#(milliseconds) ms: \#(Self.summary(result))"#)
        case .aborted(let message): services.log(#"[Script Aborted] \#(who): \#(message)"#)
        case .timedOut(let seconds): services.log(#"[Script Timeout] \#(who): no $done within \#(seconds) s"#)
        case .skipped(let reason): services.log(#"[script] \#(who) ended without a result: \#(reason)"#)
        }
    }

    static func summary(_ result: ModuleScriptResult) -> String {
        func fields(_ edit: ModuleScriptEdit) -> String {
            [edit.url.map { #"url \#($0)"# }, edit.status.map { #"status \#($0)"# },
             edit.headers.map { #"\#($0.count) headers"# }, edit.body.map { #"body \#($0.count) bytes"# }]
                .compactMap { $0 }.joined(separator: #", "#)
        }
        switch result {
        case .passThrough: return #"unchanged"#
        case .modifyRequest(let edit): return #"request changed (\#(fields(edit)))"#
        case .respond(let edit): return #"answered here (\#(fields(edit)))"#
        case .modifyResponse(let edit): return #"response changed (\#(fields(edit)))"#
        case .closeConnection: return #"connection closed"#
        case .completed(let json?): return #"completed (\#(json.utf8.count) bytes of JSON)"#
        case .completed(nil): return #"completed with nothing"#
        }
    }

     

    private func loadSource(_ declaration: ModuleScriptDeclaration) -> SourceLoad {
        let digest = declaration.sourceSHA256.lowercased()
        if let text = sources.text(for: digest) { return .text(text) }
        guard let data = try? Data(contentsOf: declaration.sourceFile) else {
            return .refused(.sourceMissing(declaration.sourceFile.path))
        }
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == digest else { return .refused(.sourceMismatch(expected: digest, actual: actual)) }
         
         
         
        let needed = data.count * ModuleScriptMemory.bytesPerSourceByte
        let memory = configuration.session.memory
        guard memory.allows(needed) else {
            return .refused(.lowMemory(neededBytes: needed, spareBytes: memory.spareBytes ?? 0))
        }
        let text = String(decoding: data, as: UTF8.self)
        sources.insert(text, bytes: data.count, for: digest)
        let cacheBytes = sources.bytes
        let key = Self.metricsKey(declaration)
        updateMetrics { metrics in
            metrics.sourceCacheBytes = cacheBytes
            metrics.scripts[key, default: ModuleScriptHostMetrics.Script()].sourceBytes = data.count
        }
        return .text(text)
    }

    private func scheduleIdleTrimIfIdle() {
        guard running.isEmpty, hasRuntime, stopReason == nil else { return }
        idleTrim?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.trimNow() }
        idleTrim = work
        control.asyncAfter(deadline: .now() + configuration.idleTrimAfter, execute: work)
    }

    private func trimNow() {
        idleTrim?.cancel()
        idleTrim = nil
        guard running.isEmpty, hasRuntime, stopReason == nil else { return }
        dropRuntime()
        updateMetrics { $0.idleTrims += 1 }
        let work = DispatchWorkItem { [weak self] in self?.readResidue() }
        residueRead = work
        control.asyncAfter(deadline: .now() + configuration.residueReadAfter, execute: work)
    }

     
     
     
    private func collectGarbage() {
        guard hasRuntime, stopReason == nil, !collecting else { return }
        collecting = true
        let lane = self.lane
        lane.thread.async { [weak self] in
            var collected = false
            if let context = lane.contexts.allObjects.first {
                JSGarbageCollect(context.jsGlobalContextRef)
                collected = true
            }
            guard let self else { return }
            if collected {
                self.shared.lock()
                self.storedCollections += 1
                self.shared.unlock()
            }
            self.control.async { self.collecting = false }
        }
    }

    private func readResidue() {
        residueRead = nil
        let residue = footprint() - baseline
        updateMetrics { metrics in
            metrics.residueBytes = residue
            metrics.footprintBytes = residue
        }
        services.log(#"[script] idle: \#(residue) bytes over the reading before scripts began, "#
                     + #"\#(configuration.residueReadAfter) s after the VM was let go"#)
    }

     
     
    private func dropRuntime() {
        hasRuntime = false
        sources.removeAll()
        updateMetrics { $0.sourceCacheBytes = 0 }
        let lane = self.lane
        lane.thread.async { [weak self] in
            lane.runtime = nil
            self?.noteContexts(lane)
        }
    }

    private func stopNow(_ reason: ModuleScriptStopReason) {
        guard stopReason == nil else { return }
        stopReason = reason
        shared.lock()
        storedAvailability = .stopped(reason)
        storedMetrics.stopped = "\(reason)"
        shared.unlock()
        services.log(#"[script] scripts stopped: \#(reason)"#)
         
        onStop(reason)
        idleTrim?.cancel()
        idleTrim = nil
        residueRead?.cancel()
        residueRead = nil
         
        for id in running.keys { settle(id, .skipped(.stopped(reason)), say: false) }
        dropRuntime()
    }

     
    private func noteContexts(_ lane: Lane) {
        let live = lane.contexts.allObjects.count
        updateMetrics { metrics in
            metrics.contexts = live
            metrics.contextsPeak = max(metrics.contextsPeak, live)
        }
    }

    private func updateMetrics(_ body: (inout ModuleScriptHostMetrics) -> Void) {
        shared.lock()
        body(&storedMetrics)
        shared.unlock()
    }

    private static func sessionID() -> String {
        String(format: "%08x", UInt32.random(in: .min ... .max))
    }
}
#endif
