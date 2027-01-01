//
//  PackageView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import SwiftUI

/// One downloaded app: install it, inspect it, or delete it.
struct PackageView: View {
    let manifest: PackageManifest

    @Environment(\.dismiss) private var dismiss
    @State private var store = AppStore.this
    @State private var downloads = Downloads.this
    @State private var confirmingDelete = false
    #if os(iOS)
        @State private var installed = InstalledApps.this
        @State private var showsAuthorizationHelp = false
    #endif

    private var software: Software {
        manifest.package.software
    }

    var body: some View {
        Form {
            Section {
                AppHeader(package: manifest.package)
                if !manifest.completed {
                    incompleteControls
                }
            }
            if manifest.completed {
                #if os(macOS)
                    DeviceInstallSection(package: manifest.package, accountID: manifest.account.id)
                #else
                    installSection
                #endif
            }
            details
            files
            Section {
                Button("Delete Download", role: .destructive) { confirmingDelete = true }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(software.name)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .alert("Delete this download?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) {
                    downloads.delete(request: manifest)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The app stays on your device if you already installed it.")
            }
    }

    // MARK: - Sections

    @ViewBuilder
    private var incompleteControls: some View {
        DownloadProgress(manifest: manifest)
        ForEach(downloads.getAvailableActions(for: manifest).filter { $0 != .delete }, id: \.self) { action in
            let label = downloads.getActionLabel(for: action)
            Button {
                downloads.performDownloadAction(for: manifest, action: action)
            } label: {
                Label(label.title, systemImage: label.systemImage)
            }
        }
    }

    #if os(iOS)
        @ViewBuilder
        private var installSection: some View {
            Section {
                AppActionButton(package: manifest.package) { InstallCenter.this.present(manifest) }
                    .buttonStyle(.prominentRow)
            }
            Section {
                if installed.state(of: manifest.package) == .installed {
                    Button("Install Again") { InstallCenter.this.present(manifest) }
                    DisclosureGroup("The app does not open?", isExpanded: $showsAuthorizationHelp) {
                        AuthorizationGuide(appName: software.name, accountID: manifest.account.id)
                    }
                }
                ShareLink(item: manifest.targetLocation) {
                    Label("Send to Another Device", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("The app opens on devices that have used \(accountName) in the App Store.")
            }
        }
    #endif

    private var accountName: String {
        store.demoMode ? "••••••" : manifest.account.id
    }

    private var details: some View {
        Section("Details") {
            LabeledContent("Version", value: software.version)
            if let size = fileSize {
                LabeledContent("Size", value: size)
            }
            LabeledContent("Requires", value: "\(software.minimumOsVersion)+")
            LabeledContent("Downloaded", value: manifest.creation.formatted(date: .abbreviated, time: .shortened))
            LabeledContent("Account", value: accountName)
            LabeledContent("Region", value: StoreRegion.name(forStore: manifest.account.account.store))
            CopyableRow(label: "Bundle ID", value: software.bundleID, monospaced: true)
        }
    }

    @ViewBuilder
    private var files: some View {
        if manifest.completed {
            Section {
                NavigationLink("Package Contents") {
                    FileListView(packageURL: manifest.targetLocation)
                }
                #if os(macOS)
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([manifest.targetLocation])
                    }
                #endif
            }
        }
    }

    private var fileSize: String? {
        guard manifest.completed,
              let size = try? manifest.targetLocation.resourceValues(forKeys: [.fileSizeKey]).fileSize
        else { return nil }
        return Int64(size).formatted(.byteCount(style: .file))
    }
}
