//
//  InstalledListView.swift
//  Pineash
//

#if os(macOS)
    import SwiftUI

    /// Apps Pineash installed on the connected devices, and their updates.
    struct InstalledListView: View {
        @State private var deviceManager = DeviceManager.this

        var body: some View {
            NavigationStack {
                content
                    .navigationTitle("Installed")
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                Task { await refresh() }
                            } label: {
                                Label("Check for Updates", systemImage: "arrow.clockwise")
                            }
                            .disabled(deviceManager.isLoadingDevices || !deviceManager.checkingDevices.isEmpty)
                            .help("Check for Updates")
                        }
                    }
            }
            .task { await refresh() }
        }

        @ViewBuilder
        private var content: some View {
            if deviceManager.devices.isEmpty {
                ContentUnavailableView {
                    Label("No Device Connected", systemImage: "iphone.slash")
                } description: {
                    if deviceManager.isLoadingDevices {
                        Text("Looking for connected devices…")
                    } else {
                        Text(deviceManager.deviceError ?? String(localized: "Connect an iPhone or iPad with a cable, or keep one already paired on the same Wi-Fi."))
                    }
                } actions: {
                    Button("Look Again") { Task { await refresh() } }
                        .disabled(deviceManager.isLoadingDevices)
                }
            } else {
                Form {
                    ForEach(deviceManager.devices) { DeviceSection(device: $0) }
                }
                .formStyle(.grouped)
            }
        }

        private func refresh() async {
            await deviceManager.loadDevices()
            for device in deviceManager.devices {
                await deviceManager.loadApps(on: device)
                await deviceManager.checkForUpdates(on: device)
            }
        }
    }

    private struct DeviceSection: View {
        let device: DeviceCTL.Device
        @State private var deviceManager = DeviceManager.this

        private var apps: [DeviceManager.InstalledApp] {
            deviceManager.apps[device.id] ?? []
        }

        private var isUpdating: Bool {
            deviceManager.updatingDevices.contains(device.id)
        }

        var body: some View {
            let updates = deviceManager.availableUpdates(on: device)
            Section {
                if apps.isEmpty {
                    Text("No apps installed by \(AppIdentity.name) on this device yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(apps) { app in
                    InstalledAppRow(app: app, isUpdating: isUpdating) {
                        deviceManager.update([app], on: device)
                    }
                }
            } header: {
                HStack {
                    Label(device.name, systemImage: device.type.symbol)
                    Spacer()
                    if isUpdating {
                        Button("Stop") { deviceManager.stopUpdates(on: device) }
                    } else if !updates.isEmpty {
                        Button("Update All (\(updates.count))") {
                            deviceManager.updateAll(on: device)
                        }
                        .buttonStyle(.borderedProminent)
                    } else if deviceManager.checkingDevices.contains(device.id) {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            } footer: {
                if !apps.isEmpty {
                    Text("Only apps installed with \(AppIdentity.name) are listed here.")
                }
            }
        }
    }

    private struct InstalledAppRow: View {
        let app: DeviceManager.InstalledApp
        let isUpdating: Bool
        let update: () -> Void

        var body: some View {
            AppRow(package: app.info.package, detail: detail) {
                switch app.state {
                case .available:
                    Button("Update", action: update)
                        .disabled(isUpdating)
                case .checking, .installing:
                    ProgressView()
                        .controlSize(.small)
                case let .downloading(manifest):
                    DownloadProgress(manifest: manifest)
                        .frame(width: 150)
                case .upToDate:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel(Text("Up to date"))
                case .unknown, .failed:
                    EmptyView()
                }
            }
        }

        private var detail: Text {
            let version = app.info.package.software.version
            return switch app.state {
            case let .available(latest): Text("\(version) → \(latest.software.version)")
            case .installing: Text("Installing…")
            case let .failed(message): Text(message).foregroundStyle(.red)
            default: Text("Version \(version)")
            }
        }
    }
#endif
