#if os(iOS) || os(macOS)
import Foundation

 
 
 

 
 
 
 
 
 
 
 
final class ModuleSessionTable {
    private struct Entry {
         
        let exchange: ModuleTableSession
         
        let caFingerprint: String?
    }

    private let queue: DispatchQueue
    private var entries: [ObjectIdentifier: Entry] = [:]

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    var count: Int { entries.count }
     
     
    fileprivate var waiting: [ModuleWaitingSession] = []
     
    fileprivate var handshaking = 0
    fileprivate var admitting = false
    fileprivate var recheckScheduled = false
     
     
    fileprivate var forcedSinceRecheck = 0
     
     
     
    fileprivate var firstsSinceRecheck = 0
    fileprivate var firstsWindowStart: TimeInterval = -.infinity
     
    fileprivate var spell: (count: Int, longest: Int)?
     
    fileprivate var onRemoved: (() -> Void)?
     
     
    fileprivate var live: [String: Int] = [:]
     
    func isLive(_ host: String) -> Bool { (live[host] ?? 0) > 0 }

     
     
     
    var longestWait: TimeInterval = 1
     
    var waitRecheck: TimeInterval = ModuleInterceptor.waitRecheck
    var waitingCount: Int { waiting.count }
     
     
    fileprivate(set) var services: ModuleExchangeServices?

    fileprivate func add(_ exchange: ModuleTableSession, caFingerprint: String?) {
        dispatchPrecondition(condition: .onQueue(queue))
        entries[ObjectIdentifier(exchange)] = Entry(exchange: exchange, caFingerprint: caFingerprint)
    }

    fileprivate func remove(_ key: ObjectIdentifier) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard entries.removeValue(forKey: key) != nil else { return }
        onRemoved?()
    }

     
    fileprivate func endWaiting(where ends: (ModuleWaitingSession) -> Bool) {
        let ending = waiting.filter(ends)
        waiting.removeAll(where: ends)
        for session in ending { session.end() }
    }

     
     
     
    @discardableResult
    func closeDecrypted(notOf fingerprint: String) -> (closed: Int, ended: Int) {
        dispatchPrecondition(condition: .onQueue(queue))
        let other = { (ca: String?) in ca != nil && ca != fingerprint }
        var closed = 0
        for entry in entries.values where other(entry.caFingerprint) {
            entry.exchange.close()
            closed += 1
        }
        let ended = waiting.filter { other($0.caFingerprint) }.count
        endWaiting { other($0.caFingerprint) }
        return (closed, ended)
    }

    func closeAll() {
        dispatchPrecondition(condition: .onQueue(queue))
        for entry in entries.values { entry.exchange.close() }
        endWaiting { _ in true }
    }

     
     
     
     
    func adoptNewest() {
        dispatchPrecondition(condition: .onQueue(queue))
        for entry in entries.values { entry.exchange.adoptNewestIfIdle() }
    }

     
     
     
    func shed(for rung: ModuleEngineReport.Rung) {
        dispatchPrecondition(condition: .onQueue(queue))
        for entry in entries.values { entry.exchange.shed(for: rung) }
    }

     
     
     
    func closeIdle() -> [ModuleIdleClose] {
        dispatchPrecondition(condition: .onQueue(queue))
        return entries.values.compactMap { $0.exchange.closeIfIdle(idleFor: idleBeforeClosing) }
    }

     
     
    var idleBeforeClosing = ModuleIdleClose.idleBeforeClosing

     
     
    var census: ModuleSessionCensus {
        dispatchPrecondition(condition: .onQueue(queue))
        var census = ModuleSessionCensus()
        for entry in entries.values {
            if entry.exchange.speaksHTTP2 { census.http2 += 1 } else { census.http1 += 1 }
            if !entry.exchange.askedOn { census.neverAskedOn += 1 }
        }
        return census
    }
}

 
 
struct ModuleSessionCensus: Equatable {
    var http1 = 0
    var http2 = 0
    var neverAskedOn = 0
}

 
 
 
struct ModuleMemoryCensus: Equatable {
    var sessions: ModuleSessionCensus
    var bodiesHeld: Int
    var bodyBytesReserved: Int64
    var scriptEngineUp: Bool
}

 
 
 
 
 
final class ModuleHeldClient: ModuleStream {
    private let base: ModuleStream
    private let queue: DispatchQueue
     
     
    private let hasRequest: Bool
    private var kept = Data()
    private var ended = false
    private var failure: Error?
    private var reading = false
    private var asked: (maximum: Int, completion: (Data?, Bool, Error?) -> Void)?
     
    var onEnd: (() -> Void)?
     
     
     
    static let keptAtMost = 64 << 10
    var keptBytes: Int { kept.count }

    init(_ base: ModuleStream, queue: DispatchQueue, hasRequest: Bool = false) {
        self.base = base
        self.queue = queue
        self.hasRequest = hasRequest
    }

     
    func watch() {
        guard !reading, !ended, failure == nil, kept.count < Self.keptAtMost else { return }
        reading = true
        base.receive(maximumLength: 16 * 1_024) { [self] data, isComplete, error in
            reading = false
            if let data { kept += data }
            if isComplete { ended = true }
            if let error { failure = error }
            if let pending = asked {
                asked = nil
                return serve(pending.maximum, pending.completion)
            }
            guard onEnd != nil else { return }
             
             
            if failure != nil || (ended && !hasRequest && kept.isEmpty) {
                let end = onEnd
                onEnd = nil
                end?()
            } else if !ended {
                watch()
            }
        }
    }

     
     
