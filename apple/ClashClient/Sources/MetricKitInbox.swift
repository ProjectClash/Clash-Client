import ClashClientUI
import CryptoKit
import Foundation
import MetricKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum MetricKitReportKind: String, Codable, Equatable {
    case metric
    case diagnostic

    var title: String {
        switch self {
        case .metric: return "Daily Metrics"
        case .diagnostic: return "Diagnostic Report"
        }
    }
}

struct MetricKitIncomingReport {
    let kind: MetricKitReportKind
    let receivedAt: Date
    let periodStart: Date
    let periodEnd: Date
    let categoryCounts: [String: Int]
    let payload: Data
}

struct MetricKitReport: Equatable, Identifiable {
    var id: String
    var kind: MetricKitReportKind
    var receivedAt: Date
    var periodStart: Date
    var periodEnd: Date
    var categoryCounts: [String: Int]
    var byteCount: Int64
    var fileName: String

     
    var categorySummary: String {
        categorySummary(locale: Locale(identifier: "en"))
    }

     
     
     
     
    func categorySummary(locale: Locale) -> String {
        let values = categoryCounts
            .filter { $0.value > 0 }
            .sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
            .map { entry -> String in
                let number = ClashCopy.count(entry.value, locale: locale)
                guard let row = Self.categoryRow(entry.key) else { return entry.key + " " + number }
                return ClashCopy.format(row, locale: locale, number)
            }
        return values.isEmpty ? ClashCopy.string("System summary", locale: locale) : values.joined(separator: " · ")
    }

     
    private static func categoryRow(_ category: String) -> String? {
        switch category {
        case "Crash": return "Crash %@"
        case "Hang": return "Hang %@"
        case "CPU": return "CPU %@"
        case "Disk": return "Disk %@"
        case "Memory": return "Memory %@"
        case "Exits": return "Exits %@"
        case "Tunnel": return "Tunnel %@"
        case "Responsiveness": return "Responsiveness %@"
        case "Energy": return "Energy %@"
        default: return nil
        }
    }
}

struct MetricKitInboxStore {
    enum StoreError: LocalizedError {
        case unavailable
        case invalidReport

        var errorDescription: String? {
            switch self {
            case .unavailable: return "Can’t read the reports right now."
            case .invalidReport: return "This report is gone."
            }
        }
    }

    private static let fileSuffix = ".clash-metrickit.json"
    private static let schemaVersion = 1
    private static let maximumPayloadBytes = 2 * 1_024 * 1_024
     
     
     
     
     
     
     
    private static let maximumPayloadDepth = 512

    let directory: URL
    let maximumReportCount: Int
    let maximumTotalBytes: Int64
    private let fileManager: FileManager

    init(
        directory: URL,
        maximumReportCount: Int = 30,
        maximumTotalBytes: Int64 = 8 * 1_024 * 1_024,
        fileManager: FileManager = .default
    ) {
        self.directory = directory
        self.maximumReportCount = max(1, maximumReportCount)
        self.maximumTotalBytes = max(1, maximumTotalBytes)
        self.fileManager = fileManager
    }

     
     
     
     
     
    static func live(
        containerURL: URL? = ClashAppIdentifiers.appGroupContainer,
        fileManager: FileManager = .default
    ) -> MetricKitInboxStore? {
        guard let container = containerURL else { return nil }
        return MetricKitInboxStore(
            directory: container.appendingPathComponent(
                "diagnostics/metrickit",
                isDirectory: true
            ),
            fileManager: fileManager
        )
    }

