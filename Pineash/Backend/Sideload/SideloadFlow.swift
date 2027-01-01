//
//  SideloadFlow.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// Takes an app from a file to a device: signs it with the user's own
    /// certificate, installs it and opens it once to check that it works.
    @Observable
    @MainActor
    final class SideloadFlow {
        static let this = SideloadFlow()

        enum Step: Int, CaseIterable {
            case sign
            case install
            case launch
        }

        enum Phase: Equatable {
            case ready
            case running(Step)
            /// No certificate or profile fits: Xcode has to create one.
            case needsSigning
            case needsDeveloperMode
            case needsDeveloperTrust
            /// Only for protected apps, which keep Apple's rules.
            case needsAuthorization
            case deviceLocked
            case installed
            case failed(Step, String)
        }

        private(set) var isOpening = false
        private(set) var openingError: String?
        private(set) var package: SideloadPackage?
        var changes: SideloadChanges?
        private(set) var phase: Phase = .ready
        private(set) var device: DeviceCTL.Device?
        private(set) var plan: SigningPlan?
        private(set) var outcome: SideloadSigner.Outcome?
        /// The app got an ID of its own because the original one is taken.
        private(set) var isSeparateCopy = false

        @ObservationIgnored
        private var task: Task<Void, Never>?

        @ObservationIgnored
        private var openingTask: Task<Void, Never>?

        private init() {}

        var isRunning: Bool {
            if case .running = phase {
                return true
            }
            return false
        }

        var steps: [Step] {
            package?.isProtected == true ? [.install, .launch] : Step.allCases
        }

        var currentStep: Step? {
            switch phase {
            case let .running(step), let .failed(step, _): step
            case .needsSigning, .needsDeveloperMode: .sign
            case .needsDeveloperTrust, .needsAuthorization, .deviceLocked: .launch
            case .ready, .installed: nil
            }
        }

        // MARK: - Opening

        func open(_ file: URL) {
            guard !isRunning else { return }
            close()
            isOpening = true
            openingTask = Task {
                defer { isOpening = false }
                do {
                    let package = try await SideloadPackage.open(file)
                    guard !Task.isCancelled else { return package.discard() }
                    self.package = package
                    changes = SideloadChanges(package.info)
                } catch {
                    guard !Task.isCancelled else { return }
                    logger.warning("could not open an IPA: \(error.localizedDescription)")
                    openingError = error.localizedDescription
                }
            }
        }

        func close() {
            openingTask?.cancel()
            task?.cancel()
            if let device, let changes {
                DeviceManager.this.cancel(changes.bundleID, on: device)
            }
            package?.discard()
            package = nil
            changes = nil
            plan = nil
            outcome = nil
            device = nil
            openingError = nil
            isSeparateCopy = false
            phase = .ready
        }

        // MARK: - Checking ahead

        /// Looks at the chosen device before the user starts, so that a taken
        /// ID or a missing certificate is dealt with early.
        func prepare(for device: DeviceCTL.Device) async {
            guard let package, !package.isProtected, !isRunning else { return }
            await avoidTakenID(of: package, on: device)
            guard let changes else { return }
            plan = await SigningPlan.find(bundleID: changes.bundleID, deviceUDID: device.udid)
        }

        /// iOS refuses to replace an app that somebody else signed. A copy with
        /// its own ID works, and leaves the other one and its data alone.
        private func avoidTakenID(of package: SideloadPackage, on device: DeviceCTL.Device) async {
            let original = package.info.bundleID
            guard changes?.bundleID == original,
                  !SideloadLibrary.this.contains(original, on: device),
                  let installed = try? await DeviceCTL.listApps(for: device, bundleID: original),
                  let existing = installed.first, !existing.builtByDeveloper,
                  self.package?.id == package.id, changes?.bundleID == original
            else { return }
            changes?.bundleID = original + ".copy"
            isSeparateCopy = true
        }

        // MARK: - Installing

        func start(on device: DeviceCTL.Device) {
            guard !isRunning, let package, let changes else { return }
            self.device = device
            outcome = nil
            run {
                if package.isProtected {
                    try await self.install(package.archive, id: package.info.bundleID, on: device)
                } else {
                    try await self.signAndInstall(package, changes: changes, on: device)
                }
            }
        }

        func retryLaunch() {
            guard !isRunning, let device, let id = changes?.bundleID else { return }
            run { try await self.launch(id, on: device) }
        }

        func stop() {
            task?.cancel()
            if let device, let changes {
                DeviceManager.this.cancel(changes.bundleID, on: device)
            }
            phase = .ready
        }

        private func run(_ body: @escaping @MainActor () async throws -> Void) {
            task?.cancel()
            task = Task {
                do {
                    try await body()
                } catch where Task.isCancelled {
                    // stop() or close() already reset the phase.
                } catch is CancellationError {
                    phase = .ready
                } catch {
                    logger.warning("sideload failed: \(error.localizedDescription)")
                    phase = .failed(currentStep ?? .install, DeviceManager.describe(error))
                }
            }
        }

        private func signAndInstall(_ package: SideloadPackage, changes: SideloadChanges, on device: DeviceCTL.Device) async throws {
            phase = .running(.sign)
            guard !device.isDeveloperModeOff else {
                phase = .needsDeveloperMode
                return
            }
            let plan = try await waitForPlan(package, changes: changes, on: device)
            self.plan = plan
            phase = .running(.sign)

            // Signing changes the files, so every attempt starts from the original.
            let copy = try await SideloadPackage.open(package.archive)
            defer { copy.discard() }
            outcome = try await SideloadSigner.sign(copy, changes: changes, plan: plan)
            try Task.checkCancellation()

            phase = .running(.install)
            try await DeviceManager.this.install(copy.app, bundleID: changes.bundleID, on: device)
            try SideloadLibrary.this.remember(package, changes: changes, expirationDate: plan.expirationDate, on: device)
            try await launch(changes.bundleID, on: device)
        }

        /// Carries on by itself as soon as Xcode created what was missing.
        private func waitForPlan(_ package: SideloadPackage, changes: SideloadChanges, on device: DeviceCTL.Device) async throws -> SigningPlan {
            let extensionIDs = SideloadSigner.extensionIDs(in: package, changes: changes)
            while true {
                if let plan = await SigningPlan.find(bundleID: changes.bundleID, extensionIDs: extensionIDs, deviceUDID: device.udid) {
                    return plan
                }
                try Task.checkCancellation()
                phase = .needsSigning
                try await Task.sleep(for: .seconds(3))
            }
        }

        private func install(_ file: URL, id: String, on device: DeviceCTL.Device) async throws {
            phase = .running(.install)
            try await DeviceManager.this.install(file, bundleID: id, on: device)
            try await launch(id, on: device)
        }

        private func launch(_ id: String, on device: DeviceCTL.Device) async throws {
            try Task.checkCancellation()
            phase = .running(.launch)
            let result = try await DeviceManager.this.verifyLaunch(bundleID: id, on: device)
            try Task.checkCancellation()
            switch result {
            case .launched:
                phase = .installed
                return
            case .needsAuthorization: phase = .needsAuthorization
            case .deviceLocked: phase = .deviceLocked
            case .needsDeveloperTrust: phase = .needsDeveloperTrust
            case let .failed(message): phase = .failed(.launch, message)
            }
            if try await LaunchObstacle.waitUntilGone(result, on: device) {
                try await launch(id, on: device)
            }
        }
    }
#endif
