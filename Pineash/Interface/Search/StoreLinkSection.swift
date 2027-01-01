//
//  StoreLinkSection.swift
//  Pineash
//

import SwiftUI
import UniformTypeIdentifiers

/// Opens the app of a link copied from the App Store. The system's paste
/// button reads the clipboard without asking for permission.
struct StoreLinkSection: View {
    let open: (StoreListing) -> Void

    @State private var store = AppStore.this
    @State private var isResolving = false
    @State private var errorMessage: String?

    var body: some View {
        Section {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Have a link?")
                        Text("In the App Store, tap Share › Copy Link.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "link")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isResolving {
                    ProgressView()
                        .controlSize(.small)
                }
                // The App Store copies a URL, other apps often plain text.
                PasteButton(supportedContentTypes: [.url, .plainText]) { providers in
                    guard let provider = providers.first else { return }
                    Task { await resolve(Self.text(from: provider)) }
                }
                .buttonBorderShape(.capsule)
                .disabled(isResolving)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private static func text(from provider: NSItemProvider) async -> String {
        await withCheckedContinuation { continuation in
            if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    continuation.resume(returning: url?.absoluteString ?? "")
                }
            } else {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    continuation.resume(returning: text ?? "")
                }
            }
        }
    }

    private func resolve(_ text: String) async {
        guard let link = StoreLink(text) else {
            errorMessage = String(localized: "This is not an App Store link.")
            return
        }
        isResolving = true
        defer { isResolving = false }
        do {
            guard let listing = try await StoreCatalog.resolve(link, accountRegions: store.possibleRegions.sorted()) else {
                errorMessage = String(localized: "This app is not on sale in your countries.")
                return
            }
            errorMessage = nil
            open(listing)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
