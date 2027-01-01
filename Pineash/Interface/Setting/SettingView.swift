//
//  SettingView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

struct SettingView: View {
    @State private var store = AppStore.this
    @State private var downloads = Downloads.this
    #if os(iOS)
        @State private var certificate = LocalCertificateStore.this
    #else
        @State private var deviceManager = DeviceManager.this
    #endif
    @State private var downloadsSize: Int64?
    @State private var confirmingDelete = false
    @State private var confirmingReset = false

    var body: some View {
        NavigationStack {
            Form {
                #if os(iOS)
                    Section {
                        NavigationLink {
                            AccountView()
                        } label: {
                            LabeledContent("Accounts", value: store.accounts.count.formatted())
                        }
                        NavigationLink {
                            CertificateForm()
                        } label: {
                            LabeledContent("Certificate") { certificateStatus }
                        }
                    }
                #else
                    deviceSettings
                #endif
                storage
                privacy
                advanced
                about
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
        }
        .task(id: downloads.manifests.count) { downloadsSize = await Self.measureDownloads() }
        #if os(iOS)
            .task { await certificate.refreshStatus() }
        #endif
    }

    // MARK: - Sections

    #if os(iOS)
        @ViewBuilder
        private var certificateStatus: some View {
            switch certificate.status {
            case .unknown: ProgressView()
            case .trusted: Text("Trusted")
            case .notEnabled: Text("Turned off")
            case .notInstalled: Text("Not installed")
            }
        }
    #endif

    #if os(macOS)
        /// An app on the device cannot open these pages by itself.
        @ViewBuilder
        private var deviceSettings: some View {
            if let device = deviceManager.selectedDevice {
                Section {
                    OpenSettingsButton("Open Certificate Trust Settings", page: .certificateTrust, device: device)
                    OpenSettingsButton("Open VPN & Device Management", page: .profiles, device: device)
                } header: {
                    Label(device.name, systemImage: device.type.symbol)
                } footer: {
                    Text("Useful while you set up \(AppIdentity.name) on the device itself.")
                }
            }
        }
    #endif

    private var storage: some View {
        Section("Storage") {
            LabeledContent("Downloads", value: downloadsSize?.formatted(.byteCount(style: .file)) ?? "–")
            Button("Delete All Downloads", role: .destructive) { confirmingDelete = true }
                .disabled(downloads.manifests.isEmpty)
        }
        .confirmationDialog("Delete all downloads?", isPresented: $confirmingDelete) {
            Button("Delete All", role: .destructive) { downloads.removeAll() }
        } message: {
            Text("Apps already installed stay on your devices.")
        }
    }

    private var privacy: some View {
        Section {
            Toggle("Hide Account Details", isOn: $store.demoMode)
        } footer: {
            Text("Useful before taking a screenshot.")
        }
    }

    private var advanced: some View {
        Section("Advanced") {
            NavigationLink("Device Identifier") { DeviceIdentifierView() }
            NavigationLink("Logs") { LogView() }
            Button("Reset \(AppIdentity.name)", role: .destructive) { confirmingReset = true }
        }
        .confirmationDialog("Reset \(AppIdentity.name)?", isPresented: $confirmingReset) {
            Button("Reset and Quit", role: .destructive) { reset() }
        } message: {
            Text("Deletes every download and setting, then closes the app. Accounts stay in your Keychain.")
        }
    }

    private var about: some View {
        Section {
            LabeledContent("Version", value: version)
        } footer: {
            Text("Based on Asspp by Lakr Aream, released under the MIT License. Not affiliated with Apple.")
        }
    }

    // MARK: - Actions

    @concurrent
    private static func measureDownloads() async -> Int64 {
        let folder = documentsDirectory.appendingPathComponent("Packages")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    private func reset() {
        try? FileManager.default.removeItem(at: documentsDirectory)
        try? FileManager.default.removeItem(at: temporaryDirectory)
        #if canImport(UIKit)
            UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
        #else
            NSApp.terminate(nil)
        #endif
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            exit(0)
        }
    }
}

/// The identifier Apple associates with this copy of Pineash.
private struct DeviceIdentifierView: View {
    @State private var store = AppStore.this
    @State private var draft = ""
    @State private var confirmingChange = false

    private var normalized: String? {
        AppStore.normalizedDeviceIdentifier(draft)
    }

    var body: some View {
        Form {
            Section {
                TextField("Device Identifier", text: $draft)
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.characters)
                #endif
                Button("Generate a New One") { draft = DeviceIdentifier.random() }
            } footer: {
                if normalized == nil {
                    Text("Enter 12 characters from 0 to 9 and A to F.")
                        .foregroundStyle(.red)
                } else {
                    Text("Apple sees this as the device your accounts are signed in on, and limits how many you can use.")
                }
            }
            Section {
                Button("Save") { confirmingChange = true }
                    .disabled(normalized == nil || normalized == store.deviceIdentifier)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Device Identifier")
        .onAppear { draft = store.deviceIdentifier }
        .confirmationDialog("Change the device identifier?", isPresented: $confirmingChange) {
            Button("Change", role: .destructive) {
                guard let normalized else { return }
                store.deviceIdentifier = normalized
                draft = normalized
            }
        } message: {
            Text("Accounts already added may stop working and need to be added again.")
        }
    }
}