    @discardableResult
    func ingest(_ incoming: MetricKitIncomingReport) throws -> MetricKitReport {
        try prepareDirectory()
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
        var stored: Data
        let depth = ConfigTransforms.jsonNestingDepth(
            String(decoding: incoming.payload, as: UTF8.self)
        )
        if depth > Self.maximumPayloadDepth {
            stored = try JSONSerialization.data(
                withJSONObject: [
                    "omitted": "This report is too large, so it wasn’t kept.",
                    "nestingDepth": depth,
                    "payloadByteCount": incoming.payload.count,
                ],
                options: [.prettyPrinted, .sortedKeys]
            )
        } else {
            stored = incoming.payload
        }
        if stored.count > Self.maximumPayloadBytes {
            stored = try JSONSerialization.data(
                withJSONObject: [
                    "omitted": "This report is too large, so it wasn’t kept.",
                    "payloadByteCount": stored.count,
                ],
                options: [.prettyPrinted, .sortedKeys]
            )
        }
        let identifier = reportIdentifier(incoming: incoming, payload: stored)
        let fileName = "report-\(identifier)\(Self.fileSuffix)"
        let target = directory.appendingPathComponent(fileName)
        if fileManager.fileExists(atPath: target.path),
           let existing = try list().first(where: { $0.id == identifier }) {
            return existing
        }

        let payload = try JSONSerialization.jsonObject(
            with: stored,
            options: [.fragmentsAllowed]
        )
        let metadata: [String: Any] = [
            "schemaVersion": Self.schemaVersion,
            "id": identifier,
            "kind": incoming.kind.rawValue,
            "receivedAt": incoming.receivedAt.timeIntervalSince1970,
            "periodStart": incoming.periodStart.timeIntervalSince1970,
            "periodEnd": incoming.periodEnd.timeIntervalSince1970,
            "categoryCounts": incoming.categoryCounts,
        ]
        let envelope: [String: Any] = ["_clash": metadata, "payload": payload]
        let data = try JSONSerialization.data(
            withJSONObject: envelope,
            options: [.prettyPrinted, .sortedKeys]
        )
        try data.write(
            to: target,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        try? fileManager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: target.path
        )
        try enforceRetention()
        guard let saved = try list().first(where: { $0.id == identifier }) else {
            throw StoreError.invalidReport
        }
        return saved
    }

    func list() throws -> [MetricKitReport] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.lastPathComponent.hasSuffix(Self.fileSuffix) }
        .compactMap(parseReport)
        .sorted {
            if $0.receivedAt != $1.receivedAt { return $0.receivedAt > $1.receivedAt }
            return $0.id < $1.id
        }
    }

    func data(for report: MetricKitReport) throws -> Data {
        let url = try validatedURL(for: report)
        guard let parsed = parseReport(url), parsed.id == report.id else {
            throw StoreError.invalidReport
        }
        return try Data(contentsOf: url)
    }

    func exportURL(for report: MetricKitReport) throws -> URL {
        _ = try data(for: report)
        return try validatedURL(for: report)
    }

    func delete(_ report: MetricKitReport) throws {
        let url = try validatedURL(for: report)
        guard let parsed = parseReport(url), parsed.id == report.id else {
            throw StoreError.invalidReport
        }
        try fileManager.removeItem(at: url)
    }

    func deleteAll() throws {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        for report in try list() {
            try delete(report)
        }
    }

    private func prepareDirectory() throws {
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [
                .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
            ]
        )
    }

    private func parseReport(_ url: URL) -> MetricKitReport? {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let metadata = root["_clash"] as? [String: Any],
              (metadata["schemaVersion"] as? NSNumber)?.intValue == Self.schemaVersion,
              let id = metadata["id"] as? String,
              let kindRaw = metadata["kind"] as? String,
              let kind = MetricKitReportKind(rawValue: kindRaw),
              let received = (metadata["receivedAt"] as? NSNumber)?.doubleValue,
              let start = (metadata["periodStart"] as? NSNumber)?.doubleValue,
              let end = (metadata["periodEnd"] as? NSNumber)?.doubleValue,
              url.lastPathComponent == "report-\(id)\(Self.fileSuffix)"
        else { return nil }
        let categories = (metadata["categoryCounts"] as? [String: NSNumber] ?? [:])
            .mapValues(\.intValue)
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return MetricKitReport(
            id: id,
            kind: kind,
            receivedAt: Date(timeIntervalSince1970: received),
            periodStart: Date(timeIntervalSince1970: start),
            periodEnd: Date(timeIntervalSince1970: end),
            categoryCounts: categories,
            byteCount: bytes,
            fileName: url.lastPathComponent
        )
    }

    private func validatedURL(for report: MetricKitReport) throws -> URL {
        let expected = "report-\(report.id)\(Self.fileSuffix)"
        guard !report.id.isEmpty,
              report.fileName == expected,
              URL(fileURLWithPath: report.fileName).lastPathComponent == report.fileName
        else { throw StoreError.invalidReport }
        let url = directory.appendingPathComponent(report.fileName).standardizedFileURL
        guard url.deletingLastPathComponent() == directory.standardizedFileURL,
              fileManager.fileExists(atPath: url.path)
        else { throw StoreError.invalidReport }
        return url
    }

    private func reportIdentifier(
        incoming: MetricKitIncomingReport,
        payload: Data
    ) -> String {
        var material = Data(incoming.kind.rawValue.utf8)
        material.append(Data(String(incoming.periodStart.timeIntervalSince1970).utf8))
        material.append(Data(String(incoming.periodEnd.timeIntervalSince1970).utf8))
        material.append(payload)
        return SHA256.hash(data: material).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private func enforceRetention() throws {
        var reports = try list()
        while reports.count > maximumReportCount
            || reports.reduce(Int64(0), { $0 + $1.byteCount }) > maximumTotalBytes {
            guard let oldest = reports.last else { break }
            try delete(oldest)
            reports.removeLast()
        }
    }
}

 
 
