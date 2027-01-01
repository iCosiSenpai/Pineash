//
//  DownloadView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import SwiftUI

struct DownloadView: View {
    @State private var downloads = Downloads.this
    #if os(iOS)
        @State private var updates = UpdateCenter.this
        @State private var installed = InstalledApps.this
    #endif

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Downloads")
                .navigationDestination(for: PackageManifest.self) { PackageView(manifest: $0) }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        NavigationLink {
                            AddDownloadView()
                        } label: {
                            Label("Download by Bundle ID", systemImage: "plus")
                        }
                    }
                }
        }
        #if os(iOS)
        .task { await updates.checkIfNeeded() }
        #endif
    }

    @ViewBuilder
    private var content: some View {
        if downloads.manifests.isEmpty {
            ContentUnavailableView {
                Label("No Downloads", systemImage: "arrow.down.circle")
            } description: {
                Text("Apps you download appear here, ready to install.")
            } actions: {
                Button("Search the App Store") { Navigator.this.section = .search }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            Form {
                #if os(iOS)
                    UpdatesSection()
                #endif
                let active = downloads.manifests.filter { !$0.completed }
                if !active.isEmpty {
                    Section("In Progress") {
                        ForEach(active) { DownloadRow(manifest: $0) }
                    }
                }
                let completed = downloads.manifests.filter(\.completed).sorted { $0.creation > $1.creation }
                #if os(iOS)
                    let waiting = completed.filter { installed.state(of: $0.package) != .installed }
                    let onDevice = completed.filter { installed.state(of: $0.package) == .installed }
                #else
                    let waiting = completed
                    let onDevice = [PackageManifest]()
                #endif
                if !waiting.isEmpty {
                    Section("Ready to Install") {
                        ForEach(waiting) { DownloadRow(manifest: $0) }
                    }
                }
                if !onDevice.isEmpty {
                    Section("Installed") {
                        ForEach(onDevice) { DownloadRow(manifest: $0) }
                    }
                }
            }
            .formStyle(.grouped)
            #if os(iOS)
                .refreshable { await updates.check() }
            #endif
        }
    }
}

struct DownloadRow: View {
    let manifest: PackageManifest
    @State private var downloads = Downloads.this
    @State private var confirmingDelete = false
    #if os(iOS)
        @State private var installed = InstalledApps.this
    #endif

    var body: some View {
        NavigationLink(value: manifest) {
            AppRow(package: manifest.package, detail: detail) {
                #if os(iOS)
                    if manifest.completed {
                        AppActionButton(package: manifest.package) { InstallCenter.this.present(manifest) }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                #endif
            }
        }
        .contextMenu {
            #if os(iOS)
                if manifest.completed, installed.state(of: manifest.package) == .installed {
                    Button("Install Again", systemImage: "arrow.down.app") { InstallCenter.this.present(manifest) }
                }
            #endif
            actions(inSwipe: false)
        }
        #if os(iOS)
            .swipeActions(allowsFullSwipe: false) { actions(inSwipe: true) }
            .accessibilityActions {
                if manifest.completed {
                    AppActionButton(package: manifest.package) { InstallCenter.this.present(manifest) }
                }
            }
        #endif
            // An alert, because a dialog points at the row, which moves while
            // the swipe closes.
            .alert("Delete this download?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) { downloads.delete(request: manifest) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The app stays on your device if you already installed it.")
            }
    }

    private var detail: Text {
        manifest.completed
            ? Text("Version \(manifest.package.software.version)")
            : Text(manifest.statusText)
    }

    /// A destructive button in a swipe makes the list remove the row at once,
    /// before the user confirmed anything, so there it is only coloured red.
    private func actions(inSwipe: Bool) -> some View {
        ForEach(downloads.getAvailableActions(for: manifest).reversed(), id: \.self) { action in
            let label = downloads.getActionLabel(for: action)
            Button(role: label.isDestructive && !inSwipe ? .destructive : nil) {
                if action == .delete {
                    confirmingDelete = true
                } else {
                    downloads.performDownloadAction(for: manifest, action: action)
                }
            } label: {
                Label(label.title, systemImage: label.systemImage)
            }
            .tint(label.isDestructive && inSwipe ? .red : nil)
        }
    }
}

#if os(iOS)
    /// Updates for apps downloaded here, with one button for all of them.
    struct UpdatesSection: View {
        @State private var updates = UpdateCenter.this
        @State private var messages: [String] = []

        var body: some View {
            Section {
                if updates.pending.isEmpty {
                    HStack {
                        Text(summary)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if updates.isChecking {
                            ProgressView()
                        } else {
                            Button("Check") { Task { await updates.check() } }
                                .buttonStyle(.borderless)
                        }
                    }
                } else {
                    ForEach(updates.pending) { update in
                        AppRow(
                            package: update.latest,
                            detail: Text("\(update.current.package.software.version) → \(update.latest.software.version)"),
                        ) {
                            Button("Update") { start(update) }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .disabled(updates.isUpdating)
                        }
                    }
                    Button {
                        Task { messages = await updates.updateAll() }
                    } label: {
                        HStack {
                            Text("Update All")
                            Spacer()
                            if updates.isUpdating {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(updates.isUpdating)
                }
                ForEach(messages, id: \.self) { message in
                    Notice(kind: .failure, title: Text("Could not update"), message: Text(message))
                }
            } header: {
                Text("Updates")
            } footer: {
                if !updates.pending.isEmpty {
                    Text("Updates download together. iOS asks you to confirm each installation.")
                } else if updates.failureCount > 0 {
                    Text("\(updates.failureCount) apps could not be checked. They may no longer be in the store.")
                }
            }
        }

        private var summary: LocalizedStringKey {
            if updates.isChecking {
                return "Checking for updates…"
            }
            return updates.lastChecked == nil ? "Not checked yet" : "Everything is up to date"
        }

        private func start(_ update: UpdateCenter.Update) {
            Task {
                do {
                    try await updates.update(update)
                    messages = []
                } catch {
                    messages = ["\(update.latest.software.name): \(error.localizedDescription)"]
                }
            }
        }
    }
#endif
