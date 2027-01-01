//
//  LocalCertificateIssuer.swift
//  Pineash
//

import CryptoKit
import Foundation
import SwiftASN1
import X509

/// Everything the local HTTPS installer needs. Generated on the device and
/// never shared: no two installations trust the same authority.
struct LocalTLSIdentity: Codable, Equatable {
    var authorityCertificate: Data // DER
    var authorityKey: Data // P-256 raw representation
    var serverCertificate: Data // DER
    var serverKey: Data // P-256 raw representation
}

enum LocalCertificateIssuer {
    /// Public name that resolves to 127.0.0.1, with `localhost` as a fallback
    /// for networks whose DNS server refuses loopback answers.
    static let publicHost = "app.localhost.qaq.wiki"
    static let fallbackHost = "localhost"

    /// Apple platforms reject TLS server certificates valid for longer than
    /// 825 days, even when the root was installed by the user.
    static let serverLifetime: TimeInterval = 397 * 24 * 60 * 60
    static let authorityLifetime: TimeInterval = 10 * 365 * 24 * 60 * 60
    private static let renewalMargin: TimeInterval = 30 * 24 * 60 * 60
    private static let clockSkew: TimeInterval = 24 * 60 * 60

    static func makeIdentity(now: Date = .now) throws -> LocalTLSIdentity {
        let key = P256.Signing.PrivateKey()
        let signingKey = Certificate.PrivateKey(key)
        let identifier = SubjectKeyIdentifier(hash: signingKey.publicKey)
        let label = identifier.keyIdentifier.prefix(3).map { String(format: "%02X", $0) }.joined()
        let name = try DistinguishedName {
            OrganizationName("Pineash")
            CommonName("\(AppIdentity.name) \(label)")
        }

        let authority = try Certificate(
            version: .v3,
            serialNumber: .init(),
            publicKey: signingKey.publicKey,
            notValidBefore: now.addingTimeInterval(-clockSkew),
            notValidAfter: now.addingTimeInterval(authorityLifetime),
            issuer: name,
            subject: name,
            signatureAlgorithm: .ecdsaWithSHA256,
            extensions: Certificate.Extensions {
                Critical(BasicConstraints.isCertificateAuthority(maxPathLength: 0))
                Critical(KeyUsage(keyCertSign: true, cRLSign: true))
                // Even if this key leaked, it could only vouch for the device
                // talking to itself, never for a real website.
                Critical(NameConstraints(
                    permittedDNSDomains: ["localhost", "localhost.qaq.wiki"],
                    permittedIPRanges: [ASN1OctetString(contentBytes: [127, 0, 0, 1, 255, 255, 255, 255])],
                ))
                identifier
            },
            issuerPrivateKey: signingKey,
        )

        var identity = try LocalTLSIdentity(
            authorityCertificate: Data(authority.serializeAsPEM().derBytes),
            authorityKey: key.rawRepresentation,
            serverCertificate: Data(),
            serverKey: Data(),
        )
        try renewServerCertificate(of: &identity, now: now)
        return identity
    }

    /// Issues a new server certificate from the existing authority, so the
    /// certificate the user already trusted keeps working.
    static func renewServerCertificate(of identity: inout LocalTLSIdentity, now: Date = .now) throws {
        let authority = try Certificate(derEncoded: Array(identity.authorityCertificate))
        let authorityKey = try Certificate.PrivateKey(P256.Signing.PrivateKey(rawRepresentation: identity.authorityKey))
        let key = P256.Signing.PrivateKey()
        let publicKey = Certificate.PrivateKey(key).publicKey

        let certificate = try Certificate(
            version: .v3,
            serialNumber: .init(),
            publicKey: publicKey,
            notValidBefore: now.addingTimeInterval(-clockSkew),
            notValidAfter: min(now.addingTimeInterval(serverLifetime), authority.notValidAfter),
            issuer: authority.subject,
            subject: DistinguishedName {
                OrganizationName("Pineash")
                CommonName(publicHost)
            },
            signatureAlgorithm: .ecdsaWithSHA256,
            extensions: Certificate.Extensions {
                Critical(BasicConstraints.notCertificateAuthority)
                Critical(KeyUsage(digitalSignature: true))
                try ExtendedKeyUsage([.serverAuth])
                SubjectAlternativeNames([
                    .dnsName(publicHost),
                    .dnsName(fallbackHost),
                    .ipAddress(ASN1OctetString(contentBytes: [127, 0, 0, 1])),
                ])
                SubjectKeyIdentifier(hash: publicKey)
                AuthorityKeyIdentifier(keyIdentifier: SubjectKeyIdentifier(hash: authority.publicKey).keyIdentifier)
            },
            issuerPrivateKey: authorityKey,
        )
        identity.serverCertificate = try Data(certificate.serializeAsPEM().derBytes)
        identity.serverKey = key.rawRepresentation
    }

    static func needsServerRenewal(_ identity: LocalTLSIdentity, now: Date = .now) -> Bool {
        guard let certificate = try? Certificate(derEncoded: Array(identity.serverCertificate)) else { return true }
        return certificate.notValidBefore > now || certificate.notValidAfter < now.addingTimeInterval(renewalMargin)
    }

    static func isAuthorityUsable(_ identity: LocalTLSIdentity, now: Date = .now) -> Bool {
        guard let certificate = try? Certificate(derEncoded: Array(identity.authorityCertificate)),
              let key = try? P256.Signing.PrivateKey(rawRepresentation: identity.authorityKey),
              certificate.publicKey == Certificate.PrivateKey(key).publicKey
        else { return false }
        return certificate.notValidAfter > now.addingTimeInterval(renewalMargin)
    }

    /// Name shown by iOS in the profile and certificate trust lists.
    static func displayName(of certificate: Data) -> String? {
        SecCertificateCreateWithData(nil, certificate as CFData)
            .flatMap { SecCertificateCopySubjectSummary($0) as String? }
    }
}
