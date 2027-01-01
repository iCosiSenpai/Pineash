//
//  SigningPlan.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// Which certificate and profiles sign an app and its extensions.
    struct SigningPlan: Hashable, Sendable {
        let identity: SigningIdentity
        let profile: ProvisioningProfile
        /// By bundle ID. Extensions missing here cannot run and are left out.
        let extensionProfiles: [String: ProvisioningProfile]

        /// The day the app stops opening unless it is signed again.
        var expirationDate: Date {
            ([profile] + extensionProfiles.values).map(\.expirationDate).min() ?? profile.expirationDate
        }

        /// Picks what lasts longest among everything that works on the device.
        /// A profile made for exactly this app comes first: it may allow
        /// features a generic one does not.
        static func make(
            bundleID: String,
            extensionIDs: [String] = [],
            deviceUDID: String,
            profiles: [ProvisioningProfile],
            identities: [SigningIdentity],
            date: Date = .now,
        ) -> SigningPlan? {
            let usable = profiles.filter {
                $0.allowsLaunchFromMac && $0.expirationDate > date && $0.devices.contains(deviceUDID)
            }
            func best(for id: String, signedBy identity: SigningIdentity?) -> ProvisioningProfile? {
                usable
                    .filter { profile in
                        profile.covers(id) && (identity.map { profile.certificates.contains($0.certificate) }
                            ?? identities.contains { profile.certificates.contains($0.certificate) })
                    }
                    .max { lhs, rhs in
                        lhs.isWildcard == rhs.isWildcard ? lhs.expirationDate < rhs.expirationDate : lhs.isWildcard
                    }
            }
            guard let profile = best(for: bundleID, signedBy: nil),
                  let identity = identities.first(where: { profile.certificates.contains($0.certificate) })
            else { return nil }
            var extensionProfiles: [String: ProvisioningProfile] = [:]
            for id in extensionIDs {
                extensionProfiles[id] = best(for: id, signedBy: identity)
            }
            return SigningPlan(identity: identity, profile: profile, extensionProfiles: extensionProfiles)
        }

        @concurrent
        static func find(bundleID: String, extensionIDs: [String] = [], deviceUDID: String) async -> SigningPlan? {
            make(
                bundleID: bundleID,
                extensionIDs: extensionIDs,
                deviceUDID: deviceUDID,
                profiles: ProvisioningProfile.installed(),
                identities: SigningIdentity.available(),
            )
        }
    }

    /// What a signed app may do: whatever it asked for, as far as the profile
    /// allows it.
    struct SigningEntitlements {
        private(set) var granted: [String: Any]
        /// Features the app asked for and will not have.
        private(set) var missing: Set<AppFeature>

        init(requested: [String: Any], profile: ProvisioningProfile, bundleID: String) {
            let allowed = profile.entitlements
            let identifier = "\(profile.prefix).\(bundleID)"
            granted = [
                "application-identifier": identifier,
                "com.apple.developer.team-identifier": profile.teamID,
                "get-task-allow": profile.allowsLaunchFromMac,
                "keychain-access-groups": Self.keychainGroups(requested["keychain-access-groups"], prefix: profile.prefix, fallback: identifier),
            ]
            missing = []
            for (key, value) in requested where granted[key] == nil {
                if let permitted = Self.permitted(value, by: allowed[key]) {
                    granted[key] = permitted
                } else if let feature = AppFeature(entitlement: key) {
                    missing.insert(feature)
                }
            }
        }

        /// Groups named after the original team move to the new one.
        private static func keychainGroups(_ requested: Any?, prefix: String, fallback: String) -> [String] {
            let moved = (requested as? [String] ?? []).compactMap { group in
                group.firstIndex(of: ".").map { prefix + group[$0...] }
            }
            return moved.contains(fallback) ? moved : [fallback] + moved
        }

        private static func permitted(_ value: Any, by allowed: Any?) -> Any? {
            guard let allowed else { return nil }
            guard let requested = value as? [String] else {
                // Environments such as push's "development" follow the profile.
                return allowed
            }
            guard let list = allowed as? [String] else { return allowed as? String == "*" ? requested : nil }
            let common = requested.filter(list.contains)
            return common.isEmpty ? nil : common
        }
    }

    /// Features that need Apple's approval, named for the user.
    enum AppFeature: String, CaseIterable, Comparable {
        case notifications
        case iCloud
        case sharedData
        case websiteLinks
        case signInWithApple
        case health
        case home
        case vpn
        case nfc
        case siri
        case wallet
        case carPlay

        init?(entitlement: String) {
            switch entitlement {
            case "aps-environment": self = .notifications
            case "com.apple.security.application-groups": self = .sharedData
            case "com.apple.developer.associated-domains": self = .websiteLinks
            case "com.apple.developer.applesignin": self = .signInWithApple
            case "com.apple.developer.healthkit": self = .health
            case "com.apple.developer.homekit": self = .home
            case "com.apple.developer.networking.networkextension", "com.apple.developer.networking.vpn.api": self = .vpn
            case "com.apple.developer.nfc.readersession.formats": self = .nfc
            case "com.apple.developer.siri": self = .siri
            case "com.apple.developer.in-app-payments", "com.apple.developer.pass-type-identifiers": self = .wallet
            case let key where key.hasPrefix("com.apple.developer.icloud") || key.hasPrefix("com.apple.developer.ubiquity"): self = .iCloud
            case let key where key.hasPrefix("com.apple.developer.carplay"): self = .carPlay
            default: return nil
            }
        }

        static func < (lhs: AppFeature, rhs: AppFeature) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var title: String {
            switch self {
            case .notifications: String(localized: "push notifications")
            case .iCloud: "iCloud"
            case .sharedData: String(localized: "data shared with widgets and extensions")
            case .websiteLinks: String(localized: "links opened from websites")
            case .signInWithApple: String(localized: "Sign in with Apple")
            case .health: String(localized: "Health")
            case .home: String(localized: "Home accessories")
            case .vpn: "VPN"
            case .nfc: "NFC"
            case .siri: "Siri"
            case .wallet: String(localized: "Wallet and Apple Pay")
            case .carPlay: "CarPlay"
            }
        }
    }
#endif
