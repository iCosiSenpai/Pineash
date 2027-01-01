//
//  CertificateGuide.swift
//  Pineash
//

#if os(iOS)
    import SwiftUI

    /// What is left to do before iOS installs apps from here. Follows the user:
    /// each step appears once iOS reports the previous one as done.
    struct CertificateSteps: View {
        @State private var certificate = LocalCertificateStore.this
        @State private var errorMessage: String?
        @State private var assertion = BackgroundAssertion()
        @Environment(\.openURL) private var openURL
        @Environment(\.scenePhase) private var scenePhase

        var body: some View {
            Group {
                if certificate.status == .notEnabled {
                    enabling
                } else {
                    installing
                }
            }
            .task(id: scenePhase) {
                _ = try? certificate.identity()
                while scenePhase == .active, !Task.isCancelled {
                    await certificate.refreshStatus()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }

        private var installing: some View {
            Section {
                Text("iOS only installs apps from a server it trusts. \(AppIdentity.name) created a certificate that exists only on this device and is valid only for this device.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                NumberedSteps(steps: [
                    Text("Tap Download Certificate and allow the profile."),
                    SystemSettings.openingStep,
                    Text("Tap Profile Downloaded near the top, then Install."),
                    Text("Come back here for the last step."),
                ])
                Button("Download Certificate") { download() }
                Button("Open Settings") { SystemSettings.open() }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }

        private var enabling: some View {
            Section {
                Notice(
                    kind: .attention,
                    title: Text("One switch is left"),
                    message: Text("“\(certificate.displayName)” is installed, but iOS keeps it off until you turn it on."),
                )
                NumberedSteps(steps: [
                    SystemSettings.openingStep,
                    Text("Open General › About and scroll to the end, to Certificate Trust Settings."),
                    Text("Turn on “\(certificate.displayName)”, then come back here."),
                ])
                Button("Open Settings") { SystemSettings.open() }
            } footer: {
                Text("With \(AppIdentity.name) on a Mac, Settings opens this exact page for you.")
            }
        }

        private func download() {
            Task {
                do {
                    let identity = try certificate.identity()
                    let url = try await CertificateServer.shared.url(for: identity.authorityCertificate)
                    // Safari may need a few seconds before it asks for the file.
                    assertion.begin("Certificate")
                    openURL(url)
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    struct CertificateSheet: View {
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                CertificateForm()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { dismiss() }
                        }
                    }
            }
        }
    }

    struct CertificateForm: View {
        @State private var certificate = LocalCertificateStore.this
        @State private var confirmingReplacement = false
        @State private var errorMessage: String?
        @Environment(\.scenePhase) private var scenePhase

        var body: some View {
            Form {
                OldCertificateSection()
                if certificate.status == .trusted {
                    Section {
                        Notice(
                            kind: .success,
                            title: Text("This device trusts the certificate"),
                            message: Text("Apps can be installed directly from \(AppIdentity.name)."),
                        )
                        LabeledContent("Name", value: certificate.displayName)
                    }
                    Section {
                        Button("Create a New Certificate", role: .destructive) { confirmingReplacement = true }
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    } footer: {
                        Text("The current one stops working and can be removed from Settings.")
                    }
                } else {
                    CertificateSteps()
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Certificate")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await certificate.refreshStatus()
            }
            .confirmationDialog("Create a new certificate?", isPresented: $confirmingReplacement) {
                Button("Create", role: .destructive) {
                    do {
                        try certificate.regenerate()
                        errorMessage = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } message: {
                Text("You will have to install and trust the new one.")
            }
        }
    }
#endif