final class MetricKitCollector: NSObject, MXMetricManagerSubscriber {
    static let shared = MetricKitCollector()

    private let manager = MXMetricManager.shared
    private let queue = DispatchQueue(label: "org.example.clash.metrickit", qos: .utility)
    private let lock = NSLock()
    private var started = false

    func start() {
        lock.lock()
        guard !started else {
            lock.unlock()
            return
        }
        started = true
        lock.unlock()

        manager.add(self)
        let metrics = manager.pastPayloads
        let diagnostics = manager.pastDiagnosticPayloads
        ingestOnLargeStack { [weak self] in
            self?.ingest(metrics)
            self?.ingest(diagnostics)
            if let store = MetricKitInboxStore.live(), let container = ClashAppIdentifiers.appGroupContainer {
                Self.takeTunnelReports(from: container.appendingPathComponent(Self.tunnelFolder, isDirectory: true), into: store)
            }
        }
    }

     
    static let tunnelFolder = "diagnostics/metrickit-tunnel"

     
     
     
    @discardableResult
    static func takeTunnelReports(from directory: URL, into store: MetricKitInboxStore,
                                  fileManager: FileManager = .default, now: Date = Date()) -> Int {
        let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var taken = 0
        for file in files where file.pathExtension == "json" {
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-")
            guard parts.count >= 4, let kind = MetricKitReportKind(rawValue: String(parts[0])),
                  let begin = TimeInterval(parts[1]), let end = TimeInterval(parts[2]),
                  let data = try? Data(contentsOf: file) else { continue }
            let text = String(decoding: data, as: UTF8.self)
            var categories = ["Tunnel": 1]
            for (key, category) in [("memoryMetrics", "Memory"), ("applicationExitMetrics", "Exits"),
                                    ("crashDiagnostics", "Crash"), ("cpuExceptionDiagnostics", "CPU")]
            where text.contains("\"\(key)\"") {
                categories[category] = 1
            }
            guard (try? store.ingest(MetricKitIncomingReport(
                kind: kind, receivedAt: now, periodStart: Date(timeIntervalSince1970: begin),
                periodEnd: Date(timeIntervalSince1970: end), categoryCounts: categories, payload: data
            ))) != nil else { continue }
            try? fileManager.removeItem(at: file)
            taken += 1
        }
        return taken
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        ingestOnLargeStack { [weak self] in self?.ingest(payloads) }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        ingestOnLargeStack { [weak self] in self?.ingest(payloads) }
    }

     
     
     
     
     
     
     
     
    private func ingestOnLargeStack(_ body: @escaping () -> Void) {
        queue.async {
            let finished = DispatchSemaphore(value: 0)
            let thread = Thread {
                body()
                finished.signal()
            }
            thread.name = "org.example.clash.metrickit.ingest"
            thread.qualityOfService = .utility
            thread.stackSize = 8 << 20
            thread.start()
            finished.wait()
        }
    }

    private func ingest(_ payloads: [MXMetricPayload]) {
        guard let store = MetricKitInboxStore.live() else { return }
        for payload in payloads {
            var categories: [String: Int] = [:]
            if payload.cpuMetrics != nil { categories["CPU"] = 1 }
            if payload.diskIOMetrics != nil { categories["Disk"] = 1 }
            if payload.applicationResponsivenessMetrics != nil {
                categories["Responsiveness"] = 1
            }
            if payload.cpuMetrics != nil || payload.gpuMetrics != nil
                || payload.networkTransferMetrics != nil {
                categories["Energy"] = 1
            }
            _ = try? store.ingest(MetricKitIncomingReport(
                kind: .metric,
                receivedAt: Date(),
                periodStart: payload.timeStampBegin,
                periodEnd: payload.timeStampEnd,
                categoryCounts: categories,
                payload: payload.jsonRepresentation()
            ))
        }
    }

