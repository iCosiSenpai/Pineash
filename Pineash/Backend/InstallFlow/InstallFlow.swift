//
//  InstallFlow.swift
//  Pineash
//

import ApplePackage
import Foundation

/// Takes one app from the App Store to a device with a single action.
///
/// On the Mac it downloads, installs over the cable and opens the app once, so
/// "installed" is only reported for an app that really starts. On iPhone and
/// iPad iOS asks for the last confirmation, so the flow ends when the app is
/// ready to install.
@Observable
@MainActor
final class InstallFlow: Identifiable {
    enum Step: Int, CaseIterable, Comparable {
        case download
        case install
        #if os(macOS)
            case launch
        #endif

        static func < (lhs: Step, rhs: Step) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    enum Phase: Equatable {
        case idle
        /// Adding a free app to the account, like the store's Get button.
        case acquiringLicense
        case running(Step)
        case readyToInstall
        /// Installed and opened successfully.
        case verified
        case needsAuthorization
        case deviceLocked
        case failed(Step, String)
    }

    nonisolated let id: String
    private(set) var phase: Phase = .idle
    private(set) var manifest: PackageManifest?
    private(set) var accountID: String?

    @ObservationIgnored
    private var package: AppStore.AppPackage?

    @ObservationIgnored
    private var task: Task<Void, Never>?

    #if os(macOS)
        private(set) var device: DeviceCTL.Device?
    #endif

    init(id: String) {
        self.id = id
    }

    var isRunning: Bool {
        switch phase {
        case .acquiringLicense, .running: true
        default: false
        }
    }

    /// Whether the flow stopped and is waiting for the user.
    var needsAttention: Bool {
        switch phase {
        case .needsAuthorization, .deviceLocked, .failed: true
        default: false
        }
    }

    /// The step in progress, or the one that needs attention.
    var currentStep: Step? {
        switch phase {
        case .idle: nil
        case .acquiringLicense: .download
        case let .running(step), let .failed(step, _): step
        case .readyToInstall: .install
        case .verified: nil
        case .needsAuthorization, .deviceLocked: Step.allCases.last
        }
    }

    func isDone(_ step: Step) -> Bool {
        switch phase {
        case .idle: false
        case .verified: true
        default: currentStep.map { step < $0 } ?? false
        }
    }

    // MARK: - Actions

    #if os(macOS)
        func start(_ package: AppStore.AppPackage, accountID: String, on device: DeviceCTL.Device) {
            self.device = device
            begin(package, accountID: accountID)
        }

        /// Opens the installed app again, for instance after the device was
        /// unlocked or authorized.
        func retryLaunch() {
            guard !isRunning, let device else { return }
            task?.cancel()
            task = Task { await perform { try await self.launch(on: device) } }
        }
    #else
        func start(_ package: AppStore.AppPackage, accountID: String) {
            begin(package, accountID: accountID)
        }
    #endif

    func retry() {
        guard !isRunning, let package, let accountID else { return }
        begin(package, accountID: accountID)
    }

    func cancel() {
        task?.cancel()
        if let manifest, !manifest.completed {
            Downloads.this.suspend(request: manifest)
        }
        #if os(macOS)
            if let device {
                DeviceManager.this.cancel(id, on: device)
            }
        #endif
        phase = .idle
    }

    // MARK: - Steps

    private func begin(_ package: AppStore.AppPackage, accountID: String) {
        guard !isRunning else { return }
        task?.cancel()
        self.package = package
        self.accountID = accountID
        manifest = nil
        phase = .running(.download)
        task = Task { await perform { try await self.run(package, accountID: accountID) } }
    }

    private func perform(_ body: @MainActor () async throws -> Void) async {
        do {
            try await body()
        } catch where Task.isCancelled {
            // cancel() already reset the phase, and a new run may own it now.
        } catch is CancellationError {
            phase = .idle
        } catch {
            logger.warning("install flow for \(id) failed: \(StoreDiagnostics.errorSummary(error))")
            phase = .failed(currentStep ?? .download, Self.describe(error))
        }
    }

    private func run(_ package: AppStore.AppPackage, accountID: String) async throws {
        phase = .running(.download)
        let manifest = try await obtain(package, accountID: accountID)
        self.manifest = manifest
        try await manifest.waitUntilDownloaded()
        try Task.checkCancellation()

        #if os(macOS)
            guard let device else { return }
            phase = .running(.install)
            try await DeviceManager.this.install(manifest, on: device)
            try Task.checkCancellation()
            try await launch(on: device)
        #else
            phase = .readyToInstall
            InstallCenter.this.present(manifest)
        #endif
    }

    private func obtain(_ package: AppStore.AppPackage, accountID: String) async throws -> PackageManifest {
        do {
            return try await Downloads.this.obtain(package, accountID: accountID)
        } catch ApplePackageError.licenseRequired where package.software.price == 0 {
            phase = .acquiringLicense
            try await StoreCatalog.acquireLicense(for: package, accountID: accountID)
            try Task.checkCancellation()
            phase = .running(.download)
            return try await Downloads.this.obtain(package, accountID: accountID)
        }
    }

    #if os(macOS)
        private func launch(on device: DeviceCTL.Device) async throws {
            phase = .running(.launch)
            let outcome = try await DeviceManager.this.verifyLaunch(bundleID: id, on: device)
            try Task.checkCancellation()
            switch outcome {
            case .launched:
                if let accountID {
                    DeviceManager.this.rememberAuthorization(of: accountID, on: device)
                }
                phase = .verified
                return
            case .needsAuthorization:
                phase = .needsAuthorization
            case .deviceLocked:
                phase = .deviceLocked
            case .needsDeveloperTrust:
                phase = .failed(.launch, String(localized: "iOS rejected the app's signature."))
            case let .failed(message):
                phase = .failed(.launch, message)
            }
            // Carries on without another click once the user did their part.
            if try await LaunchObstacle.waitUntilGone(outcome, on: device) {
                try await launch(on: device)
            }
        }
    #endif

    private static func describe(_ error: Error) -> String {
        #if os(macOS)
            DeviceManager.describe(error)
        #else
            error.localizedDescription
        #endif
    }
}

/// Keeps flows alive while the user moves around the app.
@Observable
@MainActor
final class InstallCenter {
    static let this = InstallCenter()

    private(set) var flows: [String: InstallFlow] = [:]

    private init() {}

    var activeFlows: [InstallFlow] {
        flows.values.filter(\.isRunning).sorted { $0.id < $1.id }
    }

    func flow(for packageID: String) -> InstallFlow? {
        flows[packageID]
    }

    func makeFlow(for packageID: String) -> InstallFlow {
        if let flow = flows[packageID] {
            return flow
        }
        let flow = InstallFlow(id: packageID)
        flows[packageID] = flow
        return flow
    }

    #if os(iOS)
        /// Downloads waiting for iOS to ask for confirmation, one at a time.
        private(set) var awaitingInstall: [PackageManifest] = []

        /// The one on screen. Setting it to nil moves on to the next.
        var presented: PackageManifest? {
            get { awaitingInstall.first }
            set {
                if let newValue {
                    present(newValue)
                } else if !awaitingInstall.isEmpty {
                    awaitingInstall.removeFirst()
                }
            }
        }

        func present(_ manifest: PackageManifest) {
            guard !awaitingInstall.contains(where: { $0.id == manifest.id }) else { return }
            awaitingInstall.append(manifest)
        }
    #endif

    func clear(_ packageID: String) {
        guard flows[packageID]?.isRunning != true else { return }
        flows[packageID] = nil
    }
}
