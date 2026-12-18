import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
public enum ClashKernelRefusalHint {
     
     
     
     
     
     
     
     
     
     
     
    public static func nodeOrdinal(in sentence: String) -> Int? {
        var rest = sentence[...]
        while let range = rest.range(of: #"proxy "#) {
            defer { rest = rest[range.upperBound...] }
            if range.lowerBound > rest.startIndex {
                let before = rest[rest.index(before: range.lowerBound)]
                if before.isLetter || before == "-" || before == "_" { continue }
            }
            let digits = rest[range.upperBound...].prefix { $0.isASCII && $0.isNumber }
            guard !digits.isEmpty, rest[digits.endIndex...].first == ":",
                  let index = Int(digits), index < Int.max else { continue }
             
            return index + 1
        }
        return nil
    }

     
     
     
    public static func lines(for sentence: String, locale: Locale = .current) -> [String] {
         
         
         
         
         
         
         
         
        var lines: [String] = []
        if sentence.contains(#"invalid REALITY public key"#) {
            lines.append(ClashCopy.string(
                "This node’s public key is wrong. Ask your provider for the right one.",
                locale: locale
            ))
            lines.append(ClashCopy.string(
                "If your provider asks for post-quantum, turn on X25519 + ML-KEM-768 under More Fields › Reality for this node.",
                locale: locale
            ))
        }
        if let ordinal = nodeOrdinal(in: sentence) {
            lines.append(ClashCopy.format(
                "The problem is node %@ in this profile.",
                locale: locale, String(ordinal)
            ))
        }
        return lines
    }
}
