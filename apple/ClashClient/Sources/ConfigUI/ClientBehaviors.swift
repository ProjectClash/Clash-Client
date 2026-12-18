import Darwin
import Foundation

 
 
 
 
 
enum NodeSwitchSettings {
    static let key = ClashConnectionsOnSwitch.key

    static var appGroupDefaults: UserDefaults {
        UserDefaults(suiteName: ClashAppIdentifiers.defaultsSuite) ?? .standard
    }

    static func autoCloseOnSwitch(from defaults: UserDefaults = appGroupDefaults) -> Bool {
        ClashConnectionsOnSwitch.isOn(in: defaults)
    }

    static func setAutoCloseOnSwitch(_ enabled: Bool,
                                     in defaults: UserDefaults = appGroupDefaults) {
        defaults.set(enabled, forKey: key)
    }
}

 
 
enum IntranetAddress {
    static func current() -> String? {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return nil }
        defer { freeifaddrs(pointer) }

        var fallback: String?
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = entry.pointee
            guard let addr = interface.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_INET),
                  (Int32(interface.ifa_flags) & IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                              &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let name = String(cString: interface.ifa_name)
            let address = String(cString: host)
            if name == "en0" { return address }
            if fallback == nil, !name.hasPrefix("utun") { fallback = address }
        }
        return fallback
    }
}

 
 
 
 
 
 
enum STUNBlockSettings {
    static let key = "client.blockSTUN"
    static let rule = "PROTOCOL,STUN,REJECT"

     
     
     
    struct NotCarried: Error, Equatable {
        let reason: String
    }

    static func isBlocked(from defaults: UserDefaults = UDPFallbackSettings.appGroupDefaults) -> Bool {
        defaults.bool(forKey: key)
    }

    static func setBlocked(_ blocked: Bool, in defaults: UserDefaults = UDPFallbackSettings.appGroupDefaults) {
        defaults.set(blocked, forKey: key)
    }

     
     
    static func prependRules(_ moduleRules: [String]?, blocked: Bool) -> [String]? {
         
         
        blocked ? [rule] + (moduleRules ?? []) : moduleRules
    }

     
     
     
    static let everyModeKey = "x-clash-every-mode-rules"

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    static func carryEveryModeRule(_ blocked: Bool, into yaml: inout String) throws {
        guard blocked else { return }
        yaml.makeContiguousUTF8()
        if let lines = TopLevelYAMLSections.keyLines(of: yaml) {
            let index = lines.firstIndex { $0.key == everyModeKey }
            let edit = yaml.withUTF8 { bytes in
                everyModeEdit(bytes, section: index.map {
                    (lines[$0].offset, $0 + 1 < lines.count ? lines[$0 + 1].offset : bytes.count)
                })
            }
            switch edit {
            case .written:
                return
            case .replace(let range, let text):
                yaml = yaml.withUTF8 { bytes in
                    String(decoding: UnsafeBufferPointer(rebasing: bytes[..<range.lowerBound]), as: UTF8.self)
                        + text
                        + String(decoding: UnsafeBufferPointer(rebasing: bytes[range.upperBound...]), as: UTF8.self)
                }
                return
            case .unread:
                break
            }
        }
         
         
         
         
         
         
         
        let root: [String: Any]?
        do {
            root = try ConfigTransforms.foundationRoot(ofYAML: yaml, omitting: ConfigTransforms.nodesAndRules)
        } catch {
            throw NotCarried(reason: Self.reason(of: error))
        }
        var written: [String] = []
        switch root?[everyModeKey] {
        case nil, is NSNull:
            break
        case let entries as [Any]:
            for (index, entry) in entries.enumerated() {
                if let text = entry as? String {
                    written.append(text)
                } else if let number = entry as? NSNumber {
                    written.append(number.stringValue)
                } else if entry is NSNull {
                    continue
                } else {
                    throw NotCarried(reason: "\(everyModeKey)[\(index)]: not a rule")
                }
            }
        default:
            throw NotCarried(reason: "\(everyModeKey): not a list")
        }
        guard written.first != rule else { return }
        let patch = OrderedJSON.object([("patch", .object([(everyModeKey, .array(([rule] + written).map { .string($0) }))]))])
        do {
            yaml = try ConfigTransforms.mergeOverride(raw: yaml, overrideJSON: patch.serialized())
        } catch {
            throw NotCarried(reason: Self.reason(of: error))
        }
    }

     
     
    private static func reason(of error: Error) -> String {
        if case .invalidConfiguration(let reason)? = error as? ConfigTransformsError { return reason }
        return error.localizedDescription
    }

     
    private enum EveryModeEdit {
         
        case written
         
        case replace(Range<Int>, String)
         
        case unread
    }

