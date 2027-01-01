//
//  DeviceCTL.swift
//  Pineash
//
//  Created by luca on 09.10.2025.
//

#if os(macOS)
    import AnyCodable
    import Foundation

    enum DeviceCTL {
        private static let executablePath = "/Library/Developer/PrivateFrameworks/CoreDevice.framework/Versions/A/Resources/bin/devicectl"

        private static func run(_ args: [String], process: Process = Process()) throws -> Bool {
            guard FileManager.default.fileExists(atPath: executablePath) else {
                throw NSError(domain: "com.apple.dt.CoreDeviceError", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: String(localized: "Installer not found, please make sure Xcode is installed once", comment: "CoreDeviceError when devicectl is not found"),
                ])
            }
            do {
                process.executableURL = URL(filePath: executablePath)
                process.arguments = args
                try process.run()
                process.waitUntilExit()
                guard
                    process.terminationReason == .exit
                else {
                    logger.error("devicectl exited with error")
                    // could be terminated by user
                    return false
                }
                // skip checking status to read error from devicectl
                return true
            } catch {
                logger.error("devicectl exited with error: \(error)")
                return false
            }
        }

        private static func getJson(_ args: [String], process: Process = Process()) throws -> AnyCodable {
            let tempo = FileManager.default.temporaryDirectory
            let filename = UUID().uuidString
            let temporaryJsonFile = tempo
                .appendingPathComponent(filename)
                .appendingPathExtension("json")
            defer {
                try? FileManager.default.removeItem(at: temporaryJsonFile)
            }
            let arguments = args + [
                "-j", temporaryJsonFile.path(),
                "-q",
            ]
            guard try run(arguments, process: process) else {
                // Terminated by the user. Returning an empty result here would
                // make a cancelled installation look like a successful one.
                throw CancellationError()
            }
            let jsonData = try Data(contentsOf: temporaryJsonFile)
            return try JSONDecoder().decode(AnyCodable.self, from: jsonData)
        }
    }

    // MARK: - interface

    extension DeviceCTL {
        @concurrent
        static func listDevices() async throws -> [Device] {
            let result = try getJson(["list", "devices"])
            if let error = NSError(codable: result["error"]) {
                throw error
            }
            return devices(in: result)
        }

        /// Recent Xcode versions list simulators too, and those cannot run
        /// App Store apps.
        private static func devices(in report: AnyCodable) -> [Device] {
            report["result"]["devices"].asArray()
                .filter { $0["hardwareProperties"]["reality"] != "simulated" }
                .compactMap(Device.init(_:))
        }

        /// Decodes a `devicectl list devices` JSON report.
        static func devices(fromReport data: Data) throws -> [Device] {
            try devices(in: JSONDecoder().decode(AnyCodable.self, from: data))
        }

        @concurrent
        static func install(ipa: URL, to device: Device, process: Process) async throws {
            let arguments = [
                "device", "install", "app",
                "-d", device.id,
                ipa.path,
            ]
            let codable = try getJson(arguments, process: process)

            if let error = NSError(codable: codable["error"]) {
                throw error
            }
        }

        /// Opens an app on the device and reports whether iOS let it start.
        @concurrent
        static func launch(bundleID: String, on device: Device, process: Process) async throws -> LaunchOutcome {
            let codable = try getJson([
                "device", "process", "launch",
                "-d", device.id,
                bundleID,
            ], process: process)
            guard let error = NSError(codable: codable["error"]) else { return .launched }
            return LaunchCheck.classify(error)
        }

        @concurrent
        static func openAppStore(on device: Device) async throws {
            let codable = try getJson(["device", "process", "launch", "-d", device.id, "com.apple.AppStore"])
            if let error = NSError(codable: codable["error"]) {
                throw error
            }
        }

        /// Pages of Settings the user is asked to visit. Unlike an app on the
        /// device, `devicectl` may open them directly.
        enum SettingsPage: String {
            case profiles = "General&path=ManagedConfigurationList"
            case certificateTrust = "General&path=About/CERT_TRUST_SETTINGS"
            /// Developer Mode is at its end and has no address of its own.
            case privacy = "Privacy"
        }

        @concurrent
        static func openSettings(_ page: SettingsPage, on device: Device) async throws {
            let codable = try getJson([
                "device", "process", "launch", "-d", device.id,
                "--terminate-existing",
                "--payload-url", "prefs:root=\(page.rawValue)",
                "com.apple.Preferences",
            ])
            if let error = NSError(codable: codable["error"]) {
                throw error
            }
        }

        @concurrent
        static func isLocked(_ device: Device) async throws -> Bool {
            let codable = try getJson(["device", "info", "lockState", "-d", device.id])
            if let error = NSError(codable: codable["error"]) {
                throw error
            }
            return codable["result"]["passcodeRequired"].value as? Bool ?? false
        }

        @concurrent
        static func listApps(for device: Device, bundleID: String? = nil, process: Process = .init()) async throws -> [App] {
            var arguments: [String] = "device info apps --include-all-apps -d \(device.id)".split(separator: " ").map(String.init(_:))
            if let bundleID {
                arguments.append(contentsOf: [
                    "--bundle-id", bundleID,
                ])
            }
            let codable = try getJson(arguments, process: process)
            if let error = NSError(codable: codable["error"]) {
                throw error
            }
            return codable["result"]["apps"].asArray().compactMap(App.init(_:))
        }
    }

    extension NSError {
        convenience init?(codable: AnyCodable) {
            guard
                let code = codable["code"].value as? Int,
                let domain = codable["domain"].value as? String
            else {
                return nil
            }
            let details = codable["userInfo"]
            var userInfo: [String: Any] = [:]
            for key in [NSLocalizedDescriptionKey, NSLocalizedFailureReasonErrorKey, LaunchCheck.reasonKey] {
                if let text = details[key]["string"].value as? String {
                    userInfo[key] = text
                }
            }
            userInfo[NSUnderlyingErrorKey] = NSError(codable: details[NSUnderlyingErrorKey]["error"])
            self.init(domain: domain, code: code, userInfo: userInfo)
        }
    }

    extension NSError {
        /// Decodes the `error` object of a `devicectl` JSON report.
        static func deviceControlError(fromReport data: Data) -> NSError? {
            (try? JSONDecoder().decode(AnyCodable.self, from: data)).flatMap { NSError(codable: $0["error"]) }
        }
    }

    // MARK: - list devices

    extension DeviceCTL {
        enum DeviceType: String {
            case iPhone, iPad, appleWatch // unsure of vision pro
        }

        struct Device: Identifiable, Hashable, Sendable {
            init(id: String, udid: String, name: String, model: String, type: DeviceCTL.DeviceType, osVersionNumber: String, osBuildUpdate: String, lastConnectionDate: String, isDeveloperModeOff: Bool) {
                self.id = id
                self.udid = udid
                self.isDeveloperModeOff = isDeveloperModeOff
                self.name = name
                self.model = model
                self.type = type
                self.osVersionNumber = osVersionNumber
                self.osBuildUpdate = osBuildUpdate
                self.lastConnectionDate = ISO8601DateFormatter().date(from: lastConnectionDate) ?? Date()
            }

            /// Identifies the device to `devicectl`.
            let id: String
            /// Identifies the device to Apple, as listed in provisioning profiles.
            let udid: String
            let name: String
            let model: String
            let type: DeviceType
            let osVersionNumber: String // 26.0
            let osBuildUpdate: String // 23A341
            let lastConnectionDate: Date
            /// Apps signed on this Mac only open with Developer Mode on.
            let isDeveloperModeOff: Bool

            init?(_ codable: AnyCodable) {
                let deviceProperties = codable["deviceProperties"]
                let connectionProperties = codable["connectionProperties"]
                let hardwareProperties = codable["hardwareProperties"]
                guard
                    connectionProperties["tunnelState"] != "unavailable",
                    connectionProperties["pairingState"] == "paired",
                    let lastConnectionDate = connectionProperties["lastConnectionDate"].value as? String,
                    let id = codable["identifier"].value as? String,
                    let name = deviceProperties["name"].value as? String,
                    let model = hardwareProperties["marketingName"].value as? String,
                    let type = (hardwareProperties["deviceType"].value as? String).flatMap(DeviceType.init(rawValue:)),
                    let osVersionNumber = deviceProperties["osVersionNumber"].value as? String,
                    let osBuildUpdate = deviceProperties["osBuildUpdate"].value as? String
                else {
                    return nil
                }
                self.init(
                    id: id,
                    udid: hardwareProperties["udid"].value as? String ?? id,
                    name: name,
                    model: model,
                    type: type,
                    osVersionNumber: osVersionNumber,
                    osBuildUpdate: osBuildUpdate,
                    lastConnectionDate: lastConnectionDate,
                    isDeveloperModeOff: deviceProperties["developerModeStatus"] == "disabled",
                )
            }
        }
    }

    // MARK: - device info apps --include-all-apps

    extension DeviceCTL {
        struct App: Identifiable, Hashable, Codable, Sendable {
            let id: String
            let name: String
            let bundleIdentifier: String
            let version: String
            let bundleVersion: String
            let appClip: Bool
            let builtByDeveloper: Bool
            let defaultApp: Bool
            let hidden: Bool
            let internalApp: Bool
            let removable: Bool
            let url: String

            init(id: String, name: String, bundleIdentifier: String, version: String, bundleVersion: String, appClip: Bool, builtByDeveloper: Bool, defaultApp: Bool, hidden: Bool, internalApp: Bool, removable: Bool, url: String) {
                self.id = id
                self.name = name
                self.bundleIdentifier = bundleIdentifier
                self.version = version
                self.bundleVersion = bundleVersion
                self.appClip = appClip
                self.builtByDeveloper = builtByDeveloper
                self.defaultApp = defaultApp
                self.hidden = hidden
                self.internalApp = internalApp
                self.removable = removable
                self.url = url
            }

            init?(_ codable: AnyCodable) {
                guard
                    let bundleIdentifier = codable["bundleIdentifier"].value as? String,
                    let name = codable["name"].value as? String,
                    let version = codable["version"].value as? String,
                    let bundleVersion = codable["bundleVersion"].value as? String,
                    let appClip = codable["appClip"].value as? Bool,
                    let builtByDeveloper = codable["builtByDeveloper"].value as? Bool,
                    let defaultApp = codable["defaultApp"].value as? Bool,
                    let hidden = codable["hidden"].value as? Bool,
                    let internalApp = codable["internalApp"].value as? Bool,
                    let removable = codable["removable"].value as? Bool,
                    let url = codable["url"].value as? String
                else {
                    return nil
                }
                self.init(
                    id: bundleIdentifier,
                    name: name,
                    bundleIdentifier: bundleIdentifier,
                    version: version,
                    bundleVersion: bundleVersion,
                    appClip: appClip,
                    builtByDeveloper: builtByDeveloper,
                    defaultApp: defaultApp,
                    hidden: hidden,
                    internalApp: internalApp,
                    removable: removable,
                    url: url,
                )
            }
        }
    }

    private extension AnyCodable {
        subscript(key: String) -> AnyCodable {
            guard let dictionary = value as? [String: Any] else {
                return AnyCodable(nilLiteral: ())
            }
            return AnyCodable(dictionary[key])
        }

        func decodeAs<T: Decodable>(as type: T.Type) throws -> T? {
            let data = try JSONEncoder().encode(self)
            return try JSONDecoder().decode(type.self, from: data)
        }

        func asArray() -> [AnyCodable] {
            (value as? [Any])?.map(AnyCodable.init(_:)) ?? []
        }
    }
#endif
