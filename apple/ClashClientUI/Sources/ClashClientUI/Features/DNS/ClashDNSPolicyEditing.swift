#if os(macOS)
import Foundation

extension ClashDNSPolicyKey {
    /// A policy expression is not necessarily a hostname. Only seed exact matches.
    public static func queryHost(_ input: String) -> String? {
        let host = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard host.utf8.count <= 253, host.contains("."), !ClashDNSBootstrapAddress.isPlainIP(host),
              host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ label in
                  !label.isEmpty && label.utf8.count <= 63 && label.first != "-" && label.last != "-"
                      && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
              })
        else { return nil }
        return host
    }

    public static func editError(
        for key: String, replacing index: Int, in entries: [ClashDNSPolicyEntry],
        ruleProviders: ClashDNSRuleProviders = .unknown
    ) -> ClashDisplayText? {
        if let reason = rejectionReason(key, ruleProviders: ruleProviders) { return reason }
        guard entries.indices.contains(index) else {
            return .copy("This DNS policy has changed. Reopen the editor.")
        }
        if ClashDNSPolicyMatchKind.split(entries[index].key).kind != ClashDNSPolicyMatchKind.split(key).kind {
            return .format("%@ is not a valid domain.", [key])
        }
        let canonical = comparisonKey(key)
        if entries.indices.contains(where: { $0 != index && comparisonKey(entries[$0].key) == canonical }) {
            return .copy("This match is already used by another DNS policy.")
        }
        return nil
    }

    private static func comparisonKey(_ key: String) -> String {
        let match = ClashDNSPolicyMatchKind.split(key)
        // Provider identifiers can be case-sensitive.
        return ClashDNSPolicyMatchKind.key(
            kind: match.kind, value: match.kind == .ruleSet ? match.value : match.value.lowercased()
        )
    }
}

extension ClashIdentifiedRows {
    mutating func movePolicy(
        _ source: UUID, relativeTo target: UUID, after: Bool, in entries: inout [ClashDNSPolicyEntry]
    ) {
        guard source != target, let from = index(of: source), let to = index(of: target),
              entries.indices.contains(from), entries.indices.contains(to) else { return }
        move(fromOffsets: IndexSet(integer: from), toOffset: to + (after ? 1 : 0), in: &entries)
    }
}
#endif
