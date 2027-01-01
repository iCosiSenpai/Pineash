//
//  ProductView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import Kingfisher
import SwiftUI

/// An app in the store: what it is, and one button to get it on the device.
struct ProductView: View {
    let listing: StoreListing

    @State private var store = AppStore.this
    @State private var downloads = Downloads.this
    @State private var center = InstallCenter.this
    @State private var selection: AppStore.UserAccount.ID?
    @State private var addingAccount = false
    @State private var showsFullDescription = false
    @State private var downloadError: String?

    private var candidate: AppStore.Candidate? {
        let candidates = store.candidates(for: listing)
        return candidates.first { $0.id == selection } ?? candidates.first
    }

    /// What the chosen account's country sells.
    private var offer: StoreListing.Offer {
        candidate?.offer ?? listing.offers[0]
    }

    private var package: AppStore.AppPackage {
        offer.package
    }

    private var region: String {
        offer.region
    }

    private var software: Software {
        package.software
    }

    private var accountID: AppStore.UserAccount.ID? {
        candidate?.id
    }

    private var flow: InstallFlow? {
        center.flow(for: package.id)
    }

    private var download: PackageManifest? {
        downloads.downloadRequest(forArchive: package)
    }

    var body: some View {
        Form {
            Section {
                AppHeader(package: package)
                    .listRowSeparator(.hidden)
                facts
            }
            if candidate == nil {
                missingAccount
            } else {
                #if os(macOS)
                    DeviceInstallSection(package: package, accountID: accountID)
                #else
                    installSection
                #endif
                accountSection
            }
            screenshots
            releaseNotes
            description
            details
        }
        .formStyle(.grouped)
        .navigationTitle(software.name)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .sheet(isPresented: $addingAccount) { AddAccountSheet() }
    }

    // MARK: - Header

    private var facts: some View {
        HStack(alignment: .top) {
            if software.userRatingCount > 0 {
                fact("Rating", value: Text("\(rating) \(Image(systemName: "star.fill"))"))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Rating"))
                    .accessibilityValue(Text(verbatim: rating))
                Divider()
            }
            if let size = formattedSize {
                fact("Size", value: Text(size))
                Divider()
            }
            fact("Version", value: Text(software.version))
            Divider()
            fact("Price", value: package.priceText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var rating: String {
        software.averageUserRating.formatted(.number.precision(.fractionLength(1)))
    }

    private func fact(_ title: LocalizedStringKey, value: Text) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            value
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Getting the app

    private var missingAccount: some View {
        Section {
            Notice(
                kind: .attention,
                title: Text("No account for \(StoreRegion.name(for: region))"),
                message: Text("Apps can only be downloaded with an Apple Account from the same region."),
            )
            Button("Add an Apple Account") { addingAccount = true }
        }
    }

    #if os(iOS)
        private var installSection: some View {
            Section {
                if let flow, flow.isRunning || flow.needsAttention {
                    InstallJourneyView(flow: flow, appName: software.name)
                    if flow.isRunning {
                        Button("Cancel", role: .cancel) { flow.cancel() }
                    }
                } else {
                    Button {
                        if let download, download.completed {
                            center.present(download)
                        } else {
                            startFlow()
                        }
                    } label: {
                        Text(download?.completed == true ? "Install" : "Download and Install")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
        }

        private func startFlow() {
            guard let accountID else { return }
            center.makeFlow(for: package.id).start(package, accountID: accountID)
        }
    #endif

    private var accountSection: some View {
        Section {
            let candidates = store.candidates(for: listing)
            if candidates.count > 1 {
                Picker("Account", selection: accountSelection) {
                    ForEach(candidates) { candidate in
                        Text(title(of: candidate))
                            .tag(Optional(candidate.id))
                    }
                }
                .disabled(flow?.isRunning == true)
            } else if let candidate {
                LabeledContent("Account", value: title(of: candidate))
            }
            #if os(macOS)
                if let download {
                    NavigationLink("Show Download", value: download)
                } else {
                    Button("Download Only") { downloadOnly() }
                        .disabled(flow?.isRunning == true)
                }
            #else
                if let download {
                    NavigationLink("Show Download", value: download)
                }
            #endif
            NavigationLink("Earlier Versions") {
                // Built lazily: reading the cached history touches the disk.
                LazyView(ProductHistoryView(vm: AppPackageArchive(accountID: accountID, region: region, package: package)))
            }
            if let downloadError {
                Text(downloadError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private func title(of candidate: AppStore.Candidate) -> String {
        let name = store.demoMode ? "••••••" : candidate.account.account.email
        return "\(name) (\(StoreRegion.name(for: candidate.offer.region)))"
    }

    private var accountSelection: Binding<AppStore.UserAccount.ID?> {
        Binding { accountID } set: { selection = $0 }
    }

    private func downloadOnly() {
        guard let accountID else { return }
        Task {
            do {
                _ = try await downloads.obtain(package, accountID: accountID)
                downloadError = nil
            } catch ApplePackageError.licenseRequired {
                downloadError = String(localized: "This account does not own the app yet. Use Download and Install to get it.")
            } catch {
                downloadError = error.localizedDescription
            }
        }
    }

    // MARK: - About the app

    @ViewBuilder
    private var screenshots: some View {
        if !software.screenshotUrls.isEmpty {
            Section("Preview") {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(software.screenshotUrls, id: \.self) { url in
                            KFImage(URL(string: url))
                                .placeholder { RoundedRectangle(cornerRadius: 14).fill(.quaternary).frame(width: 150) }
                                .resizable()
                                .scaledToFit()
                                .clipShape(.rect(cornerRadius: 14))
                        }
                    }
                    .frame(height: 320)
                }
                .contentMargins(16, for: .scrollContent)
                .scrollIndicators(.hidden)
                .listRowInsets(EdgeInsets())
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var releaseNotes: some View {
        if let notes = software.releaseNotes, !notes.isEmpty {
            Section {
                Text(notes)
                    .textSelection(.enabled)
            } header: {
                Text("What's New")
            } footer: {
                if let date = package.releaseDate {
                    Text("Last updated: \(date.formatted(.relative(presentation: .named)))")
                }
            }
        }
    }

    @ViewBuilder
    private var description: some View {
        if !software.description.isEmpty {
            Section("Description") {
                Text(software.description)
                    .lineLimit(showsFullDescription ? nil : 4)
                    .textSelection(.enabled)
                Button(showsFullDescription ? "Show Less" : "Show More") {
                    withAnimation { showsFullDescription.toggle() }
                }
            }
        }
    }

    private var details: some View {
        Section("Details") {
            LabeledContent("Requires", value: "\(software.minimumOsVersion)+")
            if !software.primaryGenreName.isEmpty {
                LabeledContent("Category", value: software.primaryGenreName)
            }
            LabeledContent("Region", value: StoreRegion.name(for: region))
            CopyableRow(label: "Bundle ID", value: software.bundleID, monospaced: true)
        }
    }

    private var formattedSize: String? {
        software.fileSizeBytes.flatMap(Int64.init)?.formatted(.byteCount(style: .file))
    }
}

/// Defers building its content until the view is actually rendered, so an
/// expensive destination is not constructed eagerly inside a NavigationLink.
struct LazyView<Content: View>: View {
    private let build: () -> Content

    init(_ build: @autoclosure @escaping () -> Content) {
        self.build = build
    }

    var body: Content {
        build()
    }
}
