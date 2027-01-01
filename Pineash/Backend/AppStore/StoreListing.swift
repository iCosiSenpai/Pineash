//
//  StoreListing.swift
//  Pineash
//

import ApplePackage
import Foundation

/// One app as sold in one or more countries. Listing every country the user
/// has an account for means nobody has to remember which account sells what.
struct StoreListing: Identifiable, Hashable {
    struct Offer: Hashable {
        let region: String
        let package: AppStore.AppPackage
    }

    /// Never empty. The first one is shown until an account is chosen.
    private(set) var offers: [Offer]

    init(region: String, package: AppStore.AppPackage) {
        offers = [Offer(region: region, package: package)]
    }

    var id: String {
        package.id
    }

    var package: AppStore.AppPackage {
        offers[0].package
    }

    var regions: [String] {
        offers.map(\.region)
    }

    func offer(in region: String?) -> Offer {
        offers.first { $0.region == region } ?? offers[0]
    }

    /// Merges the results of several countries into one list. Results keep the
    /// position they had in their own country, taking turns.
    static func merge(_ results: [(region: String, packages: [AppStore.AppPackage])]) -> [StoreListing] {
        var listings: [StoreListing] = []
        var positions: [String: Int] = [:]
        for rank in 0 ..< (results.map(\.packages.count).max() ?? 0) {
            for (region, packages) in results where rank < packages.count {
                let package = packages[rank]
                if let position = positions[package.id] {
                    listings[position].add(Offer(region: region, package: package))
                } else {
                    positions[package.id] = listings.count
                    listings.append(StoreListing(region: region, package: package))
                }
            }
        }
        // The same country always comes first, whoever found the app earlier.
        let order = results.map(\.region)
        for index in listings.indices {
            listings[index].offers.sort { (order.firstIndex(of: $0.region) ?? 0) < (order.firstIndex(of: $1.region) ?? 0) }
        }
        return listings
    }

    private mutating func add(_ offer: Offer) {
        guard !offers.contains(where: { $0.region == offer.region }) else { return }
        offers.append(offer)
    }
}

extension AppStore {
    /// An account that can download a listed app, with the matching offer.
    struct Candidate: Identifiable, Hashable {
        let account: UserAccount
        let offer: StoreListing.Offer

        var id: UserAccount.ID {
            account.id
        }
    }

    /// Accounts that can download the app, the most convenient first: on the
    /// Mac, one the connected device is already authorized for.
    func candidates(for listing: StoreListing) -> [Candidate] {
        let all = listing.offers.flatMap { offer in
            eligibleAccounts(for: offer.region).map { Candidate(account: $0, offer: offer) }
        }
        #if os(macOS)
            guard let device = DeviceManager.this.selectedDevice else { return all }
            let authorized = all.filter { DeviceManager.this.isAuthorized($0.id, on: device) }
            return authorized + all.filter { !authorized.contains($0) }
        #else
            return all
        #endif
    }
}

// Plain values, not marked as such by the package.
extension ApplePackage.Software: @retroactive @unchecked Sendable {}
extension ApplePackage.EntityType: @retroactive @unchecked Sendable {}