    func takeAllIfEnded() -> Data? {
        guard ended, failure == nil, !reading, asked == nil else { return nil }
        onEnd = nil
        let all = kept
        kept = Data()
        return all
    }

    func receive(maximumLength: Int, _ completion: @escaping (Data?, Bool, Error?) -> Void) {
        onEnd = nil
        if !kept.isEmpty || ended || failure != nil {
            return queue.async { [self] in serve(maximumLength, completion) }
        }
        guard reading else { return base.receive(maximumLength: maximumLength, completion) }
        asked = (maximumLength, completion)
    }

    private func serve(_ maximum: Int, _ completion: (Data?, Bool, Error?) -> Void) {
        guard kept.isEmpty else {
            let piece = Data(kept.prefix(maximum))
            kept = Data(kept.dropFirst(piece.count))
            return completion(piece, kept.isEmpty && ended, nil)
        }
        completion(nil, ended, failure)
    }

    func send(_ data: Data, isFinal: Bool, _ completion: @escaping (Error?) -> Void) {
        base.send(data, isFinal: isFinal, completion)
    }

    func cancel() {
        onEnd = nil
        base.cancel()
    }
}

 
 
 
final class ModuleHostSlot {
    private weak var table: ModuleSessionTable?
    private let host: String
    private var counted = false

    fileprivate init(_ table: ModuleSessionTable, host: String) {
        self.table = table
        self.host = host
    }

    fileprivate func begin() {
        guard !counted, let table else { return }
        counted = true
        table.live[host, default: 0] += 1
    }

    fileprivate func end() {
        guard counted, let table else { return }
        counted = false
        let left = (table.live[host] ?? 1) - 1
        table.live[host] = left > 0 ? left : nil
    }
}

 
 
 
final class ModuleWaitingSession {
    let host: String
    let caFingerprint: String?
    let since: TimeInterval
    let client: ModuleHeldClient
     
    fileprivate var held = false
     
    fileprivate var firstHeldBack = false
    private var go: ((ModuleStream) -> Void)?
    private var ended: (() -> Void)?

    fileprivate init(host: String, caFingerprint: String?, since: TimeInterval, client: ModuleHeldClient,
                     go: @escaping (ModuleStream) -> Void, ended: @escaping () -> Void) {
        self.host = host
        self.caFingerprint = caFingerprint
        self.since = since
        self.client = client
        self.go = go
        self.ended = ended
    }

     
    fileprivate func start() {
        client.onEnd = nil
        let going = go
        go = nil
        ended = nil
        going?(client)
    }

     
    fileprivate func end() {
        client.cancel()
        go = nil
        let ending = ended
        ended = nil
        ending?()
    }
}

final class ModuleInterceptor: ModuleIntercepting {
     
     
     
    static let ownLoopWindow: TimeInterval = 10
    static let maximumOwnLoopHosts = 256
    private weak var engine: ModuleEngine?
     
    let leaves: ModuleLeafStore?
     
    private(set) var services: ModuleExchangeServices
    let pinning: ModulePinningMonitor
     
    let sessions: ModuleSessionTable
     
     
    var memoryCensus: ModuleMemoryCensus? {
        ModuleMemoryCensus(sessions: sessions.census, bodiesHeld: services.budget.active,
                           bodyBytesReserved: services.budget.reserved, scriptEngineUp: services.scripts.hasVirtualMachine)
    }
     
     
    let revision: ModuleRunningRevision?
    private let onPinning: ([ModuleEngineReport.PinnedHost]) -> Void
     
    private let onIdentityFailure: (String) -> Void
     
    private var onIdentityWorked: (() -> Void)?
    private var ownLoop: [String: Date] = [:]



    init(engine: ModuleEngine, leaves: ModuleLeafStore?, services: ModuleExchangeServices, pinning: ModulePinningMonitor,
         sessions: ModuleSessionTable? = nil, revision: ModuleRunningRevision? = nil,
         onPinning: @escaping ([ModuleEngineReport.PinnedHost]) -> Void, onIdentityFailure: @escaping (String) -> Void = { _ in },
         onIdentityWorked: (() -> Void)? = nil) {
        self.engine = engine
        self.leaves = leaves
        self.services = services
        self.pinning = pinning
        self.sessions = sessions ?? ModuleSessionTable(queue: services.queue)
        self.sessions.services = services
        self.revision = revision
        self.onPinning = onPinning
        self.onIdentityFailure = onIdentityFailure
        self.onIdentityWorked = onIdentityWorked
         
        self.sessions.onRemoved = { [weak self] in self?.admitWaitingSoon() }
    }

     
    var exchangeCount: Int { sessions.count }

     
    func closeAll() {
        sessions.closeAll()
    }

     
     
     
     
    func shed(for rung: ModuleEngineReport.Rung) {
        dispatchPrecondition(condition: .onQueue(services.queue))
        sessions.shed(for: rung)
    }
    var ownLoopHostCount: Int { ownLoop.count }

     
     
     
     
    func releaseRules() {
        dispatchPrecondition(condition: .onQueue(services.queue))
        services.program = .empty
        sessions.services = services
    }

