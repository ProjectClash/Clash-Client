import Foundation

 
 
 
 
 
 
 
public enum ClashGeoSiteAttributes {
     
     
     
     
    public static func typedValue(_ query: String, catalogue: [String]) -> String? {
        let typed = query.trimmingCharacters(in: .whitespaces)
        guard let at = typed.firstIndex(of: "@") else { return nil }
        let category = typed[..<at].lowercased()
        let attributes = typed[typed.index(after: at)...]
            .split(separator: "@", omittingEmptySubsequences: false)
            .map { $0.lowercased() }
         
         
         
        guard !attributes.isEmpty, attributes.allSatisfy(isAttribute),
              let listed = catalogue.first(where: { $0.lowercased() == category })
        else { return nil }
        return ([listed] + attributes).joined(separator: "@")
    }

     
     
     
    public static func catalogue(_ values: [String], keeping written: [String]) -> [String] {
        let listed = Set(values.map { $0.lowercased() })
        var under: [String: [String]] = [:]
        for value in written {
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            let folded = trimmed.lowercased()
            guard !listed.contains(folded),
                  typedValue(trimmed, catalogue: values) != nil,
                  let at = folded.firstIndex(of: "@")
            else { continue }
            let category = String(folded[..<at])
            if under[category]?.contains(where: { $0.lowercased() == folded }) != true {
                under[category, default: []].append(trimmed)
            }
        }
        guard !under.isEmpty else { return values }
        var rows: [String] = []
        rows.reserveCapacity(values.count + under.count)
        for value in values {
            rows.append(value)
            if let kept = under.removeValue(forKey: value.lowercased()) {
                rows.append(contentsOf: kept)
            }
        }
        return rows
    }

     
     
    public static func rows(_ matches: [String], query: String, catalogue: [String]) -> [String] {
        guard let typed = typedValue(query, catalogue: catalogue),
              !matches.contains(where: { $0.lowercased() == typed.lowercased() })
        else { return matches }
        return [typed] + matches
    }

    private static func isAttribute(_ part: String) -> Bool {
        !part.isEmpty && part.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || "-_!.".unicodeScalars.contains(scalar)
        }
    }
}
