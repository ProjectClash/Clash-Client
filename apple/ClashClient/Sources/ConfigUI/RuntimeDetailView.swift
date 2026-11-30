import Clash
import ClashClientUI
import SwiftUI

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
enum RuntimeMemoryPresentation {
    struct Row: Equatable {
        let title: String
        let value: ClashDisplayText
    }

     
     
     
     
    static func headline(
        footprintBytes: Int64?,
        residentBytes: Int64,
        isLive: Bool = true
    ) -> Row {
        let bytes = (footprintBytes ?? -1) > 0 ? footprintBytes! : residentBytes
        return Row(
            title: "Memory used",
            value: .verbatim(isLive && bytes > 0 ? megabytes(Double(bytes)) : "—")
        )
    }

     
     
     
    static func details(
        footprintBytes: Int64?,
        goHeapBytes: UInt64?,
        residentBytes: Int64,
        isLive: Bool = true
    ) -> [Row] {
        guard isLive else { return [] }
        var rows: [Row] = []
         
         
        if let goHeapBytes, goHeapBytes > 0 {
            rows.append(Row(
                title: "Go heap",
                value: .verbatim(megabytes(Double(goHeapBytes)))
            ))
        }
        if (footprintBytes ?? -1) > 0, residentBytes > 0 {
            rows.append(Row(
                title: "Resident memory",
                value: .verbatim(megabytes(Double(residentBytes)))
            ))
        }
        return rows
    }

    private static func megabytes(_ bytes: Double) -> String {
        String(format: "%.1f MB", bytes / 1_048_576)
    }
}

 
 
 
enum RuntimePathPresentation {
    static let title: ClashDisplayText = .copy("Current network supports")

    static func supports(v4: Bool, v6: Bool) -> ClashDisplayText {
        switch (v4, v6) {
        case (true, true): return .copy("IPv4 and IPv6")
        case (true, false): return .copy("IPv4 only")
        case (false, true): return .copy("IPv6 only")
        case (false, false): return .copy("No network")
        }
    }
}

 
 
 
 
 
 
 
 
enum RuntimeModulesPresentation {
    struct Oversized: Equatable, Identifiable, Sendable {
        let module: String
        let count: Int
        let lastURL: String
        let lastBytes: Int64
        let lastAt: Date
        var id: String { module }
    }

     
     
    struct Ended: Equatable, Identifiable, Sendable {
        struct Host: Equatable, Identifiable, Sendable {
            let host: String
            let count: Int
            let longestMs: Int
            var id: String { host }
        }
        let module: String
        let hosts: [Host]
        var count: Int { hosts.reduce(0) { $0 + $1.count } }
        var id: String { module }
    }

    struct Facts: Equatable, Sendable {
         
        let waits: Int
        let longestWaitMs: Int
        let oversized: [Oversized]
        var ended: [Ended] = []
    }

     
     
     
     
    static func facts(_ report: ModuleEngineReport?, connected: Bool) -> Facts? {
        guard connected, let report, report.runStartedAt != nil else { return nil }
        let oversized = report.oversizedResponses.map {
            Oversized(module: $0.module, count: $0.count, lastURL: $0.lastURL, lastBytes: $0.lastBytes, lastAt: $0.lastAt)
        }
         
         
        var ended: [Ended] = []
        for entry in report.endedWhileWaiting {
            let host = Ended.Host(host: entry.host, count: entry.count, longestMs: entry.longestMs)
            if let index = ended.firstIndex(where: { $0.module == entry.module }) {
                ended[index] = Ended(module: entry.module, hosts: ended[index].hosts + [host])
            } else {
                ended.append(Ended(module: entry.module, hosts: [host]))
            }
        }
        let waits = report.counters.bodyMemoryWaitsTotal
        guard waits > 0 || !oversized.isEmpty || !ended.isEmpty else { return nil }
        return Facts(waits: waits, longestWaitMs: report.counters.bodyMemoryWaitMsPeak, oversized: oversized, ended: ended)
    }

     
    private static func secondsValue(ms: Int, locale: Locale) -> String {
        let tenths = max(1, (Double(ms) / 100).rounded())
        return (tenths / 10).formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

     
     
    static func waitsLine(_ facts: Facts, locale: Locale = .current) -> ClashDisplayText? {
        guard facts.waits > 0 else { return nil }
        let seconds = secondsValue(ms: facts.longestWaitMs, locale: locale)
        return facts.waits == 1
            ? .format("Memory was short: scripts queued once, for %@ s", [seconds])
            : .format("Memory was short: scripts queued %@ times, the longest %@ s",
                      [ClashCopy.count(facts.waits, locale: locale), seconds])
    }

     
    static func seconds(ms: Int, locale: Locale = .current) -> ClashDisplayText {
        .format("%@ s", [secondsValue(ms: ms, locale: locale)])
    }

     
    static func endedLine(_ item: Ended, locale: Locale = .current) -> ClashDisplayText {
        item.count == 1
            ? .format("“%@” had a request disconnect before it was processed", [item.module])
            : .format("“%@” had %@ requests disconnect before they were processed",
                      [item.module, ClashCopy.count(item.count, locale: locale)])
    }

     
    static func oversizedLine(_ item: Oversized, locale: Locale = .current) -> ClashDisplayText {
        item.count == 1
            ? .format("“%@” had a response too large to process this time", [item.module])
            : .format("“%@” had %@ responses too large to process this time",
                      [item.module, ClashCopy.count(item.count, locale: locale)])
    }
}

 
 
 
 
struct RuntimeModulesSection: View {
    let facts: RuntimeModulesPresentation.Facts
    @Environment(\.locale) private var locale

