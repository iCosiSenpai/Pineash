@testable import Pineash
import Foundation
import Testing
import X509

struct LocalCertificateTests {
    @Test func systemAcceptsTheServerCertificateOnceTheAuthorityIsTrusted() async throws {
        let identity = try LocalCertificateIssuer.makeIdentity()
        for host in [LocalCertificateIssuer.publicHost, LocalCertificateIssuer.fallbackHost, "127.0.0.1"] {
            #expect(await CertificateTrust.isTrusted(identity, host: host, anchors: [identity.authorityCertificate]), "\(host)")
        }
    }

    /// iOS reports an installed authority as valid in general but not for
    /// HTTPS until its switch is on. The user has to be told which one it is.
    @Test func tellsAnInstalledAuthorityFromAMissingOne() async throws {
        let identity = try LocalCertificateIssuer.makeIdentity()
        #expect(await !CertificateTrust.isInstalled(identity))
        #expect(await CertificateTrust.isInstalled(identity, anchors: [identity.authorityCertificate]))
    }

    @Test func nothingIsTrustedBeforeTheUserInstallsTheAuthority() async throws {
        let identity = try LocalCertificateIssuer.makeIdentity()
        #expect(await !CertificateTrust.isTrusted(identity, host: LocalCertificateIssuer.publicHost))
    }

    @Test func certificatesOfAnotherDeviceAreRejected() async throws {
        let mine = try LocalCertificateIssuer.makeIdentity()
        let other = try LocalCertificateIssuer.makeIdentity()
        #expect(mine.authorityKey != other.authorityKey)
        #expect(await !CertificateTrust.isTrusted(other, host: LocalCertificateIssuer.publicHost, anchors: [mine.authorityCertificate]))
    }

    /// A stolen authority key must not be able to impersonate real websites.
    @Test func authorityCannotVouchForRealWebsites() async throws {
        let identity = try LocalCertificateIssuer.makeIdentity()
        let forged = try TestCertificates.forgeServerCertificate(for: "www.apple.com", using: identity)
        #expect(await !CertificateTrust.isTrusted(forged, host: "www.apple.com", anchors: [identity.authorityCertificate]))
        let control = try TestCertificates.forgeServerCertificate(for: "localhost", using: identity)
        #expect(await CertificateTrust.isTrusted(control, host: "localhost", anchors: [identity.authorityCertificate]))
    }

    @Test func renewalKeepsTheAuthorityTheUserTrusted() async throws {
        let issued = Date.now.addingTimeInterval(-380 * 24 * 60 * 60)
        var identity = try LocalCertificateIssuer.makeIdentity(now: issued)
        #expect(LocalCertificateIssuer.needsServerRenewal(identity))
        let authority = identity.authorityCertificate
        try LocalCertificateIssuer.renewServerCertificate(of: &identity)
        #expect(!LocalCertificateIssuer.needsServerRenewal(identity))
        #expect(identity.authorityCertificate == authority)
        #expect(await CertificateTrust.isTrusted(identity, host: LocalCertificateIssuer.publicHost, anchors: [authority]))
    }

    @Test func damagedIdentityIsNotUsable() throws {
        var identity = try LocalCertificateIssuer.makeIdentity()
        #expect(LocalCertificateIssuer.isAuthorityUsable(identity))
        identity.authorityKey = try LocalCertificateIssuer.makeIdentity().authorityKey
        #expect(!LocalCertificateIssuer.isAuthorityUsable(identity))
    }

    @Test func knownSharedAuthoritiesDecode() throws {
        #expect(SharedAuthority.all.count == 2)
        for authority in SharedAuthority.all {
            #expect(LocalCertificateIssuer.displayName(of: authority.certificate) == authority.name)
        }
    }
}
