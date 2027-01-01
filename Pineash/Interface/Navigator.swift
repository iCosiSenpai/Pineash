//
//  Navigator.swift
//  Pineash
//

import SwiftUI

enum AppSection: Hashable, CaseIterable, Identifiable {
    case home
    case search
    #if os(macOS)
        case installed
        case sideload
    #endif
    case downloads
    #if os(macOS)
        case accounts
    #endif
    case settings

    var id: Self {
        self
    }

    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .search: "Search"
        #if os(macOS)
            case .installed: "Installed"
            case .sideload: "Sideload"
            case .accounts: "Accounts"
        #endif
        case .downloads: "Downloads"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .search: "magnifyingglass"
        #if os(macOS)
            case .installed: "iphone"
            case .sideload: "shippingbox"
            case .accounts: "person"
        #endif
        case .downloads: "arrow.down.circle"
        case .settings: "gear"
        }
    }
}

/// The section on screen, so any page and the menu bar can lead to another.
@Observable
@MainActor
final class Navigator {
    static let this = Navigator()

    var section: AppSection = .home

    private init() {}

    #if os(macOS)
        /// Handles an IPA from Finder. Returns false for anything else.
        @discardableResult
        func open(_ url: URL) -> Bool {
            guard url.isFileURL, url.pathExtension.lowercased() == "ipa" else { return false }
            section = .sideload
            SideloadFlow.this.open(url)
            return true
        }
    #endif
}
