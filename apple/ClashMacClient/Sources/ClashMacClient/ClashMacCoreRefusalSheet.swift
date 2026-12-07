import ClashClientUI
import SwiftUI

 
 
 
 
 
struct ClashMacCoreRefusalSheet: View {
    let issue: ClashHomeConnectionIssue
     
     
     
     
    var onDemandPausedNote: ClashDisplayText? = nil
     
     
     
    var stoppedWhileRunning = false
    let onDone: () -> Void

     
    static func title(stoppedWhileRunning: Bool) -> ClashDisplayText {
        stoppedWhileRunning ? .copy("The Connection Stopped") : .copy("Can’t Connect")
    }

     
     
     
    static func lead(for issue: ClashHomeConnectionIssue, stoppedWhileRunning: Bool) -> ClashDisplayText {
        stoppedWhileRunning
            ? .copy("The connection stopped. The reason is below.")
            : ClashCoreRefusalAccount.lead(refusesConfiguration: issue.refusesConfiguration)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(clash: Self.title(stoppedWhileRunning: stoppedWhileRunning))
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            Form {
                 
                 
                 
                if stoppedWhileRunning {
                    Section {
                        Text(clash: Self.lead(for: issue, stoppedWhileRunning: true))
                            .font(.subheadline)
                            .accessibilityIdentifier("connection.issue.reason")
                    }
                    ClashCoreRefusalAccount(wordsOf: issue)
                } else {
                    ClashCoreRefusalAccount(issue: issue)
                }
                 
                 
                 
                if let onDemandPausedNote {
                    Section {
                        Text(clash: onDemandPausedNote)
                            .font(.subheadline)
                            .accessibilityIdentifier("connection.issue.on-demand-paused")
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(ClashCopy.key("Done")) { onDone() }
                    .buttonStyle(.borderedProminent)
                     
                     
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("home.refusal.done")
            }
            .padding(20)
        }
         
         
        .frame(width: 520, height: 400)
         
         
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.refusal")
        .onExitCommand(perform: onDone)
    }
}
