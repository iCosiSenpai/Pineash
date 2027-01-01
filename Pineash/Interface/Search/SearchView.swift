//
//  SearchView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import SwiftUI

/// Lets menu commands ask the search field to take focus. SearchView consumes
/// the request on its next appearance, or immediately if already visible, and
/// clears it, so the one-shot survives the view being recreated when the user
/// switches sections.
@MainActor
@Observable
final class SearchFieldFocus {
    static let shared = SearchFieldFocus()
    var pending = false
    func requestFocus() {
        pending = true
    }
}

struct SearchView: View {
    @AppStorage("searchKey") private var term = ""
    /// Empty means every country the user has an account for.
    @AppStorage("searchRegion") private var savedRegion = ""
    @State private var entityType = EntityType.iPhone
    @State private var phase = Phase.idle
    @State private var searchTask: Task<Void, Never>?
    @State private var path = NavigationPath()
    @State private var store = AppStore.this
    @State private var focusRequest = SearchFieldFocus.shared
    @FocusState private var isFieldFocused: Bool

    private enum Phase {
        case idle
        case searching
        case results([StoreListing])
        case failed(String)
    }

    private var accountRegions: [String] {
        store.possibleRegions.sorted()
    }

    private var regions: [String] {
        guard savedRegion.isEmpty else { return [savedRegion] }
        return accountRegions.isEmpty ? ["US"] : accountRegions
    }

    private var regionTitle: String {
        guard regions.count == 1 else { return String(localized: "My Accounts") }
        return StoreRegion.name(for: regions[0])
    }

    private var regionNames: String {
        regions.map(StoreRegion.name(for:)).formatted(.list(type: .and))
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Search")
                .navigationDestination(for: StoreListing.self) { ProductView(listing: $0) }
                .navigationDestination(for: PackageManifest.self) { PackageView(manifest: $0) }
                .searchable(text: $term, prompt: "Apps, links or bundle ID")
                .searchFieldFocused($isFieldFocused)
                .onAppear { consumeFocusRequest() }
                .onChange(of: focusRequest.pending) { consumeFocusRequest() }
                .onSubmit(of: .search) { search() }
                .onChange(of: regions) { searchAgain() }
                .onChange(of: entityType) { searchAgain() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .idle:
            ContentUnavailableView {
                Label("Search the App Store", systemImage: "magnifyingglass")
            } description: {
                Text("Results come from \(regionNames).")
            } actions: {
                filters
            }
        case .searching:
            ProgressView("Searching…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .results(listings) where listings.isEmpty:
            ContentUnavailableView {
                Label("No Results", systemImage: "magnifyingglass")
            } description: {
                Text("Nothing matches “\(term)” in \(regionNames). Try another region.")
            } actions: {
                filters
            }
        case let .results(listings):
            Form {
                Section {
                    ForEach(listings) { listing in
                        NavigationLink(value: listing) {
                            AppRow(package: listing.package, detail: detail(of: listing)) {
                                QuickInstallButton(listing: listing)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("\(listings.count) results")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer()
                        filters
                    }
                    .textCase(nil)
                }
            }
            .formStyle(.grouped)
        case let .failed(message):
            ContentUnavailableView {
                Label("Search failed", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { search() }
            }
        }
    }

    /// Names the country when results come from several.
    private func detail(of listing: StoreListing) -> Text? {
        guard regions.count > 1 else { return nil }
        let names = listing.regions.map(StoreRegion.name(for:)).formatted(.list(type: .and))
        // The country comes first: a long developer name would push it out.
        return Text("\(names) · \(listing.package.software.sellerName)")
    }

    /// Kept in the page: iOS hides the navigation bar while searching, which
    /// is exactly when the region matters.
    private var filters: some View {
        HStack(spacing: 16) {
            Menu {
                if !accountRegions.isEmpty {
                    Picker("Your Accounts", selection: regionSelection) {
                        if accountRegions.count > 1 {
                            Text("My Accounts").tag("")
                        }
                        regionOptions(accountRegions)
                    }
                    .pickerStyle(.inline)
                }
                Picker("All Regions", selection: regionSelection) {
                    regionOptions(StoreRegion.codes.sorted {
                        StoreRegion.name(for: $0).localizedStandardCompare(StoreRegion.name(for: $1)) == .orderedAscending
                    })
                }
                .pickerStyle(.menu)
            } label: {
                Label {
                    Text(regionTitle)
                } icon: {
                    Image(systemName: "globe")
                }
            }
            .accessibilityLabel(Text("Region"))
            .accessibilityValue(Text(regionTitle))

            Menu {
                Picker("Device", selection: $entityType) {
                    ForEach(EntityType.allCases) { type in
                        Label(type.rawValue, systemImage: type.iconName).tag(type)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label(entityType.rawValue, systemImage: entityType.iconName)
            }
            .accessibilityLabel(Text("Device"))
            .accessibilityValue(Text(entityType.rawValue))
        }
        .font(.subheadline)
        .labelStyle(.titleAndIcon)
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
    }

    private func regionOptions(_ codes: [String]) -> some View {
        ForEach(codes, id: \.self) { code in
            Text(StoreRegion.name(for: code)).tag(code)
        }
    }

    private var regionSelection: Binding<String> {
        // With one account "My Accounts" and its country are the same thing.
        Binding { regions.count == 1 ? regions[0] : "" } set: { savedRegion = $0 }
    }

    // MARK: - Searching

    /// Results of another region or device would mislead, so a changed filter
    /// repeats the search instead of leaving an empty page.
    private func searchAgain() {
        if case .idle = phase {
            return
        }
        search()
    }

    private func search() {
        searchTask?.cancel()
        let term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            phase = .idle
            return
        }
        isFieldFocused = false
        phase = .searching
        let regions = regions
        let entityType = entityType
        searchTask = Task {
            do {
                let listings = if let link = StoreLink(term) {
                    try await [StoreCatalog.resolve(link, accountRegions: accountRegions)].compactMap(\.self)
                } else {
                    try await StoreCatalog.search(term, regions: regions, entityType: entityType)
                }
                guard !Task.isCancelled else { return }
                phase = .results(listings)
            } catch {
                guard !Task.isCancelled else { return }
                logger.error("search failed: \(error.localizedDescription)")
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func consumeFocusRequest() {
        guard focusRequest.pending else { return }
        focusRequest.pending = false
        // Deferred so the field exists even on the first appearance.
        Task { isFieldFocused = true }
    }
}

extension ApplePackage.EntityType {
    var iconName: String {
        switch self {
        case .iPhone:
            "iphone"
        case .iPad:
            "ipad"
        case .appleTV:
            "appletv"
        }
    }
}
