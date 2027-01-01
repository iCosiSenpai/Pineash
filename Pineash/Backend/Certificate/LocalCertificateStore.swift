//
//  LocalCertificateStore.swift
//  Pineash
//

import Foundation
import KeychainAccess

/// Owns this device's local certificate authority and knows whether iOS
/// trusts it yet.
@Observable
@MainActor
final class LocalCertificateStore {
    static let this = LocalCertificateStore()

    enum Status: Equatable {
        case unknown
        case notInstalled
        /// Installed, but still off in Certificate Trust Settings.
        case notEnabled
        case trusted
    }

    private(set) var status: Status = .unknown
    private(set) var sharedAuthorities: [SharedAuthority] = []
    /// The user removed one while the app was running.
    private(set) var didRemoveSharedAuthority = false
    private(set) var displayName = ""

    private static let key = "LocalTLSIdentity"

    /// Bound to this device and, unlike accounts, never synced through iCloud.
    private let keychain = Keychain(service: "wiki.qaq.Asspp.LocalCertificate")
        .synchronizable(false)
        .accessibility(.afterFirstUnlockThisDeviceOnly)

    private var cached: LocalTLSIdentity?

    private init() {}

    func identity() throws -> LocalTLSIdentity {
        var identity = try cached ?? stored()
        if let current = identity, !LocalCertificateIssuer.isAuthorityUsable(current) {
            logger.warning("local certificate authority is unusable, creating a new one")
            identity = nil
        }
        if var current = identity {
            if LocalCertificateIssuer.needsServerRenewal(current) {
                logger.info("renewing local server certificate")
                try LocalCertificateIssuer.renewServerCertificate(of: &current)
                try save(current)
            }
            remember(current)
            return current
        }
        logger.info("creating a local certificate authority for this device")
        let created = try LocalCertificateIssuer.makeIdentity()
        try save(created)
        remember(created)
        return created
    }

    /// Replaces the authority. The user has to trust the new certificate again.
    func regenerate() throws {
        let created = try LocalCertificateIssuer.makeIdentity()
        try save(created)
        remember(created)
        status = .notInstalled
    }

    func refreshStatus() async {
        let shared = await CertificateTrust.trustedSharedAuthorities()
        didRemoveSharedAuthority = shared.isEmpty && (didRemoveSharedAuthority || !sharedAuthorities.isEmpty)
        sharedAuthorities = shared
        guard let identity = try? identity() else {
            status = .notInstalled
            return
        }
        let current: Status = if await CertificateTrust.isTrusted(identity, host: LocalCertificateIssuer.publicHost) {
            .trusted
        } else if await CertificateTrust.isInstalled(identity) {
            .notEnabled
        } else {
            .notInstalled
        }
        if status != current {
            logger.info("local certificate: \(current)")
            status = current
        }
    }

    private func remember(_ identity: LocalTLSIdentity) {
        cached = identity
        let name = LocalCertificateIssuer.displayName(of: identity.authorityCertificate) ?? ""
        if name != displayName {
            displayName = name
        }
    }

    private func stored() throws -> LocalTLSIdentity? {
        try keychain.getData(Self.key).flatMap { try? JSONDecoder().decode(LocalTLSIdentity.self, from: $0) }
    }

    private func save(_ identity: LocalTLSIdentity) throws {
        try keychain.set(JSONEncoder().encode(identity), key: Self.key)
    }
}
