import ClashClientUI
import SwiftUI
#if os(macOS)
import AppKit
#endif

 
 
 
 
 
 
@MainActor
final class GeoResourcesModel: ObservableObject {
    @Published private(set) var entries: [GeoResourceInventory.Entry] = []
    @Published private(set) var syncing: Set<GeoResource> = []
    @Published private(set) var errors: [GeoResource: ConfigurationFailure] = [:]
    @Published private(set) var successes: [GeoResource: ClashDisplayText] = [:]
    @Published private(set) var batchReport: BatchUpdateReport?
    @Published private(set) var isBatchSyncing = false
     
     
    @Published private(set) var configuration = ConfigurationGeoSettings.silent
     
     
    @Published private(set) var geoSiteCoverage = GeoSiteCoverage.Status.none
     
     
    @Published private(set) var geoSiteSource: String?
     
    private let geoSiteReads = GeoSiteCoverageReads<(GeoSiteCoverage.Status, String?)>()
     
     
     
    private var configurationRead = false
    private var batchTask: Task<Void, Never>?
    private let homeDirOverride: URL?
     
    let downloader: HTTPFetching
    private let validatesWithCore: Bool
    private let defaults: UserDefaults

     
     
     
    init(
        homeDir: URL? = nil,
        downloader: HTTPFetching = ResourceDownloader.geodata(),
        validatesWithCore: Bool = true,
        defaults: UserDefaults = GeoResourceSettings.appGroupDefaults
    ) {
        homeDirOverride = homeDir
        self.downloader = downloader
        self.validatesWithCore = validatesWithCore
        self.defaults = defaults
    }

    private var homeDir: URL? {
        homeDirOverride ?? ClashAppIdentifiers.appGroupContainer?
            .appendingPathComponent("working")
    }

     
    @discardableResult
    func load() -> Task<Void, Never>? {
        guard let homeDir else { return nil }
        entries = GeoResourceInventory.scan(homeDir: homeDir)
        return readGeoSiteCoverage(homeDir: homeDir)
    }

     
     
     
    @discardableResult
    private func readGeoSiteCoverage(homeDir: URL) -> Task<Void, Never> {
        let running = ModulePageModel.isConnectedHere()
        let shownURL: String? = configurationRead ? url(for: .geosite) : nil
        let defaults = self.defaults
        return geoSiteReads.start({ () -> (GeoSiteCoverage.Status, String?) in
            let profileID: String? = {
                guard let store = try? ConfigResourceStore(containerURL: homeDir.deletingLastPathComponent()),
                      let pointer = try? store.activePointer() else { return nil }
                return pointer.profileID
            }()
            return (GeoSiteCoverage.current(activeProfileID: profileID, tunnelRunning: running,
                                            homeDir: homeDir, defaults: defaults),
                    shownURL.flatMap {
                        GeodataSource.shownSource(fileName: GeoResource.geosite.fileName, homeDir: homeDir,
                                                  shownURL: $0, defaults: defaults)
                    })
        }, apply: { [weak self] answer in
            guard let self else { return }
            let (coverage, source) = answer
            if coverage != self.geoSiteCoverage { self.geoSiteCoverage = coverage }
            if source != self.geoSiteSource { self.geoSiteSource = source }
        })
    }

     
     
    func loadConfiguration(
        _ read: @escaping @Sendable () -> ConfigurationGeoSettings = { ConfigurationGeoSettings.active() }
    ) async {
        configuration = await Task.detached(priority: .utility, operation: read).value
        configurationRead = true
        if let homeDir { readGeoSiteCoverage(homeDir: homeDir) }
    }

