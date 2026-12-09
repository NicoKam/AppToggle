import AppKit
import AppToggleCore
import Security

@MainActor func logStartupIdentity() {
    let bundle = Bundle.main
    var code: SecStaticCode?
    var information: CFDictionary?
    var mode = "unavailable"
    var fingerprint = "unavailable"
    if SecStaticCodeCreateWithPath(bundle.bundleURL as CFURL, [], &code) == errSecSuccess,
       let code,
       SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
       let dictionary = information as? [String: Any] {
        let certificates = dictionary[kSecCodeInfoCertificates as String] as? [SecCertificate] ?? []
        mode = certificates.isEmpty ? "ad-hoc-or-unsigned" : "certificate"
        if let unique = dictionary[kSecCodeInfoUnique as String] as? Data {
            fingerprint = unique.map { String(format: "%02x", $0) }.joined()
        }
    }
    let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
    AppLog.lifecycle.notice("application.start version=\(version, privacy: .public) build=\(build, privacy: .public) signing=\(mode, privacy: .public) code=\(fingerprint, privacy: .public) installed=\(bundle.bundleURL.path == "/Applications/AppToggle.app") path=\(bundle.bundleURL.path, privacy: .private)")
}
