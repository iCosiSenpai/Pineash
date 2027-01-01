@testable import Pineash
import Foundation
import Testing

struct StoreListingTests {
    @Test func mergesTheSameAppAcrossCountries() {
        let listings = StoreListing.merge([
            (region: "IT", packages: [.sample(bundleID: "a"), .sample(bundleID: "b", price: 1)]),
            (region: "US", packages: [.sample(bundleID: "c"), .sample(bundleID: "a", version: "2.0")]),
        ])
        #expect(listings.map(\.id) == ["a", "c", "b"])
        #expect(listings[0].regions == ["IT", "US"])
        #expect(listings[0].offer(in: "US").package.software.version == "2.0")
        #expect(listings[0].offer(in: "JP").region == "IT")
    }

    @Test func keepsTheOrderOfCountries() {
        let listings = StoreListing.merge([
            (region: "IT", packages: [.sample(bundleID: "b"), .sample(bundleID: "a")]),
            (region: "US", packages: [.sample(bundleID: "a")]),
        ])
        #expect(listings.first { $0.id == "a" }?.regions == ["IT", "US"])
    }

    @Test func readsAppStoreLinks() {
        let link = StoreLink(" https://apps.apple.com/us/app/claude-by-anthropic/id6473753684?l=it&mt=8\n")
        #expect(link?.appID == 6_473_753_684)
        #expect(link?.region == "US")
        #expect(StoreLink("itms-apps://itunes.apple.com/app/id42")?.region == nil)
        #expect(StoreLink("https://apps.apple.com/app/id42")?.appID == 42)
    }

    @Test(arguments: [
        "claude", "com.example.app", "https://example.com/us/app/id42",
        "https://apps.apple.com/us/app/identity", "https://apps.apple.com.evil.example/us/app/id42",
    ])
    func rejectsOtherText(_ text: String) {
        #expect(StoreLink(text) == nil)
    }
}