    private func ingest(_ payloads: [MXDiagnosticPayload]) {
        guard let store = MetricKitInboxStore.live() else { return }
        for payload in payloads {
            var categories: [String: Int] = [:]
            categories["Crash"] = payload.crashDiagnostics?.count ?? 0
            categories["Hang"] = payload.hangDiagnostics?.count ?? 0
            categories["CPU"] = payload.cpuExceptionDiagnostics?.count ?? 0
            categories["Disk"] = payload.diskWriteExceptionDiagnostics?.count ?? 0
            _ = try? store.ingest(MetricKitIncomingReport(
                kind: .diagnostic,
                receivedAt: Date(),
                periodStart: payload.timeStampBegin,
                periodEnd: payload.timeStampEnd,
                categoryCounts: categories,
                payload: payload.jsonRepresentation()
            ))
        }
    }
}

struct MetricKitInboxView: View {
    @Environment(\.locale) private var locale
    @State private var reports: [MetricKitReport] = []
    @State private var selected: MetricKitReport?
    @State private var shared: MetricKitSharedReport?
    @State private var status = ""
    @State private var showsDeleteAll = false

    private let store: MetricKitInboxStore?

    init(store: MetricKitInboxStore? = MetricKitInboxStore.live()) {
        self.store = store
    }

    var body: some View {
        ClashMacSettingsContainer {
            Section {
                ClashStatusMessage(
                    text: "Your system makes these reports. They stay on this device, and Clash never uploads them automatically.",
                    kind: .information
                )
                .accessibilityIdentifier("diagnostics.privacy")
            } header: {
                Text("Privacy")
            }

            Section {
                if reports.isEmpty {
                    ClashEmptyState(
                        title: "No Reports Yet",
                        message: "Reports appear after you’ve used Clash for a while. Not every problem creates one.",
                        symbol: .waveformPathEcg
                    )
                    .accessibilityIdentifier("diagnostics.empty")
                } else {
                    ForEach(reports) { report in
                        Button { selected = report } label: {
                            MetricKitReportRow(report: report)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("diagnostics.report.\(report.id)")
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { delete(report) } label: {
                                Label("Delete", systemImage: ClashSymbol.trash.name)
                            }
                             
                             
                            .tint(.red)
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button { share(report) } label: {
                                Label("Share", systemImage: ClashSymbol.squareAndArrowUp.name)
                            }
                            .tint(.blue)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Local Inbox")
                    Spacer()
                    Text(reportCountLabel)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("diagnostics.reportCount")
                }
            } footer: {
                Text("At most 30 reports or 8 MB are kept. New reports replace the oldest local copies.")
            }

            if !status.isEmpty {
                Section {
                    ClashStatusMessage(text: .copy(status), kind: .error)
                        .accessibilityIdentifier("diagnostics.status")
                }
            }
        }
        .clashInsetGroupedListStyle()
        .clashPageTitle("Diagnostics Inbox")
        .clashToolbarUnlessInPanel {
            ToolbarItem(placement: .clashNavigationTrailing) {
                Button(role: .destructive) { showsDeleteAll = true } label: {
                    Label("Clear", systemImage: ClashSymbol.trash.name)
                }
                .disabled(reports.isEmpty)
                .accessibilityIdentifier("diagnostics.clear")
            }
        }
        .onAppear(perform: refresh)
        .clashSheet(item: $selected) { report in
            MetricKitReportDetailView(
                report: report,
                exportURL: {
                    guard let url = try store?.exportURL(for: report) else {
                        throw MetricKitInboxStore.StoreError.unavailable
                    }
                    return url
                },
                delete: { delete(report); selected = nil }
            )
            .clashModalPresentation(.page)
        }
        .sheet(item: $shared) { item in
            MetricKitActivityView(activityItems: [item.url])
                .clashModalPresentation(.page)
        }
        .alert("Clear Local Reports?", isPresented: $showsDeleteAll) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive, action: deleteAll)
        } message: {
            Text("Deletes only the copies in Clash. The ones your system keeps aren’t affected.")
        }
    }

     
    private var reportCountLabel: String {
        reports.count == 1
            ? ClashCopy.string("1 report", locale: locale)
            : ClashCopy.format("%@ reports", locale: locale, ClashCopy.count(reports.count, locale: locale))
    }

    private func refresh() {
        do {
            reports = try store?.list() ?? []
            status = store == nil ? "Can’t read the reports right now." : ""
        } catch {
            status = error.localizedDescription
        }
    }

    private func share(_ report: MetricKitReport) {
        do {
            guard let url = try store?.exportURL(for: report) else {
                throw MetricKitInboxStore.StoreError.unavailable
            }
            shared = MetricKitSharedReport(url: url)
        } catch {
            status = error.localizedDescription
        }
    }

