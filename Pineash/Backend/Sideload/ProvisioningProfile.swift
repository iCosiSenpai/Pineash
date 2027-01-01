//
//  ProvisioningProfile.swift
//  Pineash
//

#if os(macOS)
    import CryptoKit
    import Foundation
    import Security

    /// Apple's permission to run apps of one team on given devices. Xcode
    /// creates and renews these on its own.
    struct ProvisioningProfile: Hashable, Sendable {
        let file: Data
        let name: String
        let teamID: String
        let teamName: String
        let expirationDate: Date
        let devices: Set<String>
        let certificates: Set<Data>
        /// What precedes the bundle ID, usually the team.
        let prefix: String
        /// A bundle ID, or a pattern ending in `*`.
        let bundlePattern: String
        let allowsLaunchFromMac: Bool
        private let entitlementsData: Data

        var entitlements: [String: Any] {
            PropertyList.parse(entitlementsData) ?? [:]
        }

        var isWildcard: Bool {
            bundlePattern.hasSuffix("*")
        }

        init?(file: Data) {
            guard let content = Self.content(of: file), let plist = PropertyList.parse(content) else { return nil }
            self.init(plist: plist, file: file)
        }

        init?(plist: [String: Any], file: Data = Data()) {
            guard let entitlements = plist["Entitlements"] as? [String: Any],
                  let identifier = entitlements["application-identifier"] as? String,
                  let dot = identifier.firstIndex(of: "."),
                  let team = (plist["TeamIdentifier"] as? [String])?.first,
                  let expirationDate = plist["ExpirationDate"] as? Date,
                  let data = try? PropertyListSerialization.data(fromPropertyList: entitlements, format: .binary, options: 0)
            else { return nil }
            self.file = file
            name = plist["Name"] as? String ?? identifier
            teamID = team
            teamName = plist["TeamName"] as? String ?? team
            self.expirationDate = expirationDate
            devices = Set(plist["ProvisionedDevices"] as? [String] ?? [])
            certificates = Set(plist["DeveloperCertificates"] as? [Data] ?? [])
            prefix = String(identifier[..<dot])
            bundlePattern = String(identifier[identifier.index(after: dot)...])
            allowsLaunchFromMac = entitlements["get-task-allow"] as? Bool ?? false
            entitlementsData = data
        }

        func covers(_ bundleID: String) -> Bool {
            isWildcard ? bundleID.hasPrefix(bundlePattern.dropLast()) : bundleID == bundlePattern
        }

        /// Profiles Xcode keeps on this Mac.
        static func installed() -> [ProvisioningProfile] {
            guard let home = getpwuid(getuid()).map({ URL(filePath: String(cString: $0.pointee.pw_dir)) }) else { return [] }
            return ["Library/Developer/Xcode/UserData/Provisioning Profiles", "Library/MobileDevice/Provisioning Profiles"]
                .flatMap { folder in
                    (try? FileManager.default.contentsOfDirectory(at: home.appending(path: folder), includingPropertiesForKeys: nil)) ?? []
                }
                .filter { $0.pathExtension == "mobileprovision" }
                .compactMap { (try? Data(contentsOf: $0)).flatMap(ProvisioningProfile.init(file:)) }
        }

        /// A profile is a property list inside a signed message.
        private static func content(of file: Data) -> Data? {
            var decoder: CMSDecoder?
            guard CMSDecoderCreate(&decoder) == errSecSuccess, let decoder else { return nil }
            let status = file.withUnsafeBytes { bytes in
                bytes.baseAddress.map { CMSDecoderUpdateMessage(decoder, $0, bytes.count) } ?? errSecParam
            }
            var content: CFData?
            guard status == errSecSuccess,
                  CMSDecoderFinalizeMessage(decoder) == errSecSuccess,
                  CMSDecoderCopyContent(decoder, &content) == errSecSuccess
            else { return nil }
            return content as Data?
        }
    }

    /// A certificate whose private key is in this Mac's keychain.
    struct SigningIdentity: Hashable, Sendable {
        let name: String
        let certificate: Data
        let fingerprint: String

        static func available(at date: Date = .now) -> [SigningIdentity] {
            let query: [CFString: Any] = [
                kSecClass: kSecClassIdentity,
                kSecMatchLimit: kSecMatchLimitAll,
                kSecReturnRef: true,
            ]
            var result: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let identities = result as? [SecIdentity]
            else { return [] }
            return identities.compactMap { identity in
                var certificate: SecCertificate?
                guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else { return nil }
                if let expiration = SecCertificateCopyNotValidAfterDate(certificate) as Date?, expiration < date {
                    return nil
                }
                let data = SecCertificateCopyData(certificate) as Data
                return SigningIdentity(
                    name: SecCertificateCopySubjectSummary(certificate) as String? ?? "",
                    certificate: data,
                    fingerprint: Insecure.SHA1.hash(data: data).map { String(format: "%02X", $0) }.joined(),
                )
            }
        }
    }
#endif
