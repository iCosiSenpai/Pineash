//
//  AppRow.swift
//  Pineash
//

import ApplePackage
import SwiftUI

/// One app in a list: icon, name, a line of detail, and an optional control.
struct AppRow<Accessory: View>: View {
    let package: AppStore.AppPackage
    var detail: Text?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            AppIconView(url: package.software.artworkUrl)
            VStack(alignment: .leading, spacing: 2) {
                Text(package.software.name)
                    .font(.headline)
                    .lineLimit(2)
                (detail ?? Text(package.software.sellerName))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory
        }
        .padding(.vertical, 4)
    }
}

extension AppRow where Accessory == EmptyView {
    init(package: AppStore.AppPackage, detail: Text? = nil) {
        self.init(package: package, detail: detail) { EmptyView() }
    }
}

extension AppStore.AppPackage {
    /// The store answers in its own language; "free" at least can be ours.
    var priceText: Text {
        software.price == 0 ? Text("Free") : Text(verbatim: software.formattedPrice ?? "–")
    }
}

/// Icon, name and developer at the top of an app's page.
struct AppHeader: View {
    let package: AppStore.AppPackage

    @ScaledMetric(relativeTo: .title2) private var iconSize = 88

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            AppIconView(url: package.software.artworkUrl, size: min(iconSize, 120))
            VStack(alignment: .leading, spacing: 4) {
                Text(package.software.name)
                    .font(.title2.bold())
                    .lineLimit(3)
                    .textSelection(.enabled)
                Text(package.software.sellerName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
