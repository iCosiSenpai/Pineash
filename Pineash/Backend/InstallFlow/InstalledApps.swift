//
//  InstalledApps.swift
//  Pineash
//

#if os(iOS)
    import UIKit

    /// Remembers what was installed from here. iOS does not tell an app which
    /// others are on the device, but it does say whether it could open one:
    /// that is how a removed app is noticed.
    @Observable
    @MainActor
    final class InstalledApps {
        static let this = InstalledApps()

        @ObservationIgnored
        private var _versions = Persist<[String: String]>(key: "InstalledVersions", defaultValue: [:])

        private var versions: [String: String] {
            get {
                access(keyPath: \.versions)
                return _versions.wrappedValue
            }
            set {
                withMutation(keyPath: \.versions) { _versions.wrappedValue = newValue }
            }
        }

        /// Why an app did not open, until the user has read about it.
        struct Problem {
            let appName: String
            /// iOS got it moments ago and is probably not done yet.
            let isInstalling: Bool
        }

        var problem: Problem?

        /// When iOS got each app, in this session.
        @ObservationIgnored
        private var handedOver: [String: Date] = [:]

        private static let installationTime: TimeInterval = 120

        private init() {}

        func state(of package: AppStore.AppPackage) -> InstallState {
            InstallState(installed: versions[package.id], offered: package.software.version)
        }

        func remember(_ package: AppStore.AppPackage) {
            versions[package.id] = package.software.version
            handedOver[package.id] = .now
        }

        /// Opens the app, or offers to install it again when it is gone.
        func openOrForget(_ package: AppStore.AppPackage) {
            guard !open(package) else { return }
            let isInstalling = handedOver[package.id].map { Date.now.timeIntervalSince($0) < Self.installationTime } ?? false
            if !isInstalling {
                versions[package.id] = nil
            }
            problem = Problem(appName: package.software.name, isInstalling: isInstalling)
        }

        /// Opens the app. Returns false when it is not on the device.
        func open(_ package: AppStore.AppPackage) -> Bool {
            Self.openApplication(package.id)
        }

        /// There is no public way to open an app without a link of its own.
        private static func openApplication(_ bundleID: String) -> Bool {
            let workspaceSelector = NSSelectorFromString("defaultWorkspace")
            let openSelector = NSSelectorFromString("openApplicationWithBundleID:")
            guard let workspaceClass = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
                  workspaceClass.responds(to: workspaceSelector),
                  let workspace = workspaceClass.perform(workspaceSelector)?.takeUnretainedValue() as? NSObject,
                  let method = class_getInstanceMethod(type(of: workspace), openSelector)
            else { return false }
            typealias Open = @convention(c) (NSObject, Selector, NSString) -> Bool
            return unsafeBitCast(method_getImplementation(method), to: Open.self)(workspace, openSelector, bundleID as NSString)
        }
    }
#endif
