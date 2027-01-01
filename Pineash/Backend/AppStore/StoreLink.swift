//
//  StoreLink.swift
//  Pineash
//

import ApplePackage
import Foundation

/// A link shared from the App Store, such as
/// `https://apps.apple.com/us/app/example/id123456789`.
struct StoreLink: Equatable {
    let appID: Int64
    /// The country the link was copied from, when it names one.
    let region: String?

    init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text),
              let host = url.host()?.lowercased(),
              ["apps.apple.com", "itunes.apple.com"].contains(host)
        else { return nil }

        let components = url.pathComponents.filter { $0 != "/" }
        guard let appID = components.lazy.compactMap(Self.appID(in:)).first else { return nil }
        self.appID = appID
        region = components.first.flatMap { component in
            let code = component.uppercased()
            return StoreRegion.codes.contains(code) ? code : nil
        }
    }

    private static func appID(in component: String) -> Int64? {
        guard component.hasPrefix("id") else { return nil }
        let digits = component.dropFirst(2)
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII) else { return nil }
        return Int64(digits)
    }
}