    private static func everyModeEdit(_ bytes: UnsafeBufferPointer<UInt8>,
                                      section: (start: Int, end: Int)?) -> EveryModeEdit {
        let lf = UInt8(ascii: "\n"), cr = UInt8(ascii: "\r"), space = UInt8(ascii: " "), tab = UInt8(ascii: "\t")
        let hash = UInt8(ascii: "#")
        func ending(at newline: Int) -> String { newline > 0 && bytes[newline - 1] == cr ? "\r\n" : "\n" }
        func matches(_ text: String, at offset: Int) -> Bool {
            let utf8 = Array(text.utf8)
            return offset + utf8.count <= bytes.count && bytes[offset..<offset + utf8.count].elementsEqual(utf8)
        }
        let textEnding = bytes.firstIndex(of: lf).map(ending(at:)) ?? "\n"
        let quoted = "\"" + rule + "\""
         
        guard let (start, end) = section else {
            let separator = bytes.isEmpty || bytes.last == lf ? "" : textEnding
            return .replace(bytes.count..<bytes.count,
                            separator + everyModeKey + ":" + textEnding + "  - " + rule + textEnding)
        }
         
        let key = Array(everyModeKey.utf8)
        guard bytes[start...].starts(with: key), start + key.count < end, bytes[start + key.count] == UInt8(ascii: ":") else {
            return .unread
        }
        let colon = start + key.count
        var lineEnd = start
        while lineEnd < end, bytes[lineEnd] != lf { lineEnd += 1 }
        var contentEnd = lineEnd
        if contentEnd > start, bytes[contentEnd - 1] == cr { contentEnd -= 1 }
        let newline = lineEnd < bytes.count ? ending(at: lineEnd) : textEnding
        func flowEdit(at bracket: Int) -> EveryModeEdit {
            let first = bracket + 1
            if matches(quoted, at: first) { return .written }
            var next = first
            while next < end, [space, tab, cr, lf].contains(bytes[next]) { next += 1 }
            return .replace(first..<first, next < end && bytes[next] == UInt8(ascii: "]") ? quoted : quoted + ", ")
        }
        var value = colon + 1
        while value < contentEnd, bytes[value] == space || bytes[value] == tab { value += 1 }
        if value < contentEnd, bytes[value] != hash {
             
             
             
            if bytes[value] == UInt8(ascii: "[") { return flowEdit(at: value) }
            var token = value
            while token < contentEnd, bytes[token] != space, bytes[token] != tab { token += 1 }
            let word = String(decoding: UnsafeBufferPointer(rebasing: bytes[value..<token]), as: UTF8.self)
            var rest = token
            while rest < contentEnd, bytes[rest] == space || bytes[rest] == tab { rest += 1 }
            guard ["null", "Null", "NULL", "~"].contains(word), rest == contentEnd || bytes[rest] == hash else {
                return .unread
            }
            let comment = String(decoding: UnsafeBufferPointer(rebasing: bytes[token..<contentEnd]), as: UTF8.self)
            return .replace(colon + 1..<contentEnd, comment + newline + "  - " + rule)
        }
         
        var indent: [UInt8] = []
        var line = lineEnd + 1
        while line < end {
            var first = line
            while first < end, bytes[first] == space { first += 1 }
            var next = first
            while next < end, bytes[next] != lf { next += 1 }
            if first < end, bytes[first] != lf, bytes[first] != cr, bytes[first] != hash {
                if bytes[first] == UInt8(ascii: "[") { return flowEdit(at: first) }
                guard bytes[first] == UInt8(ascii: "-") else { return .unread }
                indent = Array(bytes[line..<first])
                break
            }
            line = next + 1
        }
         
         
        var present = contentEnd
        if matches(newline, at: present) {
            present += newline.utf8.count
            while present < end, bytes[present] == space { present += 1 }
            let item = "- " + rule
            if matches(item, at: present) {
                let after = present + item.utf8.count
                if after == bytes.count || bytes[after] == lf || bytes[after] == cr { return .written }
            }
        }
        return .replace(contentEnd..<contentEnd, newline + String(decoding: indent, as: UTF8.self) + "- " + rule)
    }
}

 
 
 
 
enum UDPFallbackSettings {
    static let key = "udp.fallbackPolicy"

     
     
     
     
    static let fallbackDefault: UDPFallbackPolicy = .off

    static var appGroupDefaults: UserDefaults {
        UserDefaults(suiteName: ClashAppIdentifiers.defaultsSuite) ?? .standard
    }

     
     
    static func policy(
        from defaults: UserDefaults = appGroupDefaults
    ) -> UDPFallbackPolicy {
        guard let raw = defaults.string(forKey: key),
              let parsed = UDPFallbackPolicy(rawValue: raw)
        else { return fallbackDefault }
        return parsed
    }

    static func setPolicy(
        _ policy: UDPFallbackPolicy,
        in defaults: UserDefaults = appGroupDefaults
    ) {
        defaults.set(policy.rawValue, forKey: key)
    }

     
    static func resolved(
        profile: UDPFallbackPolicy?,
        global: UDPFallbackPolicy
    ) -> UDPFallbackPolicy {
        profile ?? global
    }
}
