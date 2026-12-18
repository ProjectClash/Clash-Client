import Foundation

 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
 
enum UDPEgressDiagnosis {
     
     
    private static let refusal = "UDP is not supported"

     
     
    private static let quicSilence = "no recent network activity"

     
     
     
    static func explain(_ message: String, outbound: String) -> String? {
        let named = outbound.trimmingCharacters(in: .whitespacesAndNewlines)
        if message.contains(refusal) {
            return named.isEmpty
                ? "This node doesn’t support UDP. Choose another one and test again."
                : "\(named) does not carry UDP. HTTP and HTTPS proxies have no UDP transport at all, and Shadowsocks or Trojan lines can have it switched off. Pick a UDP-capable outbound and test again."
        }
        if message.contains(quicSilence) {
            return "No reply. This node probably doesn’t support UDP. Choose another one, or turn off HTTP/3 and test again."
        }
        return nil
    }

     
     
     
    static func presentable(_ message: String, outbound: String = "") -> String {
        explain(message, outbound: outbound) ?? message
    }
}