    var lastFullSyncDescription: String {
        guard let date = GeoResourceSettings.lastSync(from: defaults) else { return "Never" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    func url(for resource: GeoResource) -> String {
        GeoResourceSettings.url(for: resource, following: configuration)
    }

    func urlIsTheConfigurations(_ resource: GeoResource) -> Bool {
        configuration.urls[resource] != nil
    }

    func sync(_ resource: GeoResource) {
        guard let homeDir, !syncing.contains(resource) else { return }
        syncing.insert(resource)
        errors[resource] = nil
        successes[resource] = nil
        let url = self.url(for: resource)
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.syncing.remove(resource)
                self.load()
            }
            do {
                let changed = try await self.syncResource(resource, url: url, homeDir: homeDir)
                self.successes[resource] = Self.success(resource, changed: changed)
            } catch {
                self.errors[resource] = ConfigurationFailureClassifier.classify(
                    error,
                    context: .geodata,
                    preservesLastKnownGood: true
                )
            }
        }
    }

    func syncAll() {
        guard batchTask == nil, let homeDir else { return }
        batchReport = BatchUpdateReport(
            title: "Geo Resource Sync",
            expectedCount: GeoResource.allCases.count
        )
        isBatchSyncing = true
        batchTask = Task { [weak self] in
            guard let self else { return }
            for resource in GeoResource.allCases {
                if Task.isCancelled {
                    self.markBatchCancelled()
                    break
                }
                self.syncing.insert(resource)
                self.errors[resource] = nil
                self.successes[resource] = nil
                do {
                    let changed = try await self.syncResource(
                        resource,
                        url: self.url(for: resource),
                        homeDir: homeDir
                    )
                    self.successes[resource] = Self.success(resource, changed: changed)
                    self.recordBatchItem(resource: resource, state: changed ? .updated : .unchanged, message: nil)
                } catch is CancellationError {
                    self.markBatchCancelled()
                    self.syncing.remove(resource)
                    break
                } catch {
                    self.recordBatchFailure(error, resource: resource)
                }
                self.syncing.remove(resource)
                self.load()
            }
            if self.batchIsCompleteAndSuccessful {
                GeoResourceSettings.recordSync(in: self.defaults)
            }
            self.syncing.removeAll()
            self.isBatchSyncing = false
            self.batchTask = nil
            self.load()
        }
    }

    func cancelBatchSync() {
        batchTask?.cancel()
    }

    func dismissBatchReport() {
        guard !isBatchSyncing else { return }
        batchReport = nil
    }

    func retryBatchItem(id: String) {
        guard batchTask == nil,
              let resource = GeoResource(rawValue: id),
              let homeDir else { return }
        isBatchSyncing = true
        syncing.insert(resource)
        batchTask = Task { [weak self] in
            guard let self else { return }
            do {
                let changed = try await self.syncResource(
                    resource,
                    url: self.url(for: resource),
                    homeDir: homeDir
                )
                self.successes[resource] = Self.success(resource, changed: changed)
                self.errors[resource] = nil
                self.recordBatchItem(resource: resource, state: changed ? .updated : .unchanged, message: nil)
            } catch is CancellationError {
                self.markBatchCancelled()
            } catch {
                self.recordBatchFailure(error, resource: resource)
            }
            if self.batchIsCompleteAndSuccessful {
                GeoResourceSettings.recordSync(in: self.defaults)
            }
            self.syncing.remove(resource)
            self.isBatchSyncing = false
            self.batchTask = nil
            self.load()
        }
    }

     
     
    private func syncResource(_ resource: GeoResource, url: String, homeDir: URL) async throws -> Bool {
        try Task.checkCancellation()
        let plan = RemoteResourcePlan(
            providers: [],
            geodata: [.init(kind: resource.planKind, url: url)],
            notices: [],
            errors: []
        )
        let written = try await GeodataManager(downloader: downloader, sourceDefaults: defaults).stage(
            plan: plan,
            homeDir: homeDir,
            maxBytesEach: ProfileActivationCoordinator.maxGeodataBytes,
            validatesWithCore: validatesWithCore
        )
        return !written.isEmpty
    }

     
     
     
    private static func success(_ resource: GeoResource, changed: Bool) -> ClashDisplayText {
        changed ? ClashFeedbackCopy.updated(resource.fileName) : ClashFeedbackCopy.upToDate(resource.fileName)
    }

