//
//  AppActionButton.swift
//  Pineash
//

#if os(iOS)
    import SwiftUI

    /// The one thing to do with an app: install it, update it, or open it when
    /// it is already on the device.
    struct AppActionButton: View {
        let package: AppStore.AppPackage
        /// The app still has to be downloaded first.
        var needsDownload = false
        let install: () -> Void

        @State private var installed = InstalledApps.this

        var body: some View {
            Button(title) {
                if installed.state(of: package) == .installed {
                    installed.openOrForget(package)
                } else {
                    install()
                }
            }
        }

        private var title: LocalizedStringKey {
            switch installed.state(of: package) {
            case .notInstalled: needsDownload ? "Download and Install" : "Install"
            case .outdated: "Update"
            case .installed: "Open"
            }
        }
    }

    /// A full-width button that stands on its own in a form.
    struct ProminentRowButtonStyle: PrimitiveButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Button(role: configuration.role, action: configuration.trigger) {
                configuration.label
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    extension PrimitiveButtonStyle where Self == ProminentRowButtonStyle {
        static var prominentRow: ProminentRowButtonStyle {
            .init()
        }
    }
#endif