    var body: some View {
        Section("Modules") {
            if let line = RuntimeModulesPresentation.waitsLine(facts, locale: locale) {
                Label { Text(clash: line) } icon: { Image(systemName: ClashSymbol.memorychip.name).accessibilityHidden(true) }
                    .font(.subheadline)
            }
            ForEach(facts.oversized) { item in
                ClashRoutedViewLink {
                    RuntimeOversizedResponsePage(item: item)
                } label: {
                    moduleRow(RuntimeModulesPresentation.oversizedLine(item, locale: locale))
                }
            }
            ForEach(facts.ended) { item in
                ClashRoutedViewLink {
                    RuntimeEndedWhileWaitingPage(item: item)
                } label: {
                    moduleRow(RuntimeModulesPresentation.endedLine(item, locale: locale))
                }
            }
        }
        .accessibilityIdentifier("runtime.modules")
    }

     
     
    private func moduleRow(_ line: ClashDisplayText) -> some View {
        Label { Text(clash: line) } icon: { Image(systemName: ClashSymbol.shieldLefthalfFilled.name).accessibilityHidden(true) }
            .font(.subheadline)
    }
}

 
 
struct RuntimeEndedWhileWaitingPage: View {
    let item: RuntimeModulesPresentation.Ended
    @Environment(\.locale) private var locale

    var body: some View {
        Form {
            Section {
                Text(clash: RuntimeModulesPresentation.endedLine(item, locale: locale))
            }
            ForEach(item.hosts) { host in
                Section {
                    RuntimeMetricRow(title: "Domain", value: .verbatim(host.host), symbol: .globe)
                    RuntimeMetricRow(title: "Requests", value: .verbatim(ClashCopy.count(host.count, locale: locale)),
                                     symbol: .number)
                    RuntimeMetricRow(title: "Longest wait", value: RuntimeModulesPresentation.seconds(ms: host.longestMs, locale: locale),
                                     symbol: .clock)
                }
            }
        }
        .clashPageTitle(.verbatim(item.module), watchAs: "runtime-ended-while-waiting")
    }
}

 
 
struct RuntimeOversizedResponsePage: View {
    let item: RuntimeModulesPresentation.Oversized
    @Environment(\.locale) private var locale

    var body: some View {
        Form {
            Section {
                Text(clash: RuntimeModulesPresentation.oversizedLine(item, locale: locale))
            }
            Section {
                VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                    Text("URL")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(verbatim: item.lastURL)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                RuntimeMetricRow(title: "Response size", value: .verbatim(ByteCountFormatter.string(item.lastBytes)),
                                 symbol: .memorychip)
                RuntimeMetricRow(title: "Time", value: .verbatim(item.lastAt.formatted(Date.FormatStyle(date: .abbreviated, time: .standard).locale(locale))),
                                 symbol: .clock)
            }
        }
        .clashPageTitle(.verbatim(item.module), watchAs: "runtime-oversized-response")
    }
}

 
 
 
struct RuntimeDetailView: View {
    @ObservedObject var command: ClashCommandClient
    @ObservedObject private var appCrashReport = AppGoCrashReportStore.shared
     
     
    @State private var memoryBytes: Int64
    let usesRegularDetailLayout: Bool
     
    var restart: (() -> Void)?

    init(command: ClashCommandClient, usesRegularDetailLayout: Bool, restart: (() -> Void)? = nil) {
        self.command = command
        self.usesRegularDetailLayout = usesRegularDetailLayout
        self.restart = restart
        _memoryBytes = State(initialValue: command.memoryBytes)
    }

