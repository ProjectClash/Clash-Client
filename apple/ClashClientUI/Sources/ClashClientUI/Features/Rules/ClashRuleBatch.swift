import Foundation

 
 
 
public enum ClashRuleBatch {
     
     
    public struct Value: Equatable {
        public let line: Int
        public let text: String

        public init(line: Int, text: String) {
            self.line = line
            self.text = text
        }
    }

    public enum Outcome: Equatable {
         
        case rules([String])
         
         
        case refused(line: Int, reason: String)
    }

     
    public static func values(in content: String) -> [Value] {
         
         
        content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .enumerated()
            .compactMap { index, line in
                let text = line.trimmingCharacters(in: .whitespaces)
                return text.isEmpty ? nil : Value(line: index + 1, text: text)
            }
    }

     
    public static func rules(
        action: ClashStructuredRule.Action,
        content: String,
        target: String,
        noResolve: Bool = false,
        src: Bool = false,
        additionalParams: [String] = [],
        runtimeProfile: ClashAppleRuntimeProfile
    ) -> Outcome {
        var rules: [String] = []
        for value in values(in: content) {
            let rule = ClashStructuredRule(
                action: action, content: value.text,
                target: target.trimmingCharacters(in: .whitespaces),
                noResolve: noResolve, src: src, additionalParams: additionalParams
            )
            if let reason = ClashStructuredRule.disallowReason(rule.rawValue, runtimeProfile: runtimeProfile) {
                return .refused(line: value.line, reason: reason)
            }
            rules.append(rule.rawValue)
        }
        return .rules(rules)
    }
}
