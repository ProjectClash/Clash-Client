import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
enum ProxyEditorCrossFieldRules {
    struct Violation: Equatable {
         
        let message: String
         
        let key: String
    }

     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
     
    static func violations(
        typeID: String,
        value: (String) -> String,
        nested: (String, String) -> String,
        hasObject: (String) -> Bool = { _ in false },
        list: (String) -> [String] = { _ in [] },
        elementLists: (String, String) -> [[String]] = { _, _ in [] },
        written: ((String) -> Bool?)? = nil
    ) -> [Violation] {
        var found: [Violation] = []
        func isWritten(_ key: String) -> Bool { written?(key) ?? !value(key).isEmpty }

         
         
         
        let securityContainers = [
            "reality-opts", "shadow-tls-opts", "restls-opts", "jls-opts",
            "tlsmirror-opts",
        ]
        let configuredSecurity = securityContainers.filter { hasObject($0) }

         
         
         
        if ["vmess", "vless"].contains(typeID),
           !configuredSecurity.isEmpty,
           value("tls") != "true" {
            found.append(Violation(
                message: "This security layer needs TLS. Turn TLS on, or remove the layer.",
                key: "tls"
            ))
        }

         
         
         
        if typeID == "vmess", ["kcp", "mkcp"].contains(value("network")) {
            let tcpOnly = ["shadow-tls-opts", "restls-opts", "jls-opts"]
            if let container = tcpOnly.first(where: { hasObject($0) }) {
                found.append(Violation(
                    message: "This layer only works over TCP. Choose another transport, or remove the layer.",
                    key: container
                ))
            }
        }

         
         
        if ["trojan", "anytls", "vmess", "vless"].contains(typeID),
           configuredSecurity.count > 1 {
            found.append(Violation(
                message: "Only one security layer can be used at a time. Remove the others.",
                key: configuredSecurity[1]
            ))
        }

         
         
         
        for (container, keys) in [
            ("reality-opts", ["public-key"]),
            ("jls-opts", ["username", "password"]),
        ] where hasObject(container) {
            if keys.contains(where: { nested(container, $0).isEmpty }) {
                found.append(Violation(
                    message: "This security layer is missing something it needs. Open its options and fill in every row.",
                    key: container
                ))
            }
        }

         
         
        if typeID == "trojan",
           nested("ss-opts", "enabled") == "true",
           nested("ss-opts", "password").isEmpty {
            found.append(Violation(
                message: "Enter a password for the Shadowsocks layer, or turn it off.",
                key: "ss-opts"
            ))
        }

         
         
         
         
         
         
         
        let keypairIsTLS = !["ssh", "wireguard", "masque"].contains(typeID)
        if keypairIsTLS,
           !value("certificate").isEmpty != !value("private-key").isEmpty {
            found.append(Violation(
                message: "Fill in both the certificate and the private key, or neither.",
                key: value("certificate").isEmpty ? "certificate" : "private-key"
            ))
        }

         
         
         
        if typeID == "openvpn" {
            let cert = value("cert"), key = value("key")
            if !cert.isEmpty != !key.isEmpty {
                found.append(Violation(
                    message: "Fill in both the certificate and the private key, or neither.",
                    key: cert.isEmpty ? "cert" : "key"
                ))
            } else if cert.isEmpty, value("username").isEmpty {
                found.append(Violation(
                     
                     
                     
                    message: "Fill in a certificate and private key, or a username.",
                    key: "username"
                ))
            }
        }

         
         
         
         
         
        if typeID == "trusttunnel" {
            let alpn = list("alpn")
            let usesQUIC = value("quic") == "true"
            let required = usesQUIC ? "h3" : "h2"
            if !alpn.isEmpty, !alpn.contains(required) {
                found.append(Violation(
                    message: usesQUIC
                        ? "With QUIC on, ALPN has to include h3. Add it, or clear ALPN."
                        : "ALPN has to include h2. Add it, clear ALPN, or turn on QUIC.",
                    key: "alpn"
                ))
            }
        }

         
        if typeID == "sudoku",
           let low = Int(value("padding-min")), let high = Int(value("padding-max")),
           high < low {
            found.append(Violation(
                message: "The maximum padding can’t be smaller than the minimum.",
                key: "padding-max"
            ))
        }

         
         
         
        if typeID == "sudoku", hasObject("httpmask"),
           !value("http-mask-mode").isEmpty || !value("http-mask-host").isEmpty {
            found.append(Violation(
                message: "HTTP masking is filled in twice. Keep either the options here or the separate rows.",
                key: "httpmask"
            ))
        }

         
         
        if typeID == "hysteria2",
           !value("obfs").isEmpty,
           value("obfs-password").isEmpty {
            found.append(Violation(
                message: "Enter a password for obfuscation, or turn it off.",
                key: "obfs-password"
            ))
        }

         
         
        if typeID == "snell", value("udp") == "true" {
            let version = Int(value("version")) ?? 1
            if version < 3 {
                found.append(Violation(
                    message: "Snell supports UDP from version 3. Choose a newer version, or turn off UDP.",
                    key: "version"
                ))
            }
        }

         
         
         
         
        if typeID == "hysteria2",
           !isWritten("port"), !isWritten("ports") {
            found.append(Violation(
                message: "Enter a port or port range.",
                key: "port"
            ))
        }

         
         
         
        if typeID == "wireguard", value("public-key").isEmpty,
           list("peers").isEmpty {
            found.append(Violation(
                message: "WireGuard needs the peer's public key.",
                key: "public-key"
            ))
        }

         
         
        if typeID == "masque", value("network") != "h3-l4proxy",
           value("ip").isEmpty, value("ipv6").isEmpty {
            found.append(Violation(
                message: "Enter a local address. IPv4 or IPv6 both work.",
                key: "ip"
            ))
        }

         
         
        if typeID == "gost-relay", value("port").isEmpty {
            found.append(Violation(
                message: "This proxy needs a port.", key: "port"
            ))
        }

         
         
        if typeID == "openvpn",
           !value("tls-auth").isEmpty, !value("tls-crypt").isEmpty {
            found.append(Violation(
                message: "Fill in either tls-auth or tls-crypt, not both.",
                key: "tls-crypt"
            ))
        }

         
         
        if typeID == "openvpn", !value("tls-crypt-v2").isEmpty,
           !value("tls-auth").isEmpty || !value("tls-crypt").isEmpty {
            found.append(Violation(
                message: "With tls-crypt-v2, leave tls-auth and tls-crypt empty.",
                key: "tls-crypt-v2"
            ))
        }

         
         
        if typeID == "ssh",
           !value("private-key-passphrase").isEmpty,
           value("private-key").isEmpty {
            found.append(Violation(
                message: "Enter the private key that goes with this passphrase.",
                key: "private-key"
            ))
        }

         
        if typeID == "masque", let timeout = Int(value("handshake-timeout")),
           timeout < 0 {
            found.append(Violation(
                message: "For the handshake timeout, enter 0 or more.",
                key: "handshake-timeout"
            ))
        }

         
        if typeID == "wireguard" {
            let reserved = list("reserved").joined(separator: ",")
            if !reserved.isEmpty {
                let parts = reserved
                    .split(whereSeparator: { ",[] ".contains($0) })
                    .filter { !$0.isEmpty }
                if parts.count != 3 {
                    found.append(Violation(
                        message: "Enter three numbers for Reserved, or clear it.",
                        key: "reserved"
                    ))
                }
            }
        }

         
         
         
        if typeID == "hysteria2" {
            let low = Int(value("obfs-min-packet-size")) ?? 0
            let high = Int(value("obfs-max-packet-size")) ?? 0
            if (low > 0 || high > 0), low <= 0 || high < low {
                found.append(Violation(
                    message: "For the obfuscation packet size, the minimum has to be above 0, and the maximum can’t be smaller.",
                    key: "obfs-max-packet-size"
                ))
            }
        }

         
         
         
        if typeID == "wireguard" {
            let allowed = elementLists("peers", "allowed-ips")
            if allowed.contains(where: { $0.isEmpty }) {
                found.append(Violation(
                    message: "Fill in allowed-ips for every WireGuard peer, or delete the ones you don’t use.",
                    key: "peers"
                ))
            }
            let reserved = elementLists("peers", "reserved")
            if reserved.contains(where: { !$0.isEmpty && $0.count != 3 }) {
                found.append(Violation(
                    message: "Enter three numbers for Reserved, or clear it.",
                    key: "peers"
                ))
            }
        }

         
         
         
         
         
        if typeID == "wireguard",
           value("ip").isEmpty, value("ipv6").isEmpty {
            found.append(Violation(
                message: "Enter a local address. IPv4 or IPv6 both work.",
                key: "ip"
            ))
        }

         
         
         
        if typeID == "ss", !value("plugin").isEmpty {
            let mode = nested("plugin-opts", "mode")
            let expected: [String]
            switch value("plugin") {
            case "obfs": expected = ["tls", "http"]
            case "v2ray-plugin", "gost-plugin": expected = ["websocket"]
            default: expected = []
            }
            if !expected.isEmpty, !expected.contains(mode) {
                found.append(Violation(
                    message: mode.isEmpty
                        ? "Choose a mode for the plugin in plugin-opts."
                        : "This plugin can’t use that mode. Choose another one in plugin-opts.",
                    key: "plugin-opts"
                ))
            }
            found.append(contentsOf: obfsRequirements(
                dialect: value("plugin"),
                container: "plugin-opts",
                nested: nested
            ))
        }

         
         
         
        if typeID == "snell" {
            found.append(contentsOf: obfsRequirements(
                dialect: nested("obfs-opts", "mode"),
                container: "obfs-opts",
                nested: nested
            ))
        }

         
         
         
         
         

         
         
         
         
         
         
         
        if typeID == "mieru" {
            let port = isWritten("port")
            let range = isWritten("port-range")
            if !port, !range {
                found.append(Violation(
                    message: "Enter a port or port range.",
                    key: "port"
                ))
            } else if port, range {
                found.append(Violation(
                    message: "Fill in either the port or the port range, not both.",
                    key: "port-range"
                ))
            }
        }

        return found
    }

     
     
     
     
     
    private static func obfsRequirements(
        dialect: String,
        container: String,
        nested: (String, String) -> String
    ) -> [Violation] {
         
         
         
         
        let required: [String]
        let message: String
        switch dialect {
         
        case "shadow-tls":
            required = ["host"]
            message = "Fill in host in the obfuscation options."
         
        case "restls":
            required = ["password", "host", "version-hint"]
            message = "Fill in password, host, and version-hint in the obfuscation options."
         
        case "jls":
            required = ["host", "username", "password"]
            message = "Fill in host, username, and password in the obfuscation options."
        default:
            return []
        }
        guard required.contains(where: { nested(container, $0).isEmpty })
        else { return [] }
        return [Violation(message: message, key: container)]
    }
}