    @State private var asksAboutRestart = false
    @State private var crashReportToShare: String?
     
     
    @State private var moduleFacts: RuntimeModulesPresentation.Facts?

    private func memoryRow(_ row: RuntimeMemoryPresentation.Row) -> some View {
        RuntimeMetricRow(
            title: .copy(row.title),
            value: row.value,
            symbol: .memorychip)
    }

    var body: some View {
         
         
        content.onReceive(command.$memoryBytes) { bytes in
            if bytes != memoryBytes { memoryBytes = bytes }
        }
        .task { await readModulesWhileOpen() }
    }

     
     
    private func readModulesWhileOpen() async {
        while !Task.isCancelled {
            let connected = command.isConnected
            let facts = await Task.detached(priority: .utility) { () -> RuntimeModulesPresentation.Facts? in
                guard let container = ModulePageModel.productionContainer() else { return nil }
                return RuntimeModulesPresentation.facts(ModuleEngineReport.load(ModuleEngineLocations(container: container)),
                                                        connected: connected)
            }.value
            if facts != moduleFacts { moduleFacts = facts }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
    }

    private var content: some View {
        Form {
            Section {
                RuntimeMetricRow(
                    title: "Version",
                    value: .verbatim(
                        command.runtimeDiagnostics?.lowMemoryBuild == true
                        ? "\(ClashVersion()) · low-memory"
                        : ClashVersion()
                    ),
                    symbol: .cpu)
                memoryRow(RuntimeMemoryPresentation.headline(
                    footprintBytes: command.runtimeDiagnostics?
                        .extensionMemoryFootprintBytes,
                    residentBytes: memoryBytes,
                    isLive: command.isConnected
                ))
                let details = RuntimeMemoryPresentation.details(
                    footprintBytes: command.runtimeDiagnostics?
                        .extensionMemoryFootprintBytes,
                    goHeapBytes: command.runtimeDiagnostics?.goHeapInuseBytes,
                    residentBytes: memoryBytes,
                    isLive: command.isConnected
                )
                if !details.isEmpty {
                    DisclosureGroup {
                        ForEach(details, id: \.title) { row in
                            memoryRow(row)
                        }
                    } label: {
                        Text(clash: .copy("Technical details"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                     
                     
                     
                     
                    .clashRowDisclosure()
                    .accessibilityIdentifier("runtime.memory.details")
                }

                if let restart,
                   CoreRestartPolicy.isOffered(isConnected: command.isConnected) {
                    Button(role: .destructive) {
                        asksAboutRestart = true
                    } label: {
                        Label("Restart Core", systemImage: ClashSymbol.arrowClockwise.rawValue)
                    }
                    .accessibilityIdentifier("runtime.restart")
                    .confirmationDialog(
                        "Restart Core?",
                        isPresented: $asksAboutRestart,
                        titleVisibility: .visible
                    ) {
                        Button("Restart", role: .destructive, action: restart)
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text(clash: .copy(CoreRestartPolicy.confirmation))
                    }
                }
            } header: {
                Text(clash: .copy("Connection"))
            }

            if let d = command.runtimeDiagnostics {
                Section("Diagnostics") {
                    RuntimeMetricRow(
                        title: "Started",
                        value: .verbatim(
                            Date(timeIntervalSince1970: TimeInterval(d.startTimeUnix))
                            .formatted(date: .abbreviated, time: .standard)
                        ),
                        symbol: .clock)
                    RuntimeMetricRow(title: "Goroutines", value: .verbatim(String(d.goroutines)),
                                     symbol: .point3FilledConnectedTrianglepathDotted)
                    RuntimeMetricRow(
                        title: "In / Out / Connections",
                        value: .verbatim("\(d.inboundCount) / \(d.outboundCount) / \(d.connectionCount)"),
                        symbol: .arrowLeftArrowRight)
                    RuntimeMetricRow(
                        title: "Apple routes v4 / v6",
                        value: .verbatim("\(d.appleIPv4IncludedRouteCount) / \(d.appleIPv6IncludedRouteCount)"),
                        symbol: .arrowTriangleBranch)
                    RuntimeMetricRow(
                        title: RuntimePathPresentation.title,
                        value: RuntimePathPresentation.supports(v4: d.physicalPathSupportsIPv4, v6: d.physicalPathSupportsIPv6),
                        symbol: .network)
                    RuntimeMetricRow(
                        title: "NAT64 applied / failed",
                        value: .verbatim("\(d.nat64SynthesisApplied) / \(d.nat64SynthesisFailures)"),
                        symbol: .arrowTriangleSwap)
                    if d.extensionLogBatchesDropped > 0 {
                        RuntimeMetricRow(
                            title: "Log batches dropped",
                            value: .verbatim(String(d.extensionLogBatchesDropped)),
                            symbol: .exclamationmarkTriangle)
                    }
                }
            } else {
                Section {
                    ClashStatusMessage(
                        text: .copy("Connect Clash to read core diagnostics."),
                        kind: .information
                    )
                }
            }

            if let report = command.previousGoCrashReport {
                Section("Previous run ended unexpectedly") {
                    VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                        ClashStatusMessage(
                            text: "The core stopped on an internal error during its last run.",
                            kind: .error
                        )
                         
                         
                         
                        if #available(iOS 16.0, *) {
                            ShareLink(item: report) {
                                Label(
                                    "Export Technical Details",
                                    systemImage: ClashSymbol.squareAndArrowUp.name
                                )
                            }
                            .accessibilityIdentifier("runtime.crash-report.export")
                        } else {
                            Button {
                                crashReportToShare = report
                            } label: {
                                Label(
                                    "Export Technical Details",
                                    systemImage: ClashSymbol.squareAndArrowUp.name
                                )
                            }
                            .accessibilityIdentifier("runtime.crash-report.export")
                        }
                    }
                }
            }

             
             
            if let report = appCrashReport.content {
                Section("The App's last run") {
                    VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                        ClashStatusMessage(
                            text: report.appQuit
                                ? .copy("The App quit on an internal core error last time.")
                                : .format("The App caught %@ internal core errors and kept running.",
                                          [String(report.recoveredPanics)]),
                            kind: report.appQuit ? .error : .warning
                        )
                        if #available(iOS 16.0, *) {
                            ShareLink(item: report.text) {
                                Label("Export Technical Details", systemImage: ClashSymbol.squareAndArrowUp.name)
                            }
                            .accessibilityIdentifier("runtime.app-crash-report.export")
                        } else {
                            Button {
                                crashReportToShare = report.text
                            } label: {
                                Label("Export Technical Details", systemImage: ClashSymbol.squareAndArrowUp.name)
                            }
                            .accessibilityIdentifier("runtime.app-crash-report.export")
                        }
                    }
                }
            }

             
             
             
             
            if let diagnostics = command.runtimeDiagnostics,
               let triggers = diagnostics.memoryThresholdTriggerCount {
                let predicted = diagnostics.memoryThresholdPredictedCount ?? 0
                let shed = diagnostics.memoryThresholdShedCount ?? 0
                Section("Memory pressure") {
                    if triggers == 0, predicted == 0, shed == 0 {
                        RuntimeMetricRow(
                            title: "Pressure",
                            value: "None recorded",
                            symbol: .memorychip)
                    } else {
                        RuntimeMetricRow(
                            title: "State",
                            value: .verbatim(diagnostics.memoryThresholdState ?? "—"),
                            symbol: .memorychip)
                        RuntimeMetricRow(
                            title: "Triggers",
                            value: .verbatim("\(triggers)"),
                            symbol: .memorychip)
                        RuntimeMetricRow(
                            title: "Predicted",
                            value: .verbatim("\(predicted)"),
                            symbol: .memorychip)
                        RuntimeMetricRow(
                            title: "Connections shed",
                            value: .verbatim(
                                diagnostics.memoryThresholdShedEnabled == true
                                ? "\(shed)"
                                : "Reporting only"
                            ),
                            symbol: .memorychip)
                    }
                }
            }

             
            if command.isConnected, let moduleFacts {
                RuntimeModulesSection(facts: moduleFacts)
            }

            if let evidence = command.previousOOMEvidence {
                Section("Previous memory pressure") {
                    VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                        ClashStatusMessage(text: .copy(evidence.interpretation), kind: .warning)
                        Text(Date(timeIntervalSince1970: TimeInterval(evidence.recordedAtUnix))
                            .formatted(date: .abbreviated, time: .standard))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
         
         
         
#if !os(macOS)
        .sheet(isPresented: Binding(
            get: { crashReportToShare != nil },
            set: { if !$0 { crashReportToShare = nil } }
        )) {
            Group {
                if let crashReportToShare {
                    LogShareSheet(activityItems: [crashReportToShare])
                }
            }
            .clashModalPresentation(.page)
        }
#endif
        .clashPageTitle("Core Runtime")
    }
}
