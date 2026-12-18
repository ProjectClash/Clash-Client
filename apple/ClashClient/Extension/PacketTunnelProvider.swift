import NetworkExtension
import os.log
#if os(iOS)
import WidgetKit
#endif

 
 
 
class PacketTunnelProvider: NEPacketTunnelProvider {
    private lazy var provider = ExtensionProvider(tunnelProvider: self)
    private static let launchLog = Logger(
        subsystem: "org.example.clash.demo.extension", category: "launch")
    #if os(iOS) || os(macOS)
     
    private static let modulesLog = Logger(subsystem: "org.example.clash.demo.extension", category: "modules")
     
     
     
     
     
    private lazy var modulesHost: ModuleEngineHost? = ModuleEngineLocations.production.map { locations in
        ModuleEngineHost(locations: locations, log: ModuleEngineLog { line in
            PacketTunnelProvider.modulesLog.notice("\(line, privacy: .public)")
            ClashLogStore.shared.append(line, stream: .app)
        }, scripts: ModuleScriptHostWiring.makeRunner(routing: ModuleScriptRouting(
            mode: { [weak self] in self?.provider.scriptRoutingMode() },
            setMode: { [weak self] mode in self?.provider.setScriptRoutingMode(mode) ?? false })), carriesEngineProxy: { revision in
            PacketTunnelProvider.runtimeDocument(in: locations.container, revision)
                .map { ModuleRuntimeDocumentScan.carriesInjectedEngine(at: $0, known: .read(locations)) } ?? false
        }, rulesOnDemand: ModuleEngineHost.rulesOnDemandHere, idleRelease: ModuleEngineHost.idleReleaseHere,
           checkWithoutRules: { engine, entry, reporter in
            ModuleEngineAssembly.checkCertificate(engine, entry, reporter, locations: locations)
        }, configure: { engine, inputs, reporter, scripts in
            ModuleEngineAssembly.configure(engine, inputs, reporter, locations: locations, scripts: scripts, thresholds: .current)
        })
    }

     
     
    private static func runtimeDocument(in container: URL, _ revision: ModuleRunningRevision) -> URL? {
        (try? ConfigResourceStore(containerURL: container))?
            .providersDirectory(profileID: revision.profileID, revision: revision.revision)?
            .deletingLastPathComponent().appendingPathComponent("config.resolved.yaml")
    }
    #endif
    #if os(iOS)
     
     
     
    private static let vpnControlKind = "org.example.clash.vpn-control"

     
     
     
     
     
     
     
     
     
    private static func reloadVPNControl(reason: String) {
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadControls(ofKind: vpnControlKind)
            ClashLogStore.shared.append(#"requested Control Center reload (\#(reason))"#, stream: .app)
        }
    }
    #endif

     
     
     
     
     
     
     
     
     
     
     
     
     
    override init() {
        super.init()
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        Self.launchLog.notice("tunnel extension launched  version=\(version, privacy: .public) (\(build, privacy: .public))")
        ClashLogStore.shared.append(
            "tunnel extension launched  version=\(version) (\(build))",
            stream: .app, level: .warning)
        #if os(iOS)
         
        TunnelMetricKitCollector.shared.start()
        #endif
    }

    override func startTunnel(options: [String: NSObject]?) async throws {
         
        let userInitiated = (options?[ClashTunnelStart.userInitiatedStartOption] as? NSNumber)?.boolValue ?? false
        #if os(iOS) || os(macOS)
         
        ModuleScriptHostWiring.tunnelStarting(userInitiated: userInitiated)
        provider.modulesHooks = modulesHost
        #endif
        do {
            try await provider.start(userInitiated: userInitiated)
        } catch {
            #if os(iOS) || os(macOS)
             
             
            modulesHost?.tunnelStopped()
            #endif
            throw error
        }
        #if os(iOS) || os(macOS)
         
        provider.widgetMailbox.start()


        #endif
        #if os(iOS)
        Self.reloadVPNControl(reason: "start")
        #endif
    }

    override func stopTunnel(with reason: NEProviderStopReason) async {
        #if os(iOS)
         
        Self.reloadVPNControl(reason: "stop")
        #endif
        #if os(iOS) || os(macOS)
         
         
        provider.widgetMailbox.stop()
        #endif
        await provider.stop(reason: reason)
        #if os(iOS) || os(macOS)
         
        modulesHost?.tunnelStopped()
        #endif
    }

    override func sleep() async {
        provider.sleep()
    }

    override func wake() {
        provider.wake()
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        Task {
            let (reply, afterReply) = await provider.handleMessage(messageData)
            completionHandler?(reply)
            afterReply?()
        }
    }
}
