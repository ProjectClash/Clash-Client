import Foundation

 
 
 
 
 
 
 
 
public enum AuthoredText: Hashable, Codable, Sendable {
     
    case app(String, arguments: [String] = [])
     
    case verbatim(String)

     
     
     
     
     
    public init(from decoder: Decoder) throws {
        switch try Stored(from: decoder) {
        case .app(let key, let arguments):
            let now = Self.keySaidNow(key)
             
            let blanks = now.components(separatedBy: "%@").count - 1
            self = .app(now, arguments: now == key ? arguments : Array(arguments.prefix(blanks)))
        case .verbatim(let text):
            self = .verbatim(text)
        }
    }

     
    private enum Stored: Decodable {
        case app(String, arguments: [String] = [])
        case verbatim(String)
    }

     
     
    public static func keySaidNow(_ key: String) -> String { keysUntil1218[key] ?? key }

     
     
    static let keysUntil1218: [String: String] = [
        #"%@ isn't affected by modules."#:
            "Modules don’t work on %@.",
        #"A certificate can't be made for %@, so modules don't reach it."#:
            "Modules don’t work on %@.",
        #"A proxy in the current configuration is named “%@”, so HTTPS Decryption is off; rename that proxy to turn HTTPS Decryption back on."#:
            "HTTPS Decryption is off because a proxy in this profile is named “%@”. Rename that proxy to fix this.",
        #"Clash couldn't add what modules need to your configuration's “%@”, so they may not work in some apps; choose On in its menu, not Follow profile, and save."#:
            "Modules may not work in some apps. In the menu for “%@”, choose On, not Follow profile, and save.",
        #"Clash doesn't use a system proxy, so this compatibility mode was skipped."#:
            "Clash doesn’t need this setting, so it was skipped.",
        #"Configuration validation failed: %@"#:
            "This profile can’t be used: %@",
        #"Modules cannot be used with this configuration, so it runs without them."#:
            "Modules don’t work with this profile. Everything else works as usual.",
        #"Once the certificate is installed and trusted, the rewrites and scripts in your modules work on HTTPS sites."#:
            "Install and trust the certificate, and your modules work on HTTPS sites too.",
        #"One module's rewrites, scripts and some rules weren't loaded: that module alone needs more memory than is available."#:
            "One module is too large for this device, so only some of its rules work.",
        #"One module's rewrites, scripts and some rules weren't loaded: the modules that are on need more memory together than is available. Turn a few others off and it will load."#:
            "Too many modules are on, so one of them works only partly. Turn off a few others to fix this.",
        #"Rewrites and scripts can't work with how this configuration is written, so only the rules in your modules work; Clash can't change this."#:
            "With this profile, only the rules in your modules work. Rewrites and scripts don’t.",
        #"Rules that match a web address can only block, so this one was skipped."#:
            "A rule for a web address can’t choose where traffic goes, so this one was skipped.",
        #"The catch-all rule comes from your configuration, so this line was skipped."#:
            "The last rule always comes from your profile, so this line was skipped.",
        #"The configuration changed meanwhile; %@ was not updated."#:
            "%@ wasn’t updated because the profile just changed. Try again.",
        #"The download is too large (at least %@ bytes)."#:
            "This file is too large, so it wasn’t saved.",
        #"The download safety limit is invalid."#:
            "That didn’t work. Try again.",
        #"The rewrites, scripts and some rules of “%@” weren't loaded: the modules that are on need more memory together than is available. Turn a few others off and it will load."#:
            "Too many modules are on, so “%@” works only partly. Turn off a few others to fix this.",
        #"The rewrites, scripts and some rules of “%@” weren't loaded: this module alone needs more memory than is available."#:
            "“%@” is too large for this device, so only some of its rules work.",
        #"The server returned HTTP %@"#:
            "The link didn’t open (HTTP %@)",
        #"The server returned an invalid response."#:
            "The link didn’t open. Check it, then try again.",
        #"This configuration is written in an unusual way, so modules cannot take effect."#:
            "Modules don’t work with this profile. Everything else works as usual.",
        #"This configuration was exported from Clash, so modules cannot take effect."#:
            "This profile was exported from Clash, so modules don’t work with it. Import the original one instead.",
        #"This configuration was exported from Clash, so only the rules in your modules work; import the original configuration to use rewrites and scripts too."#:
            "This profile was exported from Clash, so only the rules in your modules work. Import the original one to use everything.",
        #"This configuration's DNS Mode isn't Fake IP, so modules sometimes don't work on some sites. Set DNS Mode to “Fake IP (fake-ip)” in the configuration to avoid this."#:
            "Modules may not work on some sites. To fix this, set DNS Mode to “Fake IP (fake-ip)” in the profile.",
        #"This line doesn't work in the app it was written for either, so it was skipped."#:
            "This line has no effect, so it was skipped.",
        #"This script couldn't be downloaded: the server couldn't be reached."#:
            "This script couldn’t be downloaded. Check your network and try again.",
        #"This script couldn't be downloaded: the server returned HTTP %@."#:
            "This script couldn’t be downloaded because the link didn’t open (HTTP %@).",
        #"the core could not read this rule set"#:
            "this rule set can’t be used",
        #"this provider could not be decrypted with the configuration's key"#:
            "the key is wrong, so these nodes can’t be opened",
        #"this provider could not be decrypted with the configuration's key: %@"#:
            "the key is wrong, so these nodes can’t be opened: %@",
        #"this provider is encrypted and the configuration has no key for it"#:
            "this one is encrypted, and the profile has no key for it",
        #"this provider's header cannot be sent as written"#:
            "the headers set for this link can’t be used",
    ]

     
    public var englishText: String {
        switch self {
        case .verbatim(let text): return text
        case .app(let key, let arguments):
            var line = key
            for argument in arguments {
                guard let range = line.range(of: "%@") else { break }
                line.replaceSubrange(range, with: argument)
            }
            return line
        }
    }
}
