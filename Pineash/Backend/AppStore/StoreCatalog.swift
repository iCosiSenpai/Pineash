//
//  StoreCatalog.swift
//  Pineash
//

import ApplePackage
import Foundation

enum StoreCatalog {
    /// The version currently on sale in the given region.
    static func latest(of package: AppStore.AppPackage, region: String) async throws -> AppStore.AppPackage {
        let software = try await ApplePackage.Lookup.lookup(
            bundleID: package.software.bundleID,
            countryCode: region,
            entityType: package.entityType,
        )
        return AppStore.AppPackage(software: software, entityType: package.entityType)
    }

    /// Searches several countries at once. Fails only when every one does.
    static func search(_ term: String, regions: [String], entityType: EntityType) async throws -> [StoreListing] {
        let results = await inEveryRegion(regions) { region in
            // The store search does not match bundle IDs, so those are looked up.
            async let exactMatch = lookup(term, region: region, entityType: entityType)
            var found = try await ApplePackage.Searcher.search(term: term, countryCode: region, limit: 32, entityType: entityType)
            if let exact = await exactMatch {
                found.removeAll { $0.bundleID == exact.bundleID }
                found.insert(exact, at: 0)
            }
            return found
        }
        return try merge(results, entityType: entityType)
    }

    private static func lookup(_ term: String, region: String, entityType: EntityType) async -> Software? {
        guard term.contains("."), !term.contains(" ") else { return nil }
        return try? await ApplePackage.Lookup.lookup(bundleID: term, countryCode: region, entityType: entityType)
    }

    /// Finds the app a link points to in the user's countries. The link's own
    /// country comes last, so the page can at least say which account is missing.
    static func resolve(_ link: StoreLink, accountRegions: [String]) async throws -> StoreListing? {
        let mine = await inEveryRegion(accountRegions) { try await software(appID: link.appID, region: $0) }
        if let listing = try? merge(mine, entityType: nil).first {
            return listing
        }
        let region = link.region ?? "US"
        guard !accountRegions.contains(region) else {
            return try merge(mine, entityType: nil).first
        }
        return try await merge(inEveryRegion([region]) { try await software(appID: link.appID, region: $0) }, entityType: nil).first
    }

    private static func software(appID: Int64, region: String) async throws -> [Software] {
        /// The same lookup also finds Mac apps, which Pineash cannot install.
        struct Item: Decodable {
            let software: Software?

            private enum CodingKeys: String, CodingKey {
                case kind
            }

            init(from decoder: Decoder) throws {
                let kind = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(String.self, forKey: .kind)
                software = kind == "software" ? try Software(from: decoder) : nil
            }
        }
        struct Response: Decodable {
            let results: [Item]
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/lookup"
        components.queryItems = [
            URLQueryItem(name: "id", value: String(appID)),
            URLQueryItem(name: "country", value: region),
            URLQueryItem(name: "media", value: "software"),
        ]
        guard let url = components.url else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(Response.self, from: data).results.compactMap(\.software)
    }

    private typealias RegionResult = (region: String, result: Result<[Software], Error>)

    private static func inEveryRegion(
        _ regions: [String],
        _ body: @escaping @Sendable (String) async throws -> [Software],
    ) async -> [RegionResult] {
        await withTaskGroup(of: (Int, RegionResult).self) { group in
            for (index, region) in regions.enumerated() {
                group.addTask {
                    do {
                        return try await (index, (region, .success(body(region))))
                    } catch {
                        return (index, (region, .failure(error)))
                    }
                }
            }
            return await group.reduce(into: []) { $0.append($1) }.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    private static func merge(_ results: [RegionResult], entityType: EntityType?) throws -> [StoreListing] {
        let successes = results.compactMap { region, result in
            (try? result.get()).map { software in
                (region: region, packages: software.map { AppStore.AppPackage(software: $0, entityType: entityType) })
            }
        }
        if successes.isEmpty, case let .failure(error)? = results.first?.result {
            throw error
        }
        return StoreListing.merge(successes)
    }

    /// Adds a free app to the account's purchase history, like tapping Get in
    /// the App Store.
    static func acquireLicense(for package: AppStore.AppPackage, accountID: String) async throws {
        try await AppStore.this.withAccount(id: accountID) { account in
            try await ApplePackage.Authenticator.rotatePasswordToken(for: &account.account)
            do {
                try await ApplePackage.Purchase.purchase(account: &account.account, app: package.software)
            } catch where error.localizedDescription.contains("failureType: 5002") {
                logger.info("license was already in the account")
            }
        }
    }
}

extension Collection where Element: Sendable {
    @MainActor
    func forEachConcurrently(limit: Int, _ body: @escaping @MainActor (Element) async -> Void) async {
        await withTaskGroup(of: Void.self) { group in
            var iterator = makeIterator()
            for _ in 0 ..< limit {
                guard let element = iterator.next() else { break }
                group.addTask { await body(element) }
            }
            while await group.next() != nil {
                guard let element = iterator.next() else { continue }
                group.addTask { await body(element) }
            }
        }
    }
}
