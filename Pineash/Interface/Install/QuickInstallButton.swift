//
//  QuickInstallButton.swift
//  Pineash
//

import SwiftUI

/// Gets a free app from a list with one tap: picks the account that can
/// download it, adds the app to it when needed, and installs.
struct QuickInstallButton: View {
    let listing: StoreListing

    @State private var store = AppStore.this
    @State private var center = InstallCenter.this
    #if os(macOS)
        @State private var deviceManager = DeviceManager.this
    #endif

    private var candidate: AppStore.Candidate? {
        store.candidates(for: listing).first
    }

    private var flow: InstallFlow? {
        center.flow(for: listing.id)
    }

    /// Paid apps and missing accounts or devices need the app's own page.
    private var canInstall: Bool {
        guard let candidate, candidate.offer.package.software.price == 0 else { return false }
        #if os(macOS)
            return deviceManager.selectedDevice != nil
        #else
            return true
        #endif
    }

    var body: some View {
        if let flow, flow.phase != .idle, flow.phase != .readyToInstall {
            status(of: flow)
        } else if canInstall {
            button
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .font(.subheadline.weight(.semibold))
        } else {
            (candidate?.offer.package ?? listing.package).priceText
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var button: some View {
        #if os(iOS)
            AppActionButton(package: candidate?.offer.package ?? listing.package) { install() }
        #else
            Button("Install") { install() }
                .accessibilityLabel(Text("Install \(listing.package.software.name)"))
        #endif
    }

    @ViewBuilder
    private func status(of flow: InstallFlow) -> some View {
        switch flow.phase {
        case .verified:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel(Text("Installed"))
        case .needsAuthorization, .deviceLocked, .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityLabel(Text("Needs attention"))
        case .idle, .acquiringLicense, .running, .readyToInstall:
            if let manifest = flow.manifest, flow.currentStep == .download {
                QuickDownloadProgress(manifest: manifest)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    private func install() {
        guard let candidate else { return }
        let package = candidate.offer.package
        #if os(macOS)
            guard let device = deviceManager.selectedDevice else { return }
            center.makeFlow(for: listing.id).start(package, accountID: candidate.id, on: device)
        #else
            center.makeFlow(for: listing.id).start(package, accountID: candidate.id)
        #endif
    }
}

/// Kept apart so its frequent updates redraw nothing else.
private struct QuickDownloadProgress: View {
    let manifest: PackageManifest

    var body: some View {
        ProgressView(value: manifest.state.percent)
            .progressViewStyle(.circular)
            .controlSize(.small)
            .accessibilityLabel(Text("Download"))
    }
}
