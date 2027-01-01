//
//  OpenSettingsButton.swift
//  Pineash
//

#if os(macOS)
    import SwiftUI

    /// Takes the device straight to a page of its Settings.
    struct OpenSettingsButton: View {
        let title: LocalizedStringKey
        let page: DeviceCTL.SettingsPage
        let device: DeviceCTL.Device

        @State private var errorMessage: String?

        init(_ title: LocalizedStringKey, page: DeviceCTL.SettingsPage, device: DeviceCTL.Device) {
            self.title = title
            self.page = page
            self.device = device
        }

        var body: some View {
            Button(title) {
                Task {
                    do {
                        try await DeviceCTL.openSettings(page, on: device)
                        errorMessage = nil
                    } catch {
                        errorMessage = DeviceManager.describe(error)
                    }
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }
#endif
