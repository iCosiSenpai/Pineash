//
//  DeviceInstallSection.swift
//  Pineash
//

#if os(macOS)
    import SwiftUI

    /// Installs over the cable with one button and reports whether the app
    /// really opens.
    struct DeviceInstallSection: View {
        let package: AppStore.AppPackage
        let accountID: String?

        @State private var deviceManager = DeviceManager.this
        @State private var center = InstallCenter.this
        @State private var downloads = Downloads.this

        private var flow: InstallFlow? {
            center.flow(for: package.id)
        }

        private var isDownloaded: Bool {
            downloads.downloadRequest(forArchive: package)?.completed == true
        }

        private var installTitle: LocalizedStringKey {
            if flow?.phase == .verified {
                return "Install Again"
            }
            return isDownloaded ? "Install" : "Download and Install"
        }

        var body: some View {
            Section {
                DeviceRow(isDisabled: flow?.isRunning == true)
                    .onChange(of: deviceManager.selectedDeviceID) { center.clear(package.id) }
                if let flow, flow.phase != .idle {
                    if let device = flow.device, flow.phase == .verified {
                        Notice(
                            kind: .success,
                            title: Text("Installed on \(device.name)"),
                            message: Text("\(package.software.name) opened correctly."),
                        )
                    } else {
                        InstallJourneyView(flow: flow, appName: package.software.name)
                    }
                }
                // While something needs attention the journey offers the one
                // button that helps.
                if flow?.needsAttention != true {
                    HStack {
                        Spacer()
                        if let flow, flow.isRunning {
                            Button("Cancel", role: .cancel) { flow.cancel() }
                        } else {
                            Button(installTitle) { install() }
                                .buttonStyle(.borderedProminent)
                                .disabled(deviceManager.selectedDevice == nil || accountID == nil)
                        }
                    }
                    .controlSize(.large)
                }
            }
        }

        private func install() {
            guard let device = deviceManager.selectedDevice, let accountID else { return }
            center.makeFlow(for: package.id).start(package, accountID: accountID, on: device)
        }
    }

    /// Chooses the device to install on, or explains how to connect one.
    struct DeviceRow: View {
        let isDisabled: Bool
        @State private var deviceManager = DeviceManager.this

        var body: some View {
            HStack {
                if deviceManager.devices.isEmpty {
                    Label {
                        Text(deviceManager.isLoadingDevices
                            ? "Looking for connected devices…"
                            : "Connect an iPhone or iPad with a cable, or keep one already paired on the same Wi-Fi.")
                    } icon: {
                        Image(systemName: "cable.connector")
                    }
                    .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    Picker(selection: $deviceManager.selectedDeviceID) {
                        ForEach(deviceManager.devices) { device in
                            Text("\(device.name) (\(device.type.osVersionPrefix) \(device.osVersionNumber))")
                                .tag(Optional(device.id))
                        }
                    } label: {
                        Label("Install on", systemImage: deviceManager.selectedDevice?.type.symbol ?? "iphone")
                    }
                    .disabled(isDisabled)
                }
                Button {
                    Task { await deviceManager.loadDevices() }
                } label: {
                    Label("Refresh Devices", systemImage: "arrow.clockwise")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .disabled(deviceManager.isLoadingDevices)
                .help("Refresh Devices")
            }
            .task {
                if deviceManager.selectedDevice == nil {
                    await deviceManager.loadDevices()
                }
            }
            if let error = deviceManager.deviceError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
    }
#endif