    private var batchIsCompleteAndSuccessful: Bool {
        guard let report = batchReport else { return false }
        return !report.wasCancelled
            && report.completedCount == report.expectedCount
            && report.failedCount == 0
    }

    private func recordBatchFailure(_ error: Error, resource: GeoResource) {
        let failure = ConfigurationFailureClassifier.classify(
            error,
            context: .geodata,
            preservesLastKnownGood: true
        )
        errors[resource] = failure
        guard let failure else { return }
        recordBatchItem(
            resource: resource,
            state: .failed,
             
             
            message: nil,
            failure: failure
        )
    }

    private func recordBatchItem(
        resource: GeoResource,
        state: BatchUpdateState,
        message: String?,
        failure: ConfigurationFailure? = nil
    ) {
        guard var report = batchReport else { return }
        report.wasCancelled = false
        report.record(BatchUpdateItem(
            id: resource.rawValue,
            label: resource.title,
            state: state,
            message: message,
            failure: failure
        ))
        batchReport = report
    }

    private func markBatchCancelled() {
        guard var report = batchReport else { return }
        report.wasCancelled = true
        batchReport = report
    }
}

struct ResourcesView: View {
    @Environment(\.locale) private var locale
    @StateObject private var model = GeoResourcesModel()

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    @State private var deviations: ConfigDeviationReport?

    var body: some View {
        ClashMacSettingsContainer {
            Section {
                Button {
                    model.syncAll()
                } label: {
                    if model.isBatchSyncing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Sync all Geo resources", systemImage: ClashSymbol.arrowTriangle2Circlepath.name)
                    }
                }
                .clashMacFormActionChrome()
                .disabled(model.isBatchSyncing)
                .accessibilityIdentifier("resources.sync-all")
            } footer: {
                 
                 
                 
                 
                 
                VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                     
                     
                    Text("Automatic updates and download addresses are set in the configuration editor.")
                    Text(clash: .format(
                        "Last full refresh: %@.",
                        [
                            model.lastFullSyncDescription == "Never"
                                ? ClashCopy.string("Never", locale: locale)
                                : model.lastFullSyncDescription,
                        ]
                    ))
                }
            }

            ForEach(model.entries, id: \.resource) { entry in
                GeoResourceSection(
                    entry: entry,
                    url: model.url(for: entry.resource),
                    urlIsTheConfigurations: model.urlIsTheConfigurations(entry.resource),
                    isSyncing: model.syncing.contains(entry.resource),
                    error: model.errors[entry.resource],
                    success: model.successes[entry.resource],
                    coverage: entry.resource == .geosite ? model.geoSiteCoverage : nil,
                    source: entry.resource == .geosite ? model.geoSiteSource : nil,
                    sync: { model.sync(entry.resource) })
            }
            ConfigDeviationSection(
                report: deviations,
                fields: RunningCoreDeviations.fields(for: [.geoData]),
                identifierPrefix: "resource.deviation"
            )
        }
        .clashInsetGroupedListStyle()
         
         
         
         
         
         
        .clashPageTitle("Resources")
        .onAppear { model.load() }
        .task {
            await model.loadConfiguration()
            deviations = await Task.detached(priority: .utility) {
                RunningCoreDeviations.activeProfileReport()
            }.value
        }
        .clashSheet(isPresented: Binding(
            get: { model.batchReport != nil },
            set: { if !$0 { model.dismissBatchReport() } }
        )) {
            Group {
                if let report = model.batchReport {
                    BatchUpdateReportView(
                        report: report,
                        isRunning: model.isBatchSyncing,
                        cancel: { model.cancelBatchSync() },
                        retry: { model.retryBatchItem(id: $0) },
                        dismiss: { model.dismissBatchReport() }
                    )
                }
            }
            .clashModalPresentation(.page)
        }
    }
}

private struct GeoResourceSection: View {
    @Environment(\.locale) private var locale
    let entry: GeoResourceInventory.Entry
    let url: String
     
     
    let urlIsTheConfigurations: Bool
    let isSyncing: Bool
    let error: ConfigurationFailure?
    let success: ClashDisplayText?
     