    func intercept(_ client: ModuleStream, target: ModuleConnectTarget, kind: ModuleInterceptKind, buffered: Data,
                   clientEnded: Bool, onEnd: @escaping () -> Void) -> Bool {
        dispatchPrecondition(condition: .onQueue(services.queue))
         
         
         
        services.allowance.noteActivity()
        guard engine?.passThroughOnly != true else { return false }
        switch kind {
        case .plainHTTP(let host):
             
             
             
            let slot = ModuleHostSlot(sessions, host: host)
            hold(client, host: host, caFingerprint: nil, clientEnded: clientEnded, hasRequest: !buffered.isEmpty, ended: onEnd) { [self] client in
                slot.begin()
                 
                 
                 
                 
                let sent = (client as? ModuleHeldClient)?.takeAllIfEnded()
                run(client, buffered: buffered + (sent ?? Data()), clientEnded: clientEnded || sent != nil,
                    context: ModuleExchangeContext(scheme: "http", host: host, target: target), caFingerprint: nil) { _, _ in
                    slot.end()
                    onEnd()
                }
            }
            return true
        case .tls(let serverName):
            guard let leaves, let engine else { return false }
            let lease: ModuleIdentityLease
            let identity: SecIdentity
            switch ModuleLeafChoice.choose(host: serverName, leaves: leaves) {
            case .present(let presented, let leased):
                identity = presented
                lease = leased
            case .relayUntouched(let why):
                 
                services.log.say("no certificate for \(serverName): \(why); this session is relayed untouched")
                return false
            case .degrade(let why):
                 
                 
                 
                services.log.say("no certificate for \(serverName): \(why); every listed site is relayed untouched")
                engine.passThroughCauses.insert(.identity)
                onIdentityFailure(why)
                return false
            }
            if let worked = onIdentityWorked {
                onIdentityWorked = nil
                worked()
            }
             
             
            let slot = ModuleHostSlot(sessions, host: serverName)
            hold(client, host: serverName, caFingerprint: leaves.caFingerprint, clientEnded: clientEnded,
                 ended: { lease.end(); onEnd() }) { [self] client in
                slot.begin()
                handshake(client, serverName: serverName, target: target, buffered: buffered, clientEnded: clientEnded,
                          identity: identity, lease: lease, onEnd: {
                    slot.end()
                    onEnd()
                })
            }
            return true
        }
    }

     
    private func handshake(_ client: ModuleStream, serverName: String, target: ModuleConnectTarget, buffered: Data, clientEnded: Bool,
                           identity: SecIdentity, lease: ModuleIdentityLease, onEnd: @escaping () -> Void) {
        guard let leaves, let engine else {
            client.cancel()
            lease.end()
            return onEnd()
        }
        let table = sessions
        table.handshaking += 1
        var handshook = false
        let handshakeOver = {
            guard !handshook else { return }
            handshook = true
            table.handshaking -= 1
        }
        services.metrics.update {
            $0.mitmSessions += 1
            $0.mitmSessionsTotal += 1
            $0.mitmSessionsPeak = max($0.mitmSessionsPeak, $0.mitmSessions)
        }
        var over = false
         
         
         
        let metrics = services.metrics, log = services.log, queue = services.queue, grace = services.finalSendTimeout


        let sessionEnded = {
            guard !over else { return }
            over = true


            lease.end()
            metrics.update { $0.mitmSessions = max(0, $0.mitmSessions - 1) }
            onEnd()
        }
        let fingerprint = leaves.caFingerprint
        let revision = self.revision
         
        let protocols = engine.offersHTTP2(serverName: serverName, target: target)
            ? ModuleTLSFront.http2Protocols : ModuleTLSFront.http11Protocols
        ModuleTLSFront.open(client: client, buffered: buffered, clientEnded: clientEnded, identity: identity,
                             queue: queue, applicationProtocols: protocols) { [weak self, weak engine] result in
             
             
             
             
            let successor = (engine?.interceptor as? ModuleInterceptor).flatMap {
                $0.revision == revision && $0.leaves?.caFingerprint == fingerprint ? $0 : nil
            }
            let serving = self ?? successor
            handshakeOver()
            switch result {
            case .failure(let failure):
                if let signal = ModulePinningSignal.of(failure, hello: buffered) { serving?.suspect(serverName, signal) }
                log.say("TLS with \(serverName) failed: \(failure)")


                sessionEnded()
            case .success(let front):


                guard let serving else {
                     
                     
                    log.say("TLS with \(serverName) finished after its configuration was replaced: closed")


                    front.close()
                    return sessionEnded()
                }
                front.onClosedWithoutAsking = { [weak serving] in serving?.suspect(serverName, .closedWithoutAsking) }
                 
                front.onAsked = { [weak serving] in serving?.pinning.asked(serverName) }
                let context = ModuleExchangeContext(scheme: "https", host: serverName, target: target)
                 
                let ended = { (drainWithin: TimeInterval?) in
                    guard let drainWithin else {
                        front.close()
                        return sessionEnded()
                    }
                     
                    front.closeAfterDraining(within: drainWithin, queue: queue) { sessionEnded() }
                }


                 
                if front.negotiatedProtocol == #"h2"# {
                     
                     
                     
                    serving.runHTTP2(front.plaintext, context: context, caFingerprint: fingerprint) { drains, brief in
                        ended(drains ? (brief ? min(grace, ModuleH2Limits.unaskedDrain) : grace) : nil)
                    }
                } else {
                     
                    serving.run(front.plaintext, buffered: Data(), clientEnded: false, context: context, caFingerprint: fingerprint) { drains, brief in
                        ended(drains ? (brief ? min(grace, ModuleH2Limits.unaskedDrain) : grace) : nil)
                    }
                }
            }
             
            table.onRemoved?()
        }
    }

     

     
     
     
     
    static let sessionCost: Int64 = 133 << 10
     
    static let waitRecheck: TimeInterval = 1
     
    static let forcedAtOnce = 4
     
     
     
    static let firstsAtOnce = 8

     
     
     
     
     
     
    static func goesInAllTheSame(waited: TimeInterval, longestWait: TimeInterval, waitRecheck: TimeInterval,
                                 forcedSinceRecheck: Int, handshaking: Int) -> Bool {
        guard waited >= longestWait, forcedSinceRecheck < forcedAtOnce else { return false }
        return forcedSinceRecheck > 0 || handshaking == 0 || waited >= longestWait + waitRecheck
    }

     
     
     
     
    static func roomForWaiting(left: Int64?, floor: Int64, handshaking: Int) -> Int64? {
        left.map { $0 - floor - Int64(handshaking) * sessionCost }
    }

     
     
     
     
     
    private func hold(_ client: ModuleStream, host: String, caFingerprint: String?, clientEnded: Bool, hasRequest: Bool = false,
                      ended: @escaping () -> Void, start: @escaping (ModuleStream) -> Void) {
        let rung = engine?.ladder?.rung ?? .normal
        guard rung >= .engineStopped || !sessions.waiting.isEmpty else { return start(client) }
        let held = ModuleHeldClient(client, queue: services.queue, hasRequest: caFingerprint == nil && hasRequest)
        let waiting = ModuleWaitingSession(host: host, caFingerprint: caFingerprint, since: ModuleEngine.monotonicNow(), client: held,
                                           go: start, ended: ended)
        sessions.waiting.append(waiting)
        if !clientEnded {
            held.onEnd = { [weak self, weak waiting] in
                guard let self, let waiting else { return }
                self.leftWhileWaiting(waiting)
            }
            held.watch()
        }
        admitWaiting()
    }

     
     
     
     
     
    func admitWaiting() {
        dispatchPrecondition(condition: .onQueue(services.queue))
        guard !sessions.admitting, !sessions.waiting.isEmpty else { return endWaitSpell() }
        sessions.admitting = true
        defer { sessions.admitting = false }
        var room: Int64?
        if let ladder = engine?.ladder, ladder.rung >= .engineStopped {
            let left = ladder.headroomNow()
             
            if ladder.rung >= .engineStopped {
                room = Self.roomForWaiting(left: left, floor: ladder.floor, handshaking: sessions.handshaking)
            }
        }
        while let next = sessions.waiting.first {
            if let left = room, left < Self.sessionCost {
                 
                 
                 
                 
                 
                 
                 
                 
                let waited = ModuleEngine.monotonicNow() - next.since
                if Self.goesInAllTheSame(waited: waited, longestWait: sessions.longestWait, waitRecheck: sessions.waitRecheck,
                                         forcedSinceRecheck: sessions.forcedSinceRecheck, handshaking: sessions.handshaking) {
                    sessions.forcedSinceRecheck += 1
                    let mib = { (bytes: Int64) in String(format: #"%.1f MiB"#, Double(bytes) / 1_048_576) }
                    services.log.say(String(format: #"a new session for %@ goes in after %.1f s with %@ left: memory did not come back"#,
                                            next.host, waited, mib(max(0, left + (engine?.ladder?.floor ?? 0)))))
                    admit(next)
                    continue
                }
                guard sessions.count == 0, sessions.handshaking == 0 else { break }
                let mib = { (bytes: Int64) in String(format: #"%.1f MiB"#, Double(bytes) / 1_048_576) }
                services.log.say(#"a new session for \#(next.host) goes in with \#(mib(max(0, left + (engine?.ladder?.floor ?? 0)))) left: nothing else is being worked on to wait for"#)
                admit(next)
                break
            }
            room = room.map { $0 - Self.sessionCost }
            admit(next)
        }
         
         
         
         
         
         
        let now = ModuleEngine.monotonicNow()
        if now - sessions.firstsWindowStart >= sessions.waitRecheck {
            sessions.firstsWindowStart = now
            sessions.firstsSinceRecheck = 0
        }
        for session in sessions.waiting where !sessions.isLive(session.host) {
            guard sessions.firstsSinceRecheck < Self.firstsAtOnce else {
                if !session.firstHeldBack {
                    session.firstHeldBack = true
                    services.log.say("a new session for \(session.host) waits: \(Self.firstsAtOnce) first sessions for their hosts went in this second")
                }
                continue
            }
            sessions.firstsSinceRecheck += 1
            if session.held {
                 
                 
                services.log.say(String(format: #"a new session for %@ goes in after %.1f s: now the first for its host"#,
                                        session.host, now - session.since))
            } else {
                services.metrics.update { $0.mitmSessionsFirstForHostTotal += 1 }
                services.log.say("a new session for \(session.host) goes in at once: the first for its host while memory is short")
            }
            admit(session)
        }
        guard !sessions.waiting.isEmpty else { return endWaitSpell() }
        for session in sessions.waiting where !session.held {
            session.held = true
            if sessions.spell == nil {
                sessions.spell = (0, 0)
                let mib = { (bytes: Int64?) in bytes.map { String(format: #"%.1f MiB"#, Double($0) / 1_048_576) } ?? #"unknown"# }
                services.log.say(#"memory is short: new decrypted sessions wait for room (\#(mib(room.map { $0 + (engine?.ladder?.floor ?? 0) })) left, \#(sessions.count) sessions open)"#)
            }
        }
        scheduleRecheck()
    }

    func admitWaitingSoon() {
        guard !sessions.waiting.isEmpty else { return }
        services.queue.async { [weak engine] in (engine?.interceptor as? ModuleInterceptor)?.admitWaiting() }
    }

    private func scheduleRecheck() {
        guard !sessions.recheckScheduled else { return }
        sessions.recheckScheduled = true
        let table = sessions
        services.queue.asyncAfter(deadline: .now() + table.waitRecheck) { [weak engine] in
            table.recheckScheduled = false
            table.forcedSinceRecheck = 0
            (engine?.interceptor as? ModuleInterceptor)?.admitWaiting()
        }
    }

    private func admit(_ session: ModuleWaitingSession) {
        sessions.waiting.removeAll { $0 === session }
        if session.held { countWait(session) }
        session.start()
    }

     
    @discardableResult
    private func countWait(_ session: ModuleWaitingSession) -> Int {
        let waited = Int(((ModuleEngine.monotonicNow() - session.since) * 1_000).rounded())
        services.metrics.update {
            $0.mitmSessionsWaitedTotal += 1
            $0.mitmSessionWaitMsPeak = max($0.mitmSessionWaitMsPeak, waited)
        }
        if let current = sessions.spell { sessions.spell = (current.count + 1, max(current.longest, waited)) }
        return waited
    }

     
    private func leftWhileWaiting(_ session: ModuleWaitingSession) {
        guard sessions.waiting.contains(where: { $0 === session }) else { return }
        sessions.waiting.removeAll { $0 === session }
        let waited = countWait(session)
        services.metrics.update { $0.mitmSessionsWaitEndedTotal += 1 }
        services.metrics.noteSession(.endedWhileWaiting, host: session.host, waitedMs: waited, at: services.now())
        services.log.say(String(format: #"a new session for %@ waited %.1f s for memory and its app left first"#,
                                session.host, Double(waited) / 1_000))
        session.end()
        if sessions.waiting.isEmpty { endWaitSpell() }
    }

    private func endWaitSpell() {
        guard sessions.waiting.isEmpty else { return }
        sessions.forcedSinceRecheck = 0
        guard let ended = sessions.spell else { return }
        sessions.spell = nil
        services.log.say(#"new decrypted sessions no longer wait for memory: \#(ended.count) waited, the longest \#(ended.longest) ms"#)
    }

     
     
    private func run(_ client: ModuleStream, buffered: Data, clientEnded: Bool, context: ModuleExchangeContext, caFingerprint: String?,
                     onEnd: @escaping (_ drains: Bool, _ brief: Bool) -> Void) {
        var key: ObjectIdentifier?
        weak var made: ModuleExchange?
         
        let exchange = ModuleExchange(client: client, buffered: buffered, clientEnded: clientEnded, context: context,
                                       services: services, newest: { [weak sessions] in sessions?.services }) { [sessions] in
            if let key { sessions.remove(key) }
            onEnd(made?.endedOnLastAnswer ?? false, made?.closedForMemory == true)
        }
        made = exchange
        key = ObjectIdentifier(exchange)


        sessions.add(exchange, caFingerprint: caFingerprint)
        exchange.start()
         
         
         
        let rung = engine?.ladder?.rung ?? .normal
        if rung > .normal { exchange.shed(for: rung) }
    }

     
     
    private func runHTTP2(_ client: ModuleStream, context: ModuleExchangeContext, caFingerprint: String?,
                          onEnd: @escaping (_ drains: Bool, _ brief: Bool) -> Void) {
        var key: ObjectIdentifier?
        weak var made: ModuleH2Session?
        let session = ModuleH2Session(client: client, context: context, services: services, limits: services.http2AppLimits,
                                      newest: { [weak sessions] in sessions?.services }) { [sessions] drains in
             
            let brief = made?.idledOutUnasked == true || made?.closedForMemory == true
            if let key { sessions.remove(key) }
            onEnd(drains, brief)
        }
        key = ObjectIdentifier(session)
        made = session


        sessions.add(session, caFingerprint: caFingerprint)
        session.start()
        let rung = engine?.ladder?.rung ?? .normal
        if rung > .normal { session.shed(for: rung) }
    }

     
     
     
     
    func noteOwnAuthorityRefused(_ host: String) {
        dispatchPrecondition(condition: .onQueue(services.queue))
        let now = services.now()
        if ownLoop[host] == nil, ownLoop.count >= Self.maximumOwnLoopHosts {
            ownLoop = ownLoop.filter { now.timeIntervalSince($0.value) < Self.ownLoopWindow }
            if ownLoop.count >= Self.maximumOwnLoopHosts, let oldest = ownLoop.min(by: { $0.value < $1.value })?.key {
                ownLoop[oldest] = nil
            }
        }
        ownLoop[host] = now
    }

     
     
    private func suspect(_ host: String, _ signal: ModulePinningSignal) {
        if let at = ownLoop[host], services.now().timeIntervalSince(at) < Self.ownLoopWindow {
            services.log.say("TLS with \(host) ended by this engine's own upstream, which refused its certificate: a route back into modules, not an app that pins")
            return
        }
        if pinning.suspect(host, signal, metrics: services.metrics, log: services.log) { engine?.passedThroughHosts.insert(host) }
        onPinning(pinning.hosts)
    }
}

 
 
struct ModuleEngineStorage {
    let leaves: URL?
    let bodies: URL?

     
    static var tunnel: ModuleEngineStorage {
        ModuleEngineStorage(leaves: ModuleLeafStore.defaultDirectory(),
                             bodies: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                                 .appendingPathComponent("adblock-bodies", isDirectory: true))
    }
}

 
enum ModuleEngineAssembly {
     
     
     
     
     
     
     
     
     
     
     
    static func configure(_ engine: ModuleEngine, _ inputs: ModuleEngineInputs, _ reporter: ModuleEngineReporter,
                          locations: ModuleEngineLocations, scripts: ModuleScriptRunning,
                          thresholds: ModuleLadderThresholds? = nil, ladderSeams: ModuleLadderSeams = .system,
                          storage: ModuleEngineStorage = .tunnel, trust: ModuleServerTrust = .system) {
        dispatchPrecondition(condition: .onQueue(engine.queue))
        let entry = inputs.entry
        let previous = engine.interceptor as? ModuleInterceptor
        if previous == nil { sweepBodies(storage.bodies) }
         
        let program = ModuleRewriteProgram(published: inputs.modules, leavingOut: previous?.services.program.leftOutDuringRun ?? [:],
                                    grownTooLarge: previous?.services.program.grewTooLargeDuringRun ?? [],
                                    scriptFile: { id, sha in locations.script(id, sha256: sha) },
                                    moduleFile: { id, sha in locations.moduleFile(id, sha256: sha) },
                                    room: inputs.room)
        let (leaves, fingerprint, problem) = certificate(engine, entry, previous: previous, locations: locations, storage: storage)
        settleCertificate(engine, reporter, decrypts: entry.assignment.decryptsTLS, fingerprint: fingerprint, problem: problem)

        let connector: ModuleUpstreamConnector
        if let fingerprint {
            connector = ModuleUpstreamConnector(engine: engine, ownCAFingerprint: fingerprint, trust: trust)
        } else {
             
             
            connector = ModuleUpstreamConnector(queue: engine.queue, reinject: { [weak engine] authority, outbound, completion in
                guard let engine else { return completion(.failure(.unreachable("the engine stopped"))) }
                engine.reinject(authority, outbound: outbound, completion)
            }, trust: trust, loopCount: ModuleUpstreamConnector.LoopCount(opened: { [weak engine] in engine?.upstreamOpened($0) },
                                                                           closed: { [weak engine] in engine?.upstreamClosed($0) }))
        }
        let allowance: ModuleAllowance
        if let kept = engine.ladder {
             
            allowance = kept
        } else if let thresholds {
             
            var saidNoHeadroom = false
            let ladder = ModuleMemoryLadder(thresholds: thresholds, startingAt: reporter.report.rung, takenBy: reporter.report.rungCause,
                                             probe: ladderSeams.probe, now: ladderSeams.now,
                                             onChange: react(engine: engine, reporter: reporter, scripts: scripts),
                                             onReading: { [weak reporter, weak engine] reading in
                                                 reporter?.note {
                                                     $0.footprintBytes = reading.footprint
                                                     $0.headroomBytes = reading.headroom
                                                 }
                                                  
                                                 if reading.headroom == nil, !thresholds.relievesOnCriticalOnly, !saidNoHeadroom {
                                                     saidNoHeadroom = true
                                                     engine?.log.say("the system gives no memory headroom figure: the footprint is measured against \(thresholds.assumedLimit.map { "\($0 >> 20) MiB" } ?? "nothing")")
                                                 }
                                             },
                                             onLower: relax(engine: engine, reporter: reporter),
                                             onRelieve: { [weak engine] relief in
                                                  
                                                 let mib = { (bytes: Int64?) in bytes.map { String(format: #"%.1f MiB"#, Double($0) / 1_048_576) } ?? #"unknown"# }
                                                 switch relief {
                                                 case .tight(let reading):
                                                     engine?.log.say(#"memory: headroom \#(mib(reading.headroom)), footprint \#(mib(reading.footprint)), under \#(mib(thresholds.relief)): idle scripts and cached regexes are let go"#)
                                                 case .critical(let reading):
                                                     engine?.log.say(#"memory: the system's memory pressure is critical, footprint \#(mib(reading.footprint)): idle scripts and cached regexes are let go"#)
                                                 case .beforeSkip:
                                                     break
                                                 }
                                                 relieve(engine: engine, scripts: scripts)
                                             })
             
            ladder.onShort = { [weak engine] reading in
                reclaim(engine: engine, why: "rung 3", headroom: reading.headroom ?? thresholds.assumedLimit.map { $0 - reading.footprint })
            }
            if let make = ladderSeams.pressureSource { ladder.watchPressure(on: engine.queue, source: make) }
             
            ladder.recheck = { [queue = engine.queue] seconds, work in
                let item = DispatchWorkItem(block: work)
                queue.asyncAfter(deadline: .now() + seconds, execute: item)
                return { item.cancel() }
            }
            engine.ladder = ladder
            allowance = ladder
        } else {
            allowance = ModuleFullAllowance()
        }
        var services = ModuleExchangeServices(
            queue: engine.queue, program: program,
            budget: previous?.services.budget ?? ModuleBodyBudget(limits: .current, metrics: engine.metrics, spillDirectory: storage.bodies,
                                                                  relieve: { [weak engine] in relieve(engine: engine, scripts: scripts) },
                                                                   
                                                                  reclaim: { [weak engine] in reclaim(engine: engine, why: "bodies wait", headroom: nil) },
                                                                   
                                                                  scriptsWarm: { [weak scripts] in scripts.map { !$0.isAvailable || $0.hasVirtualMachine } ?? false },
                                                                   
                                                                  scriptsStarted: { [weak scripts] in scripts?.hasStartedAVirtualMachine ?? false },
                                                                   
                                                                  scriptsRanALargeBody: { [weak scripts] in
                                                                      scripts.map { !$0.isAvailable || $0.hasRunALargeBody } ?? true
                                                                  },
                                                                   
                                                                  later: { [weak engine] delay, work in
                                                                      engine?.queue.asyncAfter(deadline: .now() + delay, execute: work)
                                                                  },
                                                                  say: { [weak engine] in engine?.log.say($0) }),
            allowance: allowance, scripts: scripts, upstreams: connector, metrics: engine.metrics, log: engine.log,
            rejects: previous?.services.rejects ?? ModuleRejectUpgradeBox(), now: reporter.now,
            headTimeout: engine.headTimeout, finalSendTimeout: engine.finalSendTimeout)
        if let carried = previous?.services.http2Buffers { services.http2Buffers = carried }
         
         
         
        scripts.attach(ModuleScriptSink(queue: engine.queue, metrics: engine.metrics, upstreams: connector) { [weak engine, weak ladder = allowance as? ModuleMemoryLadder] reason in
            engine?.log.say("scripts cannot run: \(reason)")
            ladder?.scriptsUnavailable()
        })
        let interceptor = ModuleInterceptor(
            engine: engine, leaves: leaves, services: services,
            pinning: previous?.pinning ?? ModulePinningMonitor(now: reporter.now, carrying: reporter.report.pinnedHosts),
            sessions: previous?.sessions, revision: entry.revision,
            onPinning: { hosts in reporter.record { $0.pinnedHosts = hosts } },
            onIdentityFailure: { [weak engine] reason in
                 
                 
                engine?.log.say("the certificate cannot make identities on this system (\(reason)); every listed site is relayed untouched")
                reporter.record {
                    if $0.state == .running { $0.state = .passThrough }
                    $0.failure = .certificateUnreadable(reason: "identity: \(reason)")
                    if let fingerprint { $0.identityFailedAt[fingerprint] = reporter.now() }
                }
            },
            onIdentityWorked: fingerprint.map { fingerprint in {
                 
                guard reporter.report.identityFailedAt[fingerprint] != nil || reporter.report.identityRetriedAt[fingerprint] != nil else { return }
                reporter.record { $0.noteIdentityWorked(for: fingerprint) }
            } })
        connector.onOwnAuthority = { [weak interceptor] host in interceptor?.noteOwnAuthorityRefused(host) }
        engine.interceptor = interceptor
        interceptor.sessions.adoptNewest()

        let rewrites = program.rewriteMetrics
        let scriptsGate = program.scriptMetrics
        engine.metrics.update {
            $0.rewriteRules = rewrites.rules
            $0.rewritePatternBytes = rewrites.patternBytes
            $0.rewriteCompileFailed = rewrites.compileFailed
            $0.rewriteGateLiterals = rewrites.gateLiterals
            $0.rewriteGateBytes = rewrites.gateBytes
            $0.rewriteUngated = rewrites.ungated
            $0.rewriteUnsupported = program.unsupported.count
            $0.scriptRules = scriptsGate.rules
            $0.scriptGateLiterals = scriptsGate.gateLiterals
            $0.scriptUngated = scriptsGate.ungated
             
             
             

             
            let handed = program.takeNewStops()
            $0.rulesLeftOutThisRun = handed?.leftOutThisRun ?? 0
            $0.rulesLeftOutTooLargeThisRun = handed?.leftOutTooLarge ?? 0
        }
        engine.log.say("rules ready: \(rewrites.rules) rewrites (\(rewrites.ungated) ungated, \(rewrites.gateLiterals) literals, \(rewrites.compileFailed) that do not compile, \(program.unsupported.count) not run), \(scriptsGate.rules) scripts, from \(inputs.modules.count) of \(entry.assignment.modules.count) modules")
         
         
        let room = inputs.room.map { String(format: "%.2f MiB", Double($0) / 1_048_576) } ?? "no bound"
        let taken = String(format: "%.2f MiB", Double(program.roomTaken) / 1_048_576)
        let forMemoryReasons: Set<String> = [ModuleGatedMatcher.overBudgetReason, ModuleRewriteProgram.jqOverBudgetReason,
                                             ModuleRewriteProgram.carriedForMemoryReason]
        let forMemory = rewrites.overBudget + scriptsGate.overBudget > 0
            ? program.leftOut.filter { forMemoryReasons.contains($0.reason) } : []
        let grouped = Dictionary(grouping: forMemory, by: \.origin.moduleName)
        if forMemory.isEmpty {
            engine.log.say("compiled as built: \(taken) of \(room)")
        } else {
            let byModule = grouped.map { "\($0.key) \($0.value.count)" }.sorted()
            engine.log.say("compiled as built: \(taken) of \(room); left out for memory: \(byModule.joined(separator: ", ")) -- memory came down to \(ModuleEngineBudget.compileBackstop >> 20) MiB left; they are compiled once more is left")
        }
         
        engine.metrics.keepLeftUncompiledForMemory(grouped.map { (module: $0.key, count: $0.value.count, why: $0.value.last?.reason ?? "") },
                                                    at: Date())
    }

     
     
    private static func certificate(_ engine: ModuleEngine, _ entry: ModuleEnginePlan.Entry, previous: ModuleInterceptor?,
                                    locations: ModuleEngineLocations, storage: ModuleEngineStorage)
        -> (leaves: ModuleLeafStore?, fingerprint: String?, problem: String?) {
        guard entry.assignment.decryptsTLS else { return (nil, nil, nil) }
        let material: ModuleCAMaterial
        switch ModuleCAFiles.status(locations) {
        case .ready(let ready, _): material = ready
        case .absent: return (nil, nil, "no certificate has been made")
        case .needsRegeneration(let why), .unavailable(let why): return (nil, nil, why)
        }
        let fingerprint = ModuleCertificateFingerprint.sha256(material.certificateDER)
        if let published = entry.assignment.caFingerprintSHA256, published.lowercased() != fingerprint {
            return (nil, nil, "the certificate is not the one this configuration was published with")
        }
        if let kept = previous?.leaves, kept.caFingerprint == fingerprint, kept.directory == storage.leaves {
            return (kept, fingerprint, nil)
        }
        guard let directory = storage.leaves else { return (nil, nil, "the tunnel has no directory for its certificates") }
         
         
         
         
        if case let (closed, ended)? = previous?.sessions.closeDecrypted(notOf: fingerprint), closed + ended > 0 {
            engine.log.say("the certificate changed: \(closed) decrypted session\(closed == 1 ? "" : "s") of the one before closed, \(ended) waiting for memory ended")
        }
        let store: ModuleLeafStore
        do {
            store = try ModuleLeafStore(directory: directory, ca: material, caFingerprint: fingerprint,
                                         log: { [weak engine] line in engine?.log.say(line) })
        } catch {
            return (nil, nil, "\(error)")
        }
        if case .failed(let why) = store.sweepOtherCAs() {
            engine.log.say("the certificates another CA left could not all be removed: \(why)")
        }
        return (store, fingerprint, nil)
    }

     
     
     
     
     
    static func checkCertificate(_ engine: ModuleEngine, _ entry: ModuleEnginePlan.Entry, _ reporter: ModuleEngineReporter,
                                 locations: ModuleEngineLocations, storage: ModuleEngineStorage = .tunnel) {
        dispatchPrecondition(condition: .onQueue(engine.queue))
        guard entry.assignment.decryptsTLS else {
            return settleCertificate(engine, reporter, decrypts: false, fingerprint: nil, problem: nil)
        }
        var fingerprint: String?
        var problem: String?
        switch ModuleCAFiles.status(locations) {
        case .ready(let ready, _):
            let found = ModuleCertificateFingerprint.sha256(ready.certificateDER)
            if let published = entry.assignment.caFingerprintSHA256, published.lowercased() != found {
                problem = "the certificate is not the one this configuration was published with"
            } else if storage.leaves == nil {
                problem = "the tunnel has no directory for its certificates"
            } else {
                fingerprint = found
            }
        case .absent: problem = "no certificate has been made"
        case .needsRegeneration(let why), .unavailable(let why): problem = why
        }
        settleCertificate(engine, reporter, decrypts: true, fingerprint: fingerprint, problem: problem)
    }

     
     
     
    private static func settleCertificate(_ engine: ModuleEngine, _ reporter: ModuleEngineReporter, decrypts: Bool,
                                          fingerprint: String?, problem: String?) {
        let wasUnreadable: Bool
        if case .certificateUnreadable? = reporter.report.failure { wasUnreadable = true } else { wasUnreadable = false }
        engine.passThroughCauses.remove(.certificate)
        if let problem {
            engine.passThroughCauses.insert(.certificate)
            engine.log.say("the certificate cannot be used (\(problem)): every listed site is relayed untouched this run")
            reporter.record {
                if $0.state == .running { $0.state = .passThrough }
                $0.failure = .certificateUnreadable(reason: problem)
            }
            return
        }
        guard decrypts, let fingerprint else {
             
            engine.passThroughCauses.remove(.identity)
            if wasUnreadable { clearCertificateFailure(engine, reporter) }
            return
        }
         
        if engine.passThroughCauses.contains(.identity), reporter.report.identityFailedAt[fingerprint] == nil {
            engine.passThroughCauses.remove(.identity)
        }
        if !engine.passThroughCauses.contains(.identity), reporter.report.identityFailedAt[fingerprint] != nil {
            if reporter.report.identityRetriedAt[fingerprint] == nil {
                 
                reporter.record { _ = $0.beginIdentityRetry(for: fingerprint, at: reporter.now()) }
                engine.log.say("the certificate could not make identities in an earlier run; this start tries it once more")
            } else if reporter.report.identityDegradeHolds(for: fingerprint) {
                engine.passThroughCauses.insert(.identity)
                engine.log.say("the certificate could not make identities on this system after its retry; every listed site is relayed untouched")
                return
            }
        }
        if wasUnreadable, !engine.passThroughCauses.contains(.identity) { clearCertificateFailure(engine, reporter) }
    }

    private static func clearCertificateFailure(_ engine: ModuleEngine, _ reporter: ModuleEngineReporter) {
        reporter.record {
            $0.failure = nil
            if $0.state == .passThrough, !engine.passThroughOnly { $0.state = .running }
        }
    }

     
     
     
    private static func sweepBodies(_ directory: URL?) {
        guard let directory else { return }
        let manager = FileManager.default
        for name in (try? manager.contentsOfDirectory(atPath: directory.path)) ?? [] where name.hasSuffix(".body") {
            try? manager.removeItem(at: directory.appendingPathComponent(name))
        }
    }
}
#endif
