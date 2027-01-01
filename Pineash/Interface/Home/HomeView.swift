//
//  HomeView.swift
//  Pineash
//

import SwiftUI

/// Answers one question first: is everything ready to install an app?
struct HomeView: View {
    @State private var store = AppStore.this
    @State private var downloads = Downloads.this
    @State private var updates = UpdateCenter.this
    #if os(iOS)
        @State private var certificate = LocalCertificateStore.this
        @State private var showCertificate = false
    #else
        @State private var deviceManager = DeviceManager.this
    #endif
    @State private var addingAccount = false
    @State private var path = NavigationPath()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                statusSection
                #if os(iOS)
                    OldCertificateSection()
                #else
                    if let device = deviceManager.selectedDevice {
                        OldCertificateSection(device: device)
                    }
                #endif
                if !needsAccount {
                    StoreLinkSection { path.append($0) }
                }
                activeDownloads
                availableUpdates
                recentDownloads
            }
            .formStyle(.grouped)
            .navigationTitle("Home")
            .navigationDestination(for: PackageManifest.self) { PackageView(manifest: $0) }
            .navigationDestination(for: StoreListing.self) { ProductView(listing: $0) }
        }
        .sheet(isPresented: $addingAccount) { AddAccountSheet() }
        #if os(iOS)
            .sheet(isPresented: $showCertificate) { CertificateSheet() }
        #endif
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                #if os(iOS)
                    await certificate.refreshStatus()
                    await updates.checkIfNeeded()
                #else
                    await deviceManager.loadDevices()
                    if let device = deviceManager.selectedDevice {
                        await DeviceCertificates.this.check(device)
                        await SideloadLibrary.this.refresh(on: device)
                        await SideloadLibrary.this.renewExpiring(on: device)
                    }
                #endif
            }
    }

    // MARK: - Status

    private var needsAccount: Bool {
        store.accounts.isEmpty
    }

    private var needsDevice: Bool {
        #if os(iOS)
            certificate.status == .notInstalled || certificate.status == .notEnabled
        #else
            deviceManager.hasLoadedDevices && deviceManager.devices.isEmpty
        #endif
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 16) {
                AppMark()
                VStack(alignment: .leading, spacing: 4) {
                    Text(needsAccount || needsDevice ? "Almost ready" : "Ready to install")
                        .font(.title2.bold())
                    statusDetail
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)

            if needsAccount {
                setupRow("Add an Apple Account", detail: "The one whose App Store you want to use", systemImage: "person.badge.plus") {
                    addingAccount = true
                }
            }
            #if os(iOS)
                if needsDevice {
                    if certificate.status == .notEnabled {
                        setupRow("Turn on the certificate", detail: "It is installed: one switch is left", systemImage: "switch.2") {
                            showCertificate = true
                        }
                    } else {
                        setupRow("Trust this device's certificate", detail: "Lets iOS install apps from \(AppIdentity.name)", systemImage: "checkmark.shield") {
                            showCertificate = true
                        }
                    }
                }
            #endif
            if !needsAccount {
                Button {
                    Navigator.this.section = .search
                } label: {
                    Label("Search the App Store", systemImage: "magnifyingglass")
                }
                #if os(macOS)
                .buttonStyle(.borderless)
                #endif
            }
        }
    }

    @ViewBuilder
    private var statusDetail: some View {
        #if os(iOS)
            if needsAccount || needsDevice {
                Text("Finish these steps to install your first app.")
            } else {
                Text("Find an app, download it and install it from here.")
            }
        #else
            if let device = deviceManager.selectedDevice {
                Text("\(device.name) is connected.")
            } else if !deviceManager.hasLoadedDevices {
                Text("Looking for connected devices…")
            } else {
                Text("Connect an iPhone or iPad with a cable, or keep one already paired on the same Wi-Fi.")
            }
        #endif
    }

    private func setupRow(
        _ title: LocalizedStringKey,
        detail: LocalizedStringKey,
        systemImage: String,
        action: @escaping () -> Void,
    ) -> some View {
        Button(action: action) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: systemImage)
            }
        }
        #if os(macOS)
        .buttonStyle(.borderless)
        #endif
    }

    // MARK: - Downloads

    @ViewBuilder
    private var activeDownloads: some View {
        let active = downloads.manifests.filter { !$0.completed }
        if !active.isEmpty {
            Section("In Progress") {
                ForEach(active) { DownloadRow(manifest: $0) }
            }
        }
    }

    @ViewBuilder
    private var availableUpdates: some View {
        #if os(iOS)
            if !updates.pending.isEmpty {
                UpdatesSection()
            }
        #else
            if let device = deviceManager.selectedDevice {
                let pending = deviceManager.availableUpdates(on: device)
                if !pending.isEmpty {
                    Section {
                        Button {
                            Navigator.this.section = .installed
                        } label: {
                            Label("\(pending.count) updates available", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }
            }
        #endif
    }

    @ViewBuilder
    private var recentDownloads: some View {
        let recent = downloads.manifests.filter(\.completed).sorted { $0.creation > $1.creation }.prefix(5)
        if !recent.isEmpty {
            Section {
                ForEach(recent) { DownloadRow(manifest: $0) }
            } header: {
                HStack {
                    Text("Recently Downloaded")
                    Spacer()
                    Button("Show All") { Navigator.this.section = .downloads }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                        .textCase(nil)
                }
            }
        }
    }
}
