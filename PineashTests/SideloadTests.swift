#if os(macOS)
    @testable import Pineash
    import Foundation
    import Testing

    struct SigningPlanTests {
        private static let udid = "DEVICE"
        private static let certificate = Data("certificate".utf8)
        private static let identity = SigningIdentity(name: "Me", certificate: certificate, fingerprint: "AB")

        private static func profile(
            _ pattern: String,
            days: Double = 30,
            devices: [String] = [udid],
            certificate: Data = certificate,
            debuggable: Bool = true,
            extra: [String: Any] = [:],
        ) throws -> ProvisioningProfile {
            let entitlements: [String: Any] = [
                "application-identifier": "TEAM123456.\(pattern)",
                "get-task-allow": debuggable,
                "keychain-access-groups": ["TEAM123456.*"],
            ].merging(extra) { $1 }
            return try #require(ProvisioningProfile(plist: [
                "Name": pattern,
                "TeamIdentifier": ["TEAM123456"],
                "ExpirationDate": Date.now.addingTimeInterval(days * 86400),
                "ProvisionedDevices": devices,
                "DeveloperCertificates": [certificate],
                "Entitlements": entitlements,
            ]))
        }

        private func makePlan(_ bundleID: String, extensions: [String] = [], _ profiles: [ProvisioningProfile]) -> SigningPlan? {
            .make(bundleID: bundleID, extensionIDs: extensions, deviceUDID: Self.udid, profiles: profiles, identities: [Self.identity])
        }

        @Test func prefersTheProfileMadeForTheApp() throws {
            let profiles = try [Self.profile("*", days: 300), Self.profile("com.example.app"), Self.profile("com.example.app", days: 90)]
            let plan = try #require(makePlan("com.example.app", profiles))
            #expect(plan.profile == profiles[2])
            #expect(makePlan("com.example.other", profiles)?.profile == profiles[0])
        }

        @Test func ignoresProfilesThatCannotWork() throws {
            let useless = try [
                Self.profile("*", days: -1),
                Self.profile("*", devices: ["another"]),
                Self.profile("*", certificate: Data("other".utf8)),
                Self.profile("*", debuggable: false),
                Self.profile("com.example.application"),
            ]
            #expect(makePlan("com.example.app", useless) == nil)
        }

        @Test func leavesOutExtensionsWithoutProfile() throws {
            let plan = try #require(makePlan("com.example.app", extensions: ["com.example.app.share"], [Self.profile("com.example.app")]))
            #expect(plan.extensionProfiles.isEmpty)
        }

        @Test func expiresWithTheFirstProfile() throws {
            let share = try Self.profile("com.example.app.share", days: 5)
            let plan = try #require(makePlan("com.example.app", extensions: ["com.example.app.share"], [Self.profile("com.example.app"), share]))
            #expect(plan.expirationDate == share.expirationDate)
        }

        @Test func grantsOnlyWhatTheProfileAllows() throws {
            let profile = try Self.profile("com.example.app", extra: [
                "aps-environment": "development",
                "com.apple.security.application-groups": ["group.mine"],
            ])
            let entitlements = SigningEntitlements(requested: [
                "application-identifier": "OLD.com.example.app",
                "get-task-allow": false,
                "aps-environment": "production",
                "com.apple.security.application-groups": ["group.theirs"],
                "com.apple.developer.icloud-services": ["CloudKit"],
                "keychain-access-groups": ["OLD.com.example.shared"],
                "beta-reports-active": true,
            ], profile: profile, bundleID: "com.example.app")
            #expect(entitlements.granted["application-identifier"] as? String == "TEAM123456.com.example.app")
            #expect(entitlements.granted["aps-environment"] as? String == "development")
            #expect(entitlements.granted["get-task-allow"] as? Bool == true)
            #expect(entitlements.granted["keychain-access-groups"] as? [String] == ["TEAM123456.com.example.app", "TEAM123456.com.example.shared"])
            #expect(entitlements.granted["com.apple.security.application-groups"] == nil)
            #expect(entitlements.missing == [.sharedData, .iCloud])
        }
    }

    struct SideloadSignerTests {
        private static let sample = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/Sample.ipa")

        /// Signs without a certificate, which `codesign` calls "-".
        private static func plan(extensionID: String?) throws -> SigningPlan {
            let profile = try #require(ProvisioningProfile(plist: [
                "TeamIdentifier": ["TEAM123456"],
                "ExpirationDate": Date.distantFuture,
                "Entitlements": ["application-identifier": "TEAM123456.*", "get-task-allow": true] as [String: Any],
            ], file: Data("profile".utf8)))
            return SigningPlan(
                identity: SigningIdentity(name: "", certificate: Data(), fingerprint: "-"),
                profile: profile,
                extensionProfiles: extensionID.map { [$0: profile] } ?? [:],
            )
        }

        @Test func opensAnIPA() async throws {
            let package = try await SideloadPackage.open(Self.sample)
            defer { package.discard() }
            #expect(package.info.name == "Sample")
            #expect(package.info.bundleID == "com.example.sample")
            #expect(!package.isProtected)
            #expect(SideloadChanges(package.info).problem == nil)
        }

        @Test func rejectsOtherFiles() async throws {
            let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).ipa")
            try Data("not a zip".utf8).write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            await #expect(throws: SideloadPackage.Failure.self) { try await SideloadPackage.open(file) }
        }

        @Test func renamesAndSignsTheAppAndItsExtension() async throws {
            let package = try await SideloadPackage.open(Self.sample)
            defer { package.discard() }
            var changes = SideloadChanges(package.info)
            changes.name = "Mine"
            changes.version = "9.1"
            changes.bundleID = "com.example.sample.copy"
            #expect(SideloadSigner.extensionIDs(in: package, changes: changes) == ["com.example.sample.copy.share"])

            let outcome = try await SideloadSigner.sign(package, changes: changes, plan: Self.plan(extensionID: "com.example.sample.copy.share"))
            #expect(outcome.missingFeatures == [.notifications, .sharedData])
            #expect(outcome.droppedExtensions) // the watch app

            let info = try SideloadPackage.readInfo(of: package.app)
            #expect(info.name == "Mine")
            #expect(info.version == "9.1")
            #expect(info.bundleID == "com.example.sample.copy")
            let strings = try #require(PropertyList.read(package.app.appending(path: "it.lproj/InfoPlist.strings")))
            #expect(strings["CFBundleDisplayName"] == nil)
            #expect(try SideloadPackage.readInfo(of: package.app.appending(path: "PlugIns/Share.appex")).bundleID == "com.example.sample.copy.share")
            #expect(!FileManager.default.fileExists(atPath: package.app.appending(path: "Watch").path))
        }

        @Test func dropsExtensionsTheCertificateDoesNotCover() async throws {
            let package = try await SideloadPackage.open(Self.sample)
            defer { package.discard() }
            _ = try await SideloadSigner.sign(package, changes: SideloadChanges(package.info), plan: Self.plan(extensionID: nil))
            #expect(!FileManager.default.fileExists(atPath: package.app.appending(path: "PlugIns/Share.appex").path))
        }

        @Test func validatesChanges() {
            var changes = SideloadChanges(.init(name: "A", bundleID: "com.a.b", version: "1.0", minimumOSVersion: "", executable: "A"))
            #expect(changes.problem == nil)
            changes.version = "1.0 beta"
            #expect(changes.problem == .invalidVersion)
            changes.version = "2"
            changes.bundleID = "com..b"
            #expect(changes.problem == .invalidBundleID)
            changes.bundleID = "com.a.b"
            changes.name = " "
            #expect(changes.problem == .emptyName)
        }

        @MainActor @Test func renewsBeforeExpiry() {
            let changes = SideloadChanges(.init(name: "A", bundleID: "com.a.b", version: "1.0", minimumOSVersion: "", executable: "A"))
            func app(days: Double) -> SideloadedApp {
                .init(deviceID: "D", changes: changes, archive: "a.ipa", expirationDate: .now.addingTimeInterval(days * 86400))
            }
            #expect(SideloadLibrary.needsRenewal(app(days: 2)))
            #expect(!SideloadLibrary.needsRenewal(app(days: 6)))
        }

        @Test func writesAValidXcodeProject() throws {
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            let project = try SigningProject.create(in: folder, bundleID: "com.example.app", teamID: "TEAM123456")
            #expect(PropertyList.read(project.appending(path: "project.pbxproj"))?["rootObject"] as? String == "A8")
        }
    }

    struct ExecutableProtectionTests {
        /// A header followed by one encryption command.
        private static func executable(cryptID: UInt32) -> Data {
            [0xFEED_FACF, 0x0100_000C, 0, 2, 1, 24, 0, 0, 0x2C, 24, 0x4000, 0x4000, cryptID, 0]
                .reduce(into: Data()) { data, value in withUnsafeBytes(of: UInt32(value).littleEndian) { data.append(contentsOf: $0) } }
        }

        @Test func detectsAppleDRM() {
            #expect(ExecutableProtection.isEncrypted(Self.executable(cryptID: 1)))
            #expect(!ExecutableProtection.isEncrypted(Self.executable(cryptID: 0)))
        }

        @Test func looksInsideUniversalFiles() {
            let slice = Self.executable(cryptID: 1)
            var data = [0xCAFE_BABE, 1, 0x0100_000C, 0, 28, UInt32(slice.count), 0]
                .reduce(into: Data()) { data, value in withUnsafeBytes(of: UInt32(value).bigEndian) { data.append(contentsOf: $0) } }
            data.append(slice)
            #expect(ExecutableProtection.isEncrypted(data))
        }

        @Test func survivesBrokenFiles() {
            let whole = Self.executable(cryptID: 1)
            for length in 0 ..< whole.count - 8 {
                #expect(!ExecutableProtection.isEncrypted(whole.prefix(length)))
            }
        }
    }

    struct DeviceProfileTests {
        /// What an iPhone running iOS 27 answers, with made up identifiers.
        private static let reply: [String: Any] = [
            "Status": "Acknowledged",
            "OrderedIdentifiers": ["7d62", "com.example.dns"],
            "ProfileMetadata": [
                "7d62": [
                    "PayloadDisplayName": "Asspp Local Installation CA",
                    "PayloadRemovalDisallowed": false,
                    "PayloadUUID": "9A5E",
                    "PayloadVersion": 1,
                ] as [String: Any],
                "com.example.dns": [
                    "PayloadDisplayName": "DNS",
                    "PayloadRemovalDisallowed": true,
                    "PayloadUUID": "A1E2",
                    "PayloadVersion": 2,
                ] as [String: Any],
            ],
        ]

        @Test func findsOnlyTheOldCertificate() {
            let profiles = DeviceProfiles.profiles(in: Self.reply)
            #expect(profiles.map(\.name) == ["Asspp Local Installation CA", "DNS"])
            #expect(profiles.map(\.isSharedAuthority) == [true, false])
            #expect(profiles.map(\.isRemovable) == [true, false])
        }

        @Test func asksToRemoveExactlyThatProfile() throws {
            let profile = try #require(DeviceProfiles.profiles(in: Self.reply).first)
            let request = try DeviceProfiles.removalRequest(for: profile)
            #expect(request["RequestType"] as? String == "RemoveProfile")
            let identifier = try PropertyList.parse(#require(request["ProfileIdentifier"] as? Data))
            #expect(identifier?["PayloadIdentifier"] as? String == "7d62")
            #expect(identifier?["PayloadUUID"] as? String == "9A5E")
        }
    }
#endif
