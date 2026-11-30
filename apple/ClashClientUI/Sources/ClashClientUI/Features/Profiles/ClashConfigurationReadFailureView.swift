import SwiftUI

 
 
 
 
 
 
 
 
public struct ClashConfigurationReadFailureView: View {
     
    public static let title: ClashDisplayText = .copy("Couldn’t Read Your Configurations")

    private let reason: ClashDisplayText
    private let retry: () -> Void

    public init(reason: ClashDisplayText, retry: @escaping () -> Void) {
        self.reason = reason
        self.retry = retry
    }

     
    public init(error: Error, retry: @escaping () -> Void) {
        self.init(reason: ClashErrorCopy.text(error), retry: retry)
    }

    public var body: some View {
        VStack(spacing: ClashTheme.Spacing.compact) {
            Text(clash: Self.title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(clash: reason)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Try Again", action: retry)
                .buttonStyle(.bordered)
                .padding(.top, ClashTheme.Spacing.tight)
                .accessibilityIdentifier("configuration.read-failure.retry")
        }
        .frame(maxWidth: .infinity)
         
         
        .padding(.vertical, ClashMacSettingsMetrics.rowVerticalInset(touch: ClashTheme.Spacing.row))
    }
}
