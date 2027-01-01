#if os(macOS)
    @testable import Pineash
    import Foundation
    import Testing

    struct LaunchCheckTests {
        /// Captured from `devicectl device process launch -j` on a device that
        /// was never signed in with the account that bought the app.
        private static let fairPlayReport = Data("""
        {"error":{"code":10002,"domain":"com.apple.dt.CoreDeviceError","userInfo":{
          "NSLocalizedDescription":{"string":"The application failed to launch."},
          "NSUnderlyingError":{"error":{"code":3,"domain":"FBSOpenApplicationServiceErrorDomain","userInfo":{
            "BSErrorCodeDescription":{"string":"ProcessExited"},
            "NSUnderlyingError":{"error":{"code":32,"domain":"FBProcessExit","userInfo":{
              "BSErrorCodeDescription":{"string":"fairplay"},
              "NSLocalizedFailureReason":{"string":"The process was unable to launch due to a FairPlay failure."}
            }}}
          }}}
        }},"info":{"outcome":"failed"}}
        """.utf8)

        @Test func recognizesMissingAuthorization() throws {
            let error = try #require(NSError.deviceControlError(fromReport: Self.fairPlayReport))
            #expect(LaunchCheck.classify(error) == .needsAuthorization)
        }

        @Test func recognizesLockedDevice() {
            let locked = NSError(domain: "FBSOpenApplicationErrorDomain", code: 7, userInfo: [LaunchCheck.reasonKey: "Locked"])
            let error = NSError(domain: "com.apple.dt.CoreDeviceError", code: 10002, userInfo: [NSUnderlyingErrorKey: locked])
            #expect(LaunchCheck.classify(error) == .deviceLocked)
        }

        @Test func recognizesUntrustedDeveloper() {
            let refused = NSError(domain: "FBSOpenApplicationErrorDomain", code: 3, userInfo: [LaunchCheck.reasonKey: "Security"])
            let error = NSError(domain: "com.apple.dt.CoreDeviceError", code: 10002, userInfo: [NSUnderlyingErrorKey: refused])
            #expect(LaunchCheck.classify(error) == .needsDeveloperTrust)
        }

        @Test func keepsTheReasonOfOtherFailures() {
            let crash = NSError(domain: "FBProcessExit", code: 5, userInfo: [
                LaunchCheck.reasonKey: "crash",
                NSLocalizedFailureReasonErrorKey: "The process crashed.",
            ])
            let error = NSError(domain: "com.apple.dt.CoreDeviceError", code: 10002, userInfo: [NSUnderlyingErrorKey: crash])
            #expect(LaunchCheck.classify(error) == .failed("The process crashed."))
        }

        @Test func simulatorsAreNotOfferedAsDevices() throws {
            func device(_ name: String, reality: String) -> String {
                """
                {"identifier":"\(name)","connectionProperties":{"pairingState":"paired","tunnelState":"disconnected","lastConnectionDate":"2026-12-31T18:00:00.000Z"},
                 "deviceProperties":{"name":"\(name)","osVersionNumber":"27.2.1","osBuildUpdate":"24C1"},
                 "hardwareProperties":{"deviceType":"iPhone","marketingName":"iPhone","reality":"\(reality)"}}
                """
            }
            let report = "{\"result\":{\"devices\":[\(device("Sim", reality: "simulated")),\(device("Mine", reality: "physical"))]}}"
            #expect(try DeviceCTL.devices(fromReport: Data(report.utf8)).map(\.name) == ["Mine"])
        }

        @Test func successHasNoError() {
            #expect(NSError.deviceControlError(fromReport: Data(#"{"info":{"outcome":"success"},"result":{}}"#.utf8)) == nil)
        }
    }
#endif
