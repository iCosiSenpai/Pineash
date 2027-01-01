//
//  CertificateTrust.swift
//  Pineash
//

import Foundation
import Security

enum CertificateTrust {
    /// Whether this device accepts the local installer's HTTPS certificate,
    /// which is only true once the user installed and enabled the authority.
    /// `anchors` replaces the system trust store in tests.
    @concurrent
    static func isTrusted(_ identity: LocalTLSIdentity, host: String, anchors: [Data]? = nil) async -> Bool {
        evaluate(
            chain: [identity.serverCertificate, identity.authorityCertificate],
            policy: SecPolicyCreateSSL(true, host as CFString),
            anchors: anchors,
        )
    }

    /// Whether the authority is among the device's certificates. iOS installs
    /// one without trusting it for HTTPS: that takes a second switch, and only
    /// the generic policy tells the two cases apart.
    @concurrent
    static func isInstalled(_ identity: LocalTLSIdentity, anchors: [Data]? = nil) async -> Bool {
        evaluate(chain: [identity.authorityCertificate], policy: SecPolicyCreateBasicX509(), anchors: anchors)
    }

    /// Shared authorities shipped by earlier releases that this device still
    /// trusts. Their private keys exist outside this device, so they should go.
    @concurrent
    static func trustedSharedAuthorities() async -> [SharedAuthority] {
        SharedAuthority.all.filter {
            evaluate(chain: [$0.certificate], policy: SecPolicyCreateBasicX509(), anchors: nil)
        }
    }

    private static func evaluate(chain: [Data], policy: SecPolicy, anchors: [Data]?) -> Bool {
        let certificates = chain.compactMap { SecCertificateCreateWithData(nil, $0 as CFData) }
        guard certificates.count == chain.count else { return false }
        var trust: SecTrust?
        guard SecTrustCreateWithCertificates(certificates as CFArray, policy, &trust) == errSecSuccess,
              let trust
        else { return false }
        SecTrustSetNetworkFetchAllowed(trust, false)
        if let anchors {
            SecTrustSetAnchorCertificates(trust, anchors.compactMap { SecCertificateCreateWithData(nil, $0 as CFData) } as CFArray)
            SecTrustSetAnchorCertificatesOnly(trust, true)
        }
        return SecTrustEvaluateWithError(trust, nil)
    }
}

struct SharedAuthority: Identifiable, Hashable {
    let id: String
    let name: String
    /// The private key was committed to the public upstream repository, so
    /// anyone can impersonate any website to a device that trusts it.
    let isPrivateKeyPublic: Bool
    let certificate: Data
}
