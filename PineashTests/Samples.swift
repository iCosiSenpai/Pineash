import ApplePackage
@testable import Pineash
import Foundation

extension AppStore.AppPackage {
    static func sample(bundleID: String = "com.example.sample", version: String = "1.0", price: Double? = 0) -> Self {
        .init(software: .init(
            id: 1,
            bundleID: bundleID,
            name: "Sample",
            version: version,
            price: price,
            artistName: "Example",
            sellerName: "Example",
            description: "",
            averageUserRating: 0,
            userRatingCount: 0,
            artworkUrl: "",
            screenshotUrls: [],
            minimumOsVersion: "17.0",
            releaseDate: "",
            primaryGenreName: "",
        ))
    }
}

extension PackageManifest {
    static func sample(
        bundleID: String = "com.example.sample",
        version: String,
        account: String = "a@example.com",
        externalVersionID: String? = nil,
        completed: Bool = true,
    ) throws -> PackageManifest {
        var package = AppStore.AppPackage.sample(bundleID: bundleID, version: version)
        package.externalVersionID = externalVersionID
        let account = ApplePackage.Account(
            email: account, password: "", appleId: account, store: "143441", firstName: "", lastName: "",
            passwordToken: "", directoryServicesIdentifier: "", cookie: [],
        )
        let manifest = try PackageManifest(
            account: .init(account: account),
            package: package,
            downloadOutput: .init(downloadURL: "https://example.com/a.ipa", sinfs: [], bundleShortVersionString: version, bundleVersion: version, iTunesMetadata: Data()),
        )
        if completed {
            manifest.state.complete()
        }
        return manifest
    }
}
