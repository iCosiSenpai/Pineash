//
//  OldCertificateSection.swift
//  Pineash
//

import SwiftUI

#if os(macOS)
    /// Offers to remove the certificate of earlier versions from the device.
    struct OldCertificateSection: View {
        let device: DeviceCTL.Device
        @State private var certificates = DeviceCertificates.this

        var body: some View {
            let outdated = certificates.outdated[device.id] ?? []
            if !outdated.isEmpty {
                ForEach(outdated) { profile in
                    Section {
                        Notice(
                            kind: .attention,
                            title: Text("Old certificate on \(device.name)"),
                            message: Text("“\(profile.name)” came with earlier versions and is the same for everyone. It is no longer needed."),
                        )
                        HStack {
                            if let error = certificates.errorMessage {
                                Text(error)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                            }
                            Spacer()
                            if certificates.removing.contains(profile.id) {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Button("Remove") {
                                Task { await certificates.remove(profile, from: device) }
                            }
                            .disabled(certificates.removing.contains(profile.id))
                        }
                    }
                }
            } else if certificates.cleaned.contains(device.id) {
                Section {
                    Notice(kind: .success, title: Text("Old certificate removed from \(device.name)"))
                }
            }
        }
    }
#else
    import UIKit

    /// Leads the user to remove certificates shared by every copy of earlier
    /// versions. iOS lets nobody else remove them from the device itself.
    struct OldCertificateSection: View {
        @State private var certificate = LocalCertificateStore.this

        var body: some View {
            ForEach(certificate.sharedAuthorities) { authority in
                Section {
                    Notice(
                        kind: .attention,
                        title: Text("Remove the old certificate"),
                        message: authority.isPrivateKeyPublic
                            ? Text("This device trusts “\(authority.name)”, whose private key is public. Someone on the same network could impersonate secure websites.")
                            : Text("This device trusts “\(authority.name)”, which came with earlier versions and is the same for everyone. It is no longer needed."),
                    )
                    NumberedSteps(steps: [
                        SystemSettings.openingStep,
                        Text("Open General › VPN & Device Management, choose “\(authority.name)” and tap Remove Profile."),
                        Text("Come back here: this message goes away on its own."),
                    ])
                    Button("Open Settings") { SystemSettings.open() }
                } footer: {
                    Text("With \(AppIdentity.name) on a Mac, one click removes it.")
                }
            }
            if certificate.didRemoveSharedAuthority {
                Section {
                    Notice(kind: .success, title: Text("Old certificate removed"))
                }
            }
        }
    }

    @MainActor
    enum SystemSettings {
        /// Opens the page of installed profiles, or as close to it as iOS lets
        /// an app get: since iOS 18 every link ends up in Settings › Apps.
        static func open() {
            guard let url = URL(string: "App-prefs:General&path=ManagedConfigurationList") else { return }
            UIApplication.shared.open(url) { opened in
                guard !opened, let fallback = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(fallback)
            }
        }

        /// Names the detour, so the user does not think they are in the wrong
        /// place.
        static var openingStep: Text {
            if #available(iOS 18.0, *) {
                Text("Tap Open Settings. iOS opens its Apps page: tap the back arrow to reach the first one.")
            } else {
                Text("Tap Open Settings.")
            }
        }
    }
#endif