    let coverage: GeoSiteCoverage.Status?
    let source: String?
    let sync: () -> Void

     
     
    private static var refusesStart: Bool {
#if os(macOS)
        true
#else
        false
#endif
    }

     
    private var nameSeparator: String {
        ConfigurationFieldCopy.Language(locale: locale).listSeparator
    }

    var body: some View {
        Section {
            HStack(alignment: .top, spacing: ClashTheme.Spacing.row) {
                ClashIconWell(symbol: resourceSymbol, tint: resourceTint)
                VStack(alignment: .leading, spacing: ClashTheme.Spacing.tight) {
                    Text(entry.resource.fileName)
                        .font(.body)
                    Text(statusLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("resource.status.\(entry.resource.rawValue)")
            Text(url)
                .font(ClashPlatformLayout.pageUsesSystemSettingsIdiom ? ClashMacSettingsType.mono : .caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(2)
            if urlIsTheConfigurations {
                Text(clash: .copy("Set by the configuration in use."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
             
             
            if let source {
                Text(clash: GeodataSource.sourceLine(source))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .accessibilityIdentifier("resource.source.geosite")
            }
            ClashGlassEffectContainer(spacing: ClashTheme.Spacing.row) {
                HStack(spacing: ClashTheme.Spacing.row) {
                    Button {
                        sync()
                    } label: {
                        if isSyncing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Sync", systemImage: ClashSymbol.arrowTriangle2Circlepath.name)
                        }
                    }
                    .clashSecondaryActionButtonStyle()
                    .clashMacFormActionChrome()
                    .disabled(isSyncing)
                    .accessibilityIdentifier("resource.sync.\(entry.resource.rawValue)")
                }
            }
            if let error {
                ConfigurationFailureView(failure: error, kept: .file) { action in
                    if action == .retry { sync() }
                }
                    .accessibilityIdentifier("resource.error.\(entry.resource.rawValue)")
            } else if let success {
                ClashStatusMessage(text: success, kind: .success)
                    .accessibilityIdentifier("resource.success.\(entry.resource.rawValue)")
            }
             
             
             
             
            if let coverage {
                if let line = GeoSiteCoverage.cardLine(missing: coverage.missingInFile,
                                                       refusesStart: Self.refusesStart, separator: nameSeparator,
                                                       replacement: coverage.replacement) {
                    ClashStatusMessage(text: line, kind: .warning)
                        .accessibilityIdentifier("resource.missing.geosite")
                    if coverage.missingInFile.count > GeoSiteCoverage.namesInTheSentence {
                        DisclosureGroup {
                            Text(verbatim: coverage.missingInFile.joined(separator: nameSeparator))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        } label: {
                            Text(clash: GeoSiteCoverage.allCategoriesTitle(coverage.missingInFile.count))
                        }
                         
                         
                         
                        .clashRowDisclosure()
                        .accessibilityIdentifier("resource.missing-all.geosite")
                    }
                }
                if let line = GeoSiteCoverage.replacementLine(coverage.replacement, refusesStart: Self.refusesStart) {
                    Text(clash: line)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("resource.replaced.geosite")
                }
            }
        } header: {
            Text(entry.resource.title)
        }
    }

    private var statusLine: String {
        guard let size = entry.sizeBytes else { return "Not downloaded" }
        var line = ByteCountFormatter.string(Int64(size))
        if let updatedAt = entry.updatedAt {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .abbreviated
            line += " · " + formatter.localizedString(for: updatedAt, relativeTo: Date())
        }
        return line
    }

    private var resourceSymbol: ClashSymbol {
        switch entry.resource {
        case .geoip: return .map
        case .geosite: return .globeAsiaAustralia
        case .mmdb: return .externaldrive
        case .asn: return .point3ConnectedTrianglepathDotted
        }
    }

    private var resourceTint: Color {
        switch entry.resource {
        case .geoip: return .blue
        case .geosite: return .green
        case .mmdb: return .purple
        case .asn: return .orange
        }
    }
}
