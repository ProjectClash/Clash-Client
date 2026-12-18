import SwiftUI
import ClashClientUI

 
 
 
 
 
struct GoldenFlowUtilitiesDestinationAdapter: View, Equatable {
    @ObservedObject var vpn: VPNController
     
     
     
     
     
    let command: ClashCommandClient
    let connections: ConnectionsModel
    @ObservedObject var networkQuality: NetworkQualityModel
    @ObservedObject var stun: STUNTestModel
    @ObservedObject var proxyShare: ProxyShareModel
    let destination:
        AppNavigationDestination.UtilitiesDestination
    @Binding var activityLens: ClashActivityLens
    var usesRegularDetailLayout: Bool
     
     
     
     
    let loadsPersistedLogs: Bool
     
    let profiles: ProfilesViewModel?
     
     
     
     
    private let lensWhenMade: ClashActivityLens

    init(vpn: VPNController, command: ClashCommandClient, connections: ConnectionsModel,
         networkQuality: NetworkQualityModel, stun: STUNTestModel, proxyShare: ProxyShareModel,
         destination: AppNavigationDestination.UtilitiesDestination, activityLens: Binding<ClashActivityLens>,
         usesRegularDetailLayout: Bool, loadsPersistedLogs: Bool = !false,
         profiles: ProfilesViewModel? = nil) {
        self.vpn = vpn
        self.command = command
        self.connections = connections
        self.networkQuality = networkQuality
        self.stun = stun
        self.proxyShare = proxyShare
        self.destination = destination
        _activityLens = activityLens
        self.usesRegularDetailLayout = usesRegularDetailLayout
        self.loadsPersistedLogs = loadsPersistedLogs
        self.profiles = profiles
        lensWhenMade = activityLens.wrappedValue
    }

     
     
     
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.vpn === rhs.vpn && lhs.command === rhs.command && lhs.connections === rhs.connections
            && lhs.networkQuality === rhs.networkQuality && lhs.stun === rhs.stun && lhs.proxyShare === rhs.proxyShare
            && lhs.destination == rhs.destination && lhs.lensWhenMade == rhs.lensWhenMade
            && lhs.usesRegularDetailLayout == rhs.usesRegularDetailLayout && lhs.loadsPersistedLogs == rhs.loadsPersistedLogs
            && lhs.profiles === rhs.profiles
    }

    var body: some View {
         
         
        pageBody
            .clashPageTitle(.copy(destination.title))
    }

    @ViewBuilder
    private var pageBody: some View {
        Group {
            switch destination {
            case .root:
                EmptyView()
             
             
             
             
            case .activity, .connections, .requests, .logs:
                 
                 
                 
                ActivityView(
                    command: command,
                    connections: connections,
                    lens: $activityLens,
                    loadsPersistedLogs: loadsPersistedLogs,
                    profiles: profiles
                )
                .equatable()
                .task(id: destination) {
                    guard
                        let requested = ClashActivityLens(
                            destination: destination
                        )
                    else { return }
                    activityLens = requested
                }
            case .networkQuality:
                NetworkQualityView(model: networkQuality)
            case .stun:
                STUNTestView(model: stun)
            case .dnsQuery:
                DNSQueryView(command: command)
            case .proxyShare:
#if os(macOS)
                 
                 
                 
                ProxyShareView(model: proxyShare).equatable()
#else
                ProxyShareView(model: proxyShare)
#endif
            case .runtime:
                RuntimeDetailView(
                    command: command,
                    usesRegularDetailLayout:
                        usesRegularDetailLayout,
                    restart: { Task { await vpn.forceRestart() } }
                )
            case .providers:
                 
                 
                 
                 
                 
                 
                ProvidersView(vpn: vpn, command: command)
            case .diagnosticsInbox:
                MetricKitInboxView()
            }
        }
        .environment(
            \.clashUsesRegularDetailLayout,
            usesRegularDetailLayout
        )
    }
}

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
struct LogsDestinationView: View {
     
     
     
     
     
     
     
    let command: ClashCommandClient
    let loadsPersistedLogs: Bool
     
    var query = ""
     
    var isShown = true
    @State private var survived: [String] = []
    @State private var liveLogs: [String] = []
     
     
    @State private var isConnected: Bool
     
     
     
    @State private var recording = ClashLogSettings.isRecording(
        from: GlobalConfig.appGroupDefaults
    )

    init(command: ClashCommandClient, loadsPersistedLogs: Bool, query: String = "", isShown: Bool = true) {
        self.command = command
        self.loadsPersistedLogs = loadsPersistedLogs
        self.query = query
        self.isShown = isShown
        _isConnected = State(initialValue: command.isConnected)
    }

    var body: some View {
        LogsContent(
            lines: recording ? survived + liveLogs : survived,
            isConnected: isConnected,
            clear: {
                command.clearLogs()
                 
                 
                 
                 
                 
                 
                survived = []
            },
            command: command,
            query: query,
            isShown: isShown
        )
         
         
         
         
         
        .onReceive(command.$logs) { logs in
            if logs != liveLogs { liveLogs = logs }
        }
        .onReceive(command.$isConnected) { connected in
            if connected != isConnected { isConnected = connected }
        }
        .onReceive(NotificationCenter.default.publisher(for: ClashLogSettings.recordingDidChange)) { _ in
            recording = ClashLogSettings.isRecording(from: GlobalConfig.appGroupDefaults)
        }
        .task {
            guard loadsPersistedLogs else {
                survived = []
                return
            }
            survived = await Task.detached(priority: .userInitiated) {
                 
                 
                ClashLogStore.shared.pruneExpiredDays()
                return ClashLogStore.shared.mergedTail()
            }.value
        }
    }
}
