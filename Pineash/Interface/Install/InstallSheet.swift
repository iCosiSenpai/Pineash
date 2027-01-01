//
//  InstallSheet.swift
//  Pineash
//

#if os(iOS)
    import SwiftUI
    import UIKit

    /// Hands a downloaded app to iOS. Checks the certificate first: without it
    /// iOS fails with a message that explains nothing.
    struct InstallSheet: View {
        let manifest: PackageManifest

        @Environment(\.dismiss) private var dismiss
        @Environment(\.scenePhase) private var scenePhase
        @State private var certificate = LocalCertificateStore.this
        @State private var installer: Installer?
        @State private var errorMessage: String?
        @State private var skipsCertificateCheck = false
        @State private var showsAuthorizationHelp = false
        @State private var assertion = BackgroundAssertion()
        @State private var isMissing = false

        private var appName: String {
            manifest.package.software.name
        }

        private var canInstall: Bool {
            certificate.status == .trusted || skipsCertificateCheck
        }

        /// Closing now would interrupt the copy iOS is making.
        private var isTransferring: Bool {
            if case .sendingPayload = installer?.status {
                return true
            }
            return false
        }

        /// iOS has the whole app and installs it on its own from here.
        private var isHandedOver: Bool {
            if case .completed(.success) = installer?.status {
                return true
            }
            return false
        }

        var body: some View {
            NavigationStack {
                Form {
                    Section { AppHeader(package: manifest.package) }
                    if let errorMessage {
                        Section {
                            Notice(kind: .failure, title: Text("Something went wrong"), message: Text(errorMessage))
                            Button("Try Again") { restart() }
                        }
                    } else if canInstall {
                        progress
                    } else if certificate.status == .unknown {
                        Section { ProgressView().frame(maxWidth: .infinity) }
                    } else {
                        CertificateSteps()
                        Section {
                            Button("Install Anyway") { skipsCertificateCheck = true }
                        } footer: {
                            Text("Use this only if you already trusted the certificate and this page does not notice.")
                        }
                    }
                }
                .formStyle(.grouped)
                .navigationTitle("Install")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .disabled(isTransferring)
                    }
                }
            }
            .interactiveDismissDisabled(isTransferring)
            .task(id: scenePhase) {
                guard scenePhase == .active, installer == nil else { return }
                await certificate.refreshStatus()
            }
            .task(id: canInstall) {
                guard canInstall, installer == nil else { return }
                await start()
            }
            .onDisappear { finish() }
            .onChange(of: isHandedOver) { _, isHandedOver in
                if isHandedOver {
                    InstalledApps.this.remember(manifest.package)
                }
            }
        }

        // MARK: - Progress

        @ViewBuilder
        private var progress: some View {
            Section {
                switch installer?.status {
                case nil, .ready:
                    Label("Waiting for iOS to ask for confirmation…", systemImage: "hand.tap")
                    Button("Ask Again") { restart() }
                        .disabled(installer == nil)
                case .sendingManifest:
                    Label("Confirm the installation when iOS asks.", systemImage: "hand.tap")
                    Button("Ask Again") { restart() }
                case .sendingPayload:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Handing \(appName) to iOS…")
                    }
                case .completed(.success):
                    Notice(
                        kind: .success,
                        title: Text("iOS is installing \(appName)"),
                        message: Text("Follow its progress on the Home Screen."),
                    )
                case let .completed(.failure(error)):
                    Notice(kind: .failure, title: Text("Something went wrong"), message: Text(error.localizedDescription))
                    Button("Try Again") { restart() }
                }
            } footer: {
                if case .sendingPayload = installer?.status {
                    Text("Keep \(AppIdentity.name) open until this finishes.")
                }
            }

            if case .sendingManifest = installer?.status {
                Section {
                    Button("Open \(appName)") { openInstalled() }
                    if isMissing {
                        Text("\(appName) is not on this device yet.")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                } footer: {
                    Text("Does iOS say it is already installed? Then you only have to open it.")
                }
            }

            if isHandedOver {
                Section {
                    DisclosureGroup("The app does not open?", isExpanded: $showsAuthorizationHelp) {
                        AuthorizationGuide(appName: appName, accountID: manifest.account.id)
                    }
                }
            }
        }

        // MARK: - Actions

        /// The user may have installed this version before Pineash kept track.
        private func openInstalled() {
            guard InstalledApps.this.open(manifest.package) else {
                isMissing = true
                return
            }
            InstalledApps.this.remember(manifest.package)
            dismiss()
        }

        private func start() async {
            do {
                let identity = try certificate.identity()
                let host = await Installer.reachableHost()
                installer = try await Installer(
                    archive: manifest.package,
                    path: manifest.targetLocation,
                    identity: identity,
                    host: host,
                )
                // The transfer must survive the user leaving for the Home
                // Screen right after confirming.
                assertion.begin("Install")
                guard let installer else { return }
                await UIApplication.shared.open(installer.iTunesLink)
            } catch {
                errorMessage = error.localizedDescription
            }
        }

        /// Starts over with a new server: iOS closes the sockets of a suspended
        /// app, so the previous one may no longer answer.
        private func restart() {
            finish()
            errorMessage = nil
            Task { await start() }
        }

        private func finish() {
            installer?.destroy()
            installer = nil
            assertion.end()
        }
    }
#endif
