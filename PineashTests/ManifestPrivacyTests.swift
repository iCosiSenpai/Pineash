import ApplePackage
@testable import Pineash
import Foundation
import Testing

struct ManifestPrivacyTests {
    private static let secret = "s3cret-value"

    private var account: AppStore.UserAccount {
        .init(account: .init(
            email: "a@example.com", password: Self.secret, appleId: "a@example.com", store: "143441", firstName: "", lastName: "",
            passwordToken: Self.secret, directoryServicesIdentifier: "1", cookie: [],
        ))
    }

    private func manifest() throws -> PackageManifest {
        try PackageManifest(
            account: account,
            package: .sample(),
            downloadOutput: .init(downloadURL: "https://example.com/a.ipa", sinfs: [], bundleShortVersionString: "1", bundleVersion: "1", iTunesMetadata: Data()),
        )
    }

    @Test func savedDownloadsContainNoCredentials() throws {
        let data = try JSONEncoder().encode(manifest())
        #expect(!String(decoding: data, as: UTF8.self).contains(Self.secret))
    }

    @Test func credentialsFromEarlierVersionsAreDropped() throws {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest())) as? [String: Any])
        object["account"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(account))
        let legacy = try JSONSerialization.data(withJSONObject: object)
        #expect(String(decoding: legacy, as: UTF8.self).contains(Self.secret))
        let decoded = try JSONDecoder().decode(PackageManifest.self, from: legacy)
        #expect(decoded.account.id == "a@example.com")
        #expect(try !String(decoding: JSONEncoder().encode(decoded), as: UTF8.self).contains(Self.secret))
    }
}