    private func delete(_ report: MetricKitReport) {
        do {
            guard let store else { throw MetricKitInboxStore.StoreError.unavailable }
            try store.delete(report)
            refresh()
        } catch {
            status = error.localizedDescription
        }
    }

    private func deleteAll() {
        do {
            guard let store else { throw MetricKitInboxStore.StoreError.unavailable }
            try store.deleteAll()
            refresh()
        } catch {
            status = error.localizedDescription
        }
    }
}

private struct MetricKitReportRow: View {
    @Environment(\.locale) private var locale
    let report: MetricKitReport

    var body: some View {
        HStack(alignment: .top, spacing: ClashTheme.Spacing.row) {
            ClashIconWell(
                symbol: report.kind == .diagnostic ? .exclamationmarkTriangle : .waveformPathEcg,
                tint: report.kind == .diagnostic ? .orange : .indigo
            )
            VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                Text(ClashCopy.key(report.kind.title))
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(verbatim: report.categorySummary(locale: locale))
                    .font(ClashPlatformLayout.pageUsesSystemSettingsIdiom ? ClashMacSettingsType.value : .subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(report.periodEnd.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: ClashTheme.Spacing.compact)
            Text(ByteCountFormatter.string(report.byteCount))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}

private struct MetricKitReportDetailView: View {
     
     
     
     
     
     
    @StateObject private var dismiss = ClashDismissHandle()
    @Environment(\.locale) private var locale
    let report: MetricKitReport
     
     
     
     
     
    let exportURL: () throws -> URL
    let delete: () -> Void
    @State private var shared: MetricKitSharedReport?
    @State private var status = ""

    var body: some View {
        ClashFeatureNavigationContainer {
            Form {
                Section("Summary") {
                    OverviewValueRow(title: "Kind", value: .copy(report.kind.title))
                    OverviewValueRow(title: "Categories", value: .verbatim(report.categorySummary(locale: locale)))
                    OverviewValueRow(
                        title: "Size",
                        value: .verbatim(ByteCountFormatter.string(report.byteCount))
                    )
                }
                Section("Reporting Period") {
                    OverviewValueRow(
                        title: "From",
                        value: .verbatim(report.periodStart.formatted(date: .abbreviated, time: .shortened))
                    )
                    OverviewValueRow(
                        title: "To",
                        value: .verbatim(report.periodEnd.formatted(date: .abbreviated, time: .shortened))
                    )
                }
                Section {
                    Button {
                        do { shared = MetricKitSharedReport(url: try exportURL()) }
                        catch { status = error.localizedDescription }
                    } label: {
                        Label(
                            "Share Report",
                            systemImage: ClashSymbol.squareAndArrowUp.name
                        )
                    }
                    .accessibilityIdentifier("diagnostics.share")
                    if !status.isEmpty {
                        ClashStatusMessage(text: .verbatim(status), kind: .error)
                    }
                    Button(role: .destructive, action: delete) {
                        Label("Delete Local Copy", systemImage: ClashSymbol.trash.name)
                    }
                    .accessibilityIdentifier("diagnostics.delete")
                } footer: {
                    Text("The report may contain your servers and addresses. Share it only with people you trust. Clash never uploads it automatically.")
                }
            }
            .clashPageTitle("Report")
            .clashToolbarUnlessInPanel {
                ToolbarItem(placement: .cancellationAction) {
                    ClashSheetCloseButton { dismiss() }
                }
            }
            .sheet(item: $shared) { item in
                MetricKitActivityView(activityItems: [item.url])
                    .clashModalPresentation(.page)
            }
        }
        .clashStackNavigationViewStyle()
        .clashCapturesDismiss(dismiss)
    }
}

private struct MetricKitSharedReport: Identifiable {
    let url: URL
    var id: URL { url }
}

#if os(macOS)
private struct MetricKitActivityView: View {
    let activityItems: [Any]

    var body: some View {
        if let url = activityItems.first as? URL {
            VStack(spacing: ClashTheme.Spacing.standard) {
                Text("Diagnostic Export")
                    .font(.headline)
                ShareLink(item: url) {
                    Label(
                        "Share Report",
                        systemImage: ClashSymbol.squareAndArrowUp.name
                    )
                }
            }
            .padding()
            .frame(minWidth: 280, minHeight: 120)
        } else {
            Text("No diagnostic report is available.")
                .padding()
        }
    }
}
#else
private struct MetricKitActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context _: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_: UIActivityViewController, context _: Context) {}
}
#endif


