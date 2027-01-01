@testable import Pineash
import Foundation
import Testing

struct InstallerServerTests {
    @Test func servesManifestAndPayloadOverTrustedTLS() async throws {
        let identity = try LocalCertificateIssuer.makeIdentity()
        let payload = Data((0 ..< 300_000).map { UInt8(truncatingIfNeeded: $0) })
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).ipa")
        try payload.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let installer = try await Installer(archive: .sample(), path: file, identity: identity, host: LocalCertificateIssuer.fallbackHost)
        defer { installer.destroy() }
        let session = URLSession(configuration: .ephemeral, delegate: PinnedAuthority(certificate: identity.authorityCertificate), delegateQueue: nil)

        let (manifest, _) = try await session.data(from: installer.plistEndpoint)
        let plist = try #require(PropertyListSerialization.propertyList(from: manifest, format: nil) as? [String: Any])
        let item = try #require((plist["items"] as? [[String: Any]])?.first)
        let metadata = try #require(item["metadata"] as? [String: String])
        #expect(metadata["bundle-identifier"] == "com.example.sample")
        #expect(installer.iTunesLink.scheme == "itms-services")

        let (received, _) = try await session.data(from: installer.payloadEndpoint)
        #expect(received == payload)
        try await Task.sleep(for: .milliseconds(300))
        let completed = await MainActor.run {
            if case .completed(.success) = installer.status { true } else { false }
        }
        #expect(completed)

        // Without the authority the same server must be refused.
        await #expect(throws: (any Error).self) {
            _ = try await URLSession(configuration: .ephemeral).data(from: installer.plistEndpoint)
        }
    }

    @Test @MainActor func handsTheAuthorityToSafari() async throws {
        let identity = try LocalCertificateIssuer.makeIdentity()
        let url = try await CertificateServer.shared.url(for: identity.authorityCertificate)
        defer { CertificateServer.shared.stop() }
        let (data, response) = try await URLSession(configuration: .ephemeral).data(from: url)
        #expect(data == identity.authorityCertificate)
        #expect((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") == "application/x-x509-ca-cert")
    }
}

private final class PinnedAuthority: NSObject, URLSessionDelegate {
    let certificate: Data

    init(certificate: Data) {
        self.certificate = certificate
    }

    func urlSession(_: URLSession, didReceive challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard let trust = challenge.protectionSpace.serverTrust,
              let anchor = SecCertificateCreateWithData(nil, certificate as CFData)
        else { return (.performDefaultHandling, nil) }
        SecTrustSetAnchorCertificates(trust, [anchor] as CFArray)
        return SecTrustEvaluateWithError(trust, nil)
            ? (.useCredential, URLCredential(trust: trust))
            : (.cancelAuthenticationChallenge, nil)
    }
}
