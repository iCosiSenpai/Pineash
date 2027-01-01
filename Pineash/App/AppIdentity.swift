//
//  AppIdentity.swift
//  Pineash
//

import Foundation

enum AppIdentity {
    /// The name on the Home Screen. Set by `APP_NAME` in `Version.xcconfig`,
    /// the only place that has to change to rename the app.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Pineash"
}
