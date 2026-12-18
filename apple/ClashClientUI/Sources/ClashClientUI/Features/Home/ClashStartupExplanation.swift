import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
public struct ClashStartupExplanation: Equatable, Sendable {
     
     
     
     
     
     
     
     
    public let resource: String?
    public let footprintBytes: Int64
    public let budgetBytes: Int64
     
     
     
     
     
     
     
    public let stage: String?
     
     
    public let failureReason: String?
     
     
     
     
    public let sawCriticalPressure: Bool

    public init(
        resource: String?,
        footprintBytes: Int64,
        budgetBytes: Int64,
        stage: String? = nil,
        failureReason: String? = nil,
        sawCriticalPressure: Bool = false
    ) {
        self.resource = resource.flatMap { $0.isEmpty ? nil : $0 }
        self.footprintBytes = footprintBytes
        self.budgetBytes = budgetBytes
        self.stage = stage.flatMap { $0.isEmpty ? nil : $0 }
        self.failureReason = failureReason
        self.sawCriticalPressure = sawCriticalPressure
    }
     
     
     
     
     
     
     
     
     
     
    public func corrected(
        footprintBytes newFootprint: Int64,
        budgetBytes newBudget: Int64
    ) -> ClashStartupExplanation {
         
         
         
         
        return ClashStartupExplanation(
            resource: resource,
            footprintBytes: max(newFootprint, footprintBytes),
            budgetBytes: newBudget > 0 ? newBudget : budgetBytes,
            stage: stage,
            failureReason: failureReason,
            sawCriticalPressure: true
        )
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
    public static func decode(
        _ json: String
    ) -> ClashStartupExplanation? {
        struct Payload: Decodable {
            let resource: String?
            let stage: String?
            let completed: Bool?
            let footprintBytes: Int64?
            let budgetBytes: Int64?
            let failureReason: String?
        }
        guard !json.isEmpty,
              let data = json.data(using: .utf8),
              let payload = try? JSONDecoder().decode(Payload.self, from: data)
        else { return nil }

         
         
        guard payload.completed != true else { return nil }

         
         
         
         
         
         
         
         
         
         
         
         
         
        guard let footprint = payload.footprintBytes, footprint > 0
        else { return nil }

        return ClashStartupExplanation(
            resource: payload.resource,
            footprintBytes: footprint,
            budgetBytes: payload.budgetBytes ?? 0,
            stage: payload.stage,
            failureReason: payload.failureReason
        )
    }

}

public extension ClashStartupExplanation {
     
     
     
     
     
     
     
     
     
     
     
     
    var wasNearItsBudget: Bool {
        budgetBytes > 0
            && Double(footprintBytes) >= Double(budgetBytes) * 0.8
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    var stoppedWithoutSayingWhy: Bool {
        (failureReason ?? "").isEmpty
    }

     
     
     
     
     
    var memoryWasTheStory: Bool {
        stoppedWithoutSayingWhy && sawCriticalPressure
    }


     
     
     
    var summary: ClashDisplayText {
         
         
         
         
         
        if let failureReason, !failureReason.isEmpty {
            return .format("Couldn’t connect: %@", [failureReason])
        }
        guard memoryWasTheStory else {
             
            return .copy("Couldn’t connect; try again")
        }
        return .copy("Couldn’t connect: this profile is too large")
    }

     
     
     
     
     
     
     
    var detail: ClashDisplayText {
        if let failureReason, !failureReason.isEmpty {
            return .format("Couldn’t connect: %@", [failureReason])
        }
        return memoryWasTheStory
            ? .copy("Couldn’t connect. This profile is too large.")
            : .copy("Couldn’t connect. Try again.")
    }

     
     
    var footprintSentence: ClashDisplayText? {
        guard footprintBytes > 0 else { return nil }
        return .format("It was using %@ before it was stopped.", [Self.megabytes(footprintBytes)])
    }

     
     
    var logLine: String {
        let none = #"-"#
        return #"startup stopped stage=\#(stage ?? none) resource=\#(resource ?? none) footprintBytes=\#(footprintBytes) memory=\#(memoryWasTheStory)"#
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
    func wayOut(named: Int? = nil) -> ClashDisplayText? {
        guard memoryWasTheStory else { return nil }
        guard let resource else {
             
             
             
             
             
             
             
             
             
             
             
             
            guard let stage else { return nil }
             
             
             
             
             
             
             
             
             
             
             
             
             
             
             
             
            if stage == "apply:profile"
                || stage.hasPrefix("apply:rule-provider")
            {
                return .copy(
                    "Turn off rule sets you don’t use, then connect again."
                )
            }
            if stage.hasPrefix("apply:proxy-providers") {
                return .copy(
                    "Too many nodes. Remove links you don’t use from this profile, then connect again."
                )
            }
            if stage.hasPrefix("parse:dns") || stage.hasPrefix("parse:rules")
                || stage.hasPrefix("apply:rules")
            {
                 
                return .copy(
                    "Too many rules. Switch rule schemes or delete rules you don’t use, then connect again."
                )
            }
            return nil
        }
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
         
        if resource.hasPrefix("rule-provider:") {
            return .copy(
                "Turn off rule sets you don’t use, then connect again."
            )
        }
        if resource.hasPrefix("proxy-provider:") {
            return .copy(
                "Too many nodes. Remove links you don’t use from this profile, then connect again."
            )
        }
         
         
         
        if resource.hasPrefix("geoip:") || resource.hasPrefix("geosite:") {
            _ = named
            return .copy(
                "Too many rules. Switch rule schemes or delete rules you don’t use, then connect again."
            )
        }
        return nil
    }

     
     
    static func megabytes(_ bytes: Int64) -> String {
        if abs(bytes) < 1_048_576 {
            return "\(bytes / 1024) KB"
        }
        return megabytesOnly(bytes)
    }

    private static func megabytesOnly(_ bytes: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        let value = Double(bytes) / (1024 * 1024)
        let number = formatter.string(from: NSNumber(value: value))
            ?? String(format: "%.1f", value)
        return "\(number) MB"
    }
}
