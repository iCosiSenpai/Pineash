@testable import Pineash
import CryptoKit
import Foundation
import X509

enum TestCertificates {
    static func forgeServerCertificate(for host: String, using identity: LocalTLSIdentity) throws -> LocalTLSIdentity {
        let authority = try Certificate(derEncoded: Array(identity.authorityCertificate))
        let key = P256.Signing.PrivateKey()
        let certificate = try Certificate(
            version: .v3,
            serialNumber: .init(),
            publicKey: Certificate.PrivateKey(key).publicKey,
            notValidBefore: .now.addingTimeInterval(-3600),
            notValidAfter: .now.addingTimeInterval(24 * 3600),
            issuer: authority.subject,
            subject: DistinguishedName { CommonName(host) },
            signatureAlgorithm: .ecdsaWithSHA256,
            extensions: Certificate.Extensions {
                Critical(BasicConstraints.notCertificateAuthority)
                try ExtendedKeyUsage([.serverAuth])
                SubjectAlternativeNames([.dnsName(host)])
            },
            issuerPrivateKey: .init(P256.Signing.PrivateKey(rawRepresentation: identity.authorityKey)),
        )
        var forged = identity
        forged.serverCertificate = try Data(certificate.serializeAsPEM().derBytes)
        forged.serverKey = key.rawRepresentation
        return forged
    }
}
