//
//  StoreRegion.swift
//  Pineash
//

import ApplePackage
import Foundation

enum StoreRegion {
    static let codes = ApplePackage.Configuration.storeFrontValues.keys.sorted()

    /// "United States" instead of "US", in the user's language.
    static func name(for code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }

    static func name(forStore store: String) -> String {
        ApplePackage.Configuration.countryCode(for: store).map(name(for:)) ?? String(localized: "Unknown")
    }
}
