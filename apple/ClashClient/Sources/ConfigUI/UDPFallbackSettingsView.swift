import ClashClientUI
import SwiftUI

 
 
 
 
 
struct UDPFallbackSettingsView: View {
     
     
    @Binding var policy: UDPFallbackPolicy?
     
     
     
     
     
    @State private var shownPolicy: UDPFallbackPolicy?
     
    let offersInherit: Bool
     
     
     
     
     
     
     
     
     
     
    let overallPolicy: UDPFallbackPolicy
     
    var profileOverride: UDPFallbackPolicy?
     
     
     
     
     
     
    var guardInput: () async -> ConfigTransforms.UDPFallbackGuardInput? = { nil }
    @State private var guardInputValue: ConfigTransforms.UDPFallbackGuardInput?

     
     
     
     
     
    static func policyInForce(
        profileOverride: UDPFallbackPolicy?,
        shown: UDPFallbackPolicy?,
        overall: UDPFallbackPolicy
    ) -> UDPFallbackPolicy {
        profileOverride ?? shown ?? overall
    }

     
     
     
    private var coverage: UDPFallbackGuard.Coverage? {
        guard let guardInputValue else { return nil }
        return UDPFallbackGuard.displayCoverage(
            for: Self.policyInForce(
                profileOverride: profileOverride,
                shown: shownPolicy,
                overall: overallPolicy
            ),
            input: guardInputValue
        )
    }

    var body: some View {
        ClashMacSettingsFormContainer {
            if offersInherit {
                Section {
                    inheritRow
                        .accessibilityIdentifier("udp.fallback.inherit")
                } footer: {
                    Text(clash: .copy("Follows the client setting."))
                }
            }

            if let profileOverride, profileOverride != shownPolicy {
                Section {
                    Text(clash: .formatCopy(
                        "The profile in use has its own setting: %@.",
                        [title(of: profileOverride)]
                    ))
                    .accessibilityIdentifier("udp.fallback.profile-override")
                } footer: {
                    Text(clash: .copy(
                        "This page applies to all profiles. To use it for this one too, change the setting inside the profile."
                    ))
                }
            }

            if let coverage {
                Section {
                    Text(clash: .copy(
                        "The profile in use already has a rule for this."
                    ))
                    .accessibilityIdentifier("udp.fallback.coverage")
                    Text(verbatim: coverage.ruleText)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                } footer: {
                    Text(clash: .copy(coverageFooter(coverage)))
                }
            }

            ForEach(UDPFallbackPolicy.allCases, id: \.self) { option in
                Section {
                    row(
                        title: title(of: option),
                        isSelected: shownPolicy == option
                    ) {
                        shownPolicy = option
                        policy = option
                    }
                    .accessibilityIdentifier("udp.fallback.\(option.rawValue)")
                } footer: {
                    Text(clash: .copy(footer(of: option)))
                }
            }

            Section {
            } footer: {
                 
                Text(clash: .copy(
                    "If your node supports UDP, you don’t need any of these."
                ))
            }
        }
        
        .onAppear { shownPolicy = policy }
        .task { guardInputValue = await guardInput() }
        .navigationTitle(Text(clash: .copy("UDP Fallback")))
         
         
        .clashDetailPageInsets()
    }

     
     
     
    private var inheritRow: some View {
        row(
            title: nil,
            display: .formatCopy("Same as overall (%@)", [title(of: overallPolicy)]),
            isSelected: shownPolicy == nil
        ) {
            shownPolicy = nil
            policy = nil
        }
    }

     
    private func row(
        title: String?,
        display: ClashDisplayText? = nil,
        isSelected: Bool,
        select: @escaping () -> Void
    ) -> some View {
        Button(action: select) {
            HStack(spacing: 8) {
                 
                 
                 
                 
                Group {
                    if isSelected {
                        Image(systemName: ClashSymbol.checkmark.rawValue)
                            .font(.body)
                            .foregroundStyle(.tint)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 20)
                Text(clash: display ?? .copy(title ?? ""))
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 0)
            }
            .frame(
                maxWidth: .infinity,
                 
                 
                minHeight: ClashPlatformLayout.pageUsesSystemSettingsIdiom
                    ? 0
                    : ClashClientUI.ClashTheme.Control.fullWidthRowMinHeightOnItsOwnPlatform,
                alignment: .leading
            )
            .contentShape(Rectangle())
        }
         
         
         
        .buttonStyle(.plain)
    }

    private func title(of policy: UDPFallbackPolicy) -> String {
        switch policy {
        case .quic: "Reject QUIC"
        case .quicAllPorts: "Reject QUIC on 443 and 80"
        case .allUDP: "Reject all UDP that can’t use the proxy"
        case .off: "Off"
        }
    }

    private func footer(of policy: UDPFallbackPolicy) -> String {
        switch policy {
        case .quic:
             
             
             
             
             
            "Websites go through the proxy instead. Games, FaceTime, and voice calls aren’t affected, but they still show your real IP."
        case .quicAllPorts:
            "Same as above, and also covers one more port that’s rarely used."
        case .allUDP:
            "UDP that can’t use the proxy no longer shows your real IP. If a node doesn’t support UDP, games and voice or video calls stop working."
        case .off:
            "If a node doesn’t support UDP, that traffic connects directly and shows your real IP. Games and calls keep working."
        }
    }

    private func coverageFooter(_ coverage: UDPFallbackGuard.Coverage) -> String {
        coverage.precedesMatch
            ? "That rule covers more. Websites that connect directly switch to HTTP/2 too."
            : "It does the same thing, so there’s nothing to change here."
    }
}
