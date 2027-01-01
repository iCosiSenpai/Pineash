//
//  LaunchObstacle.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// Watches the device for the user removing what keeps an app from
    /// opening. Never opens the app to find out: that would interrupt them.
    enum LaunchObstacle {
        private static let patience: Duration = .seconds(15 * 60)

        /// Returns true once another attempt is worth making.
        @MainActor
        static func waitUntilGone(_ outcome: LaunchOutcome, on device: DeviceCTL.Device) async throws -> Bool {
            switch outcome {
            case .deviceLocked:
                return try await poll(every: .seconds(3)) { try await !DeviceCTL.isLocked(device) }
            case .needsAuthorization:
                // Signing in leaves no trace, but the app downloaded right
                // after it does.
                guard let before = try? await DeviceManager.this.installedBundleIDs(on: device) else { return false }
                return try await poll(every: .seconds(10)) {
                    try await !DeviceManager.this.installedBundleIDs(on: device).isSubset(of: before)
                }
            case .launched, .needsDeveloperTrust, .failed:
                return false
            }
        }

        @MainActor
        private static func poll(every interval: Duration, _ isGone: @MainActor () async throws -> Bool) async throws -> Bool {
            let deadline = ContinuousClock.now + patience
            while ContinuousClock.now < deadline {
                try await Task.sleep(for: interval)
                // The device may be briefly out of reach.
                if await (try? isGone()) == true {
                    return true
                }
            }
            return false
        }
    }
#endif
