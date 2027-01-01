//
//  AuthorizationGuide.swift
//  Pineash
//

import SwiftUI

/// Explains Apple's one-time authorization, which only the user can complete
/// on the device, and takes them to where it happens.
struct AuthorizationGuide: View {
    let appName: String
    let accountID: String?
    #if os(macOS)
        let device: DeviceCTL.Device?
        @State private var errorMessage: String?
    #endif

    @State private var store = AppStore.this
    @Environment(\.openURL) private var openURL

    private var account: String {
        guard let accountID, !store.demoMode else {
            return String(localized: "the account that downloaded it")
        }
        return accountID
    }

    var body: some View {
        Notice(
            kind: .attention,
            title: Text("Installed, but not authorized to open"),
            message: Text("It happens only the first time you use this account on this device. Do these steps once: from then on its apps open normally, even if you switch back to another account."),
        )
        NumberedSteps(steps: [
            Text("Open the App Store on the device, tap your picture and sign out. Leave iCloud signed in."),
            Text("Sign in there with \(account)."),
            lastStep,
        ])
        #if os(macOS)
            if let device {
                Button("Open App Store on \(device.name)") { openAppStore(on: device) }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        #else
            Button("Open App Store") {
                if let url = URL(string: "itms-apps://apps.apple.com") {
                    openURL(url)
                }
            }
        #endif
    }

    private var lastStep: Text {
        #if os(macOS)
            Text("Download any free app there. \(AppIdentity.name) notices and opens \(appName) on its own.")
        #else
            Text("Download any free app from the App Store, then open \(appName).")
        #endif
    }

    #if os(macOS)
        private func openAppStore(on device: DeviceCTL.Device) {
            Task {
                do {
                    try await DeviceCTL.openAppStore(on: device)
                    errorMessage = nil
                } catch {
                    errorMessage = DeviceManager.describe(error)
                }
            }
        }
    #endif
}
