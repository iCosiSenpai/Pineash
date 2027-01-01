//
//  DeviceManager.swift
//  Pineash
//
//  Created by luca on 09.10.2025.
//

#if os(macOS)
    import ApplePackage
    import Foundation

    /// Connected devices and the apps Pineash installed on them.
    @Observable
    @MainActor
    final class DeviceManager {
        /// Shared on purpose: separate instances each kept their own copy of
        /// the installed app list and overwrote one another.
        static let this = DeviceManager()

        @ObservationIgnored
        private var _tracked = Persist<[String: Set<InstalledAppInfo>]>(key: "InstalledAppsByDevice", defaultValue: [:])

        @ObservationIgnored
        private var _preferredDeviceID = Persist<String?>(key: "PreferredDevice", defaultValue: nil)

        /// Accounts whose apps already opened on each device. Apple authorizes
        /// a device once per account, so these need no explanations again.
        @ObservationIgnored
        private var _authorizedAccounts = Persist<[String: Set<String>]>(key: "AuthorizedAccountsByDevice", defaultValue: [:])

        private(set) var devices = [DeviceCTL.Device]()
        private(set) var apps = [DeviceCTL.Device.ID: [InstalledApp]]()
        private(set) var isLoadingDevices = false
        private(set) var hasLoadedDevices = false
        private(set) var updatingDevices = Set<DeviceCTL.Device.ID>()
        private(set) var checkingDevices = Set<DeviceCTL.Device.ID>()
        private(set) var deviceError: String?

        /// Running `devicectl` commands by device, then by app.
        @ObservationIgnored
        private var processes = [DeviceCTL.Device.ID: [String: Process]]()

        /// The last installation queued on each device.
        @ObservationIgnored
        private var installQueue = [DeviceCTL.Device.ID: Task<Void, Never>]()

        @ObservationIgnored
        private var updateTasks = [DeviceCTL.Device.ID: Task<Void, Never>]()

        var selectedDeviceID: DeviceCTL.Device.ID? {
            didSet {
                guard let selectedDeviceID, selectedDeviceID != _preferredDeviceID.wrappedValue else { return }
                _preferredDeviceID.wrappedValue = selectedDeviceID
            }
        }

        var selectedDevice: DeviceCTL.Device? {
            devices.first { $0.id == selectedDeviceID }
        }

        private init() {}

        // MARK: - Devices

        func loadDevices() async {
            guard !isLoadingDevices else { return }
            isLoadingDevices = true
            defer {
                isLoadingDevices = false
                hasLoadedDevices = true
            }
            do {
                devices = try await DeviceCTL.listDevices()
                    .filter { [.iPad, .iPhone].contains($0.type) }
                    .sorted { $0.lastConnectionDate > $1.lastConnectionDate }
                deviceError = nil
                logger.info("found \(devices.count) devices")
            } catch {
                logger.warning("failed to load devices: \(error)")
                devices = []
                deviceError = Self.describe(error)
            }
            if selectedDevice == nil {
                let preferred = devices.first { $0.id == _preferredDeviceID.wrappedValue }
                selectedDeviceID = (preferred ?? devices.first)?.id
            }
        }

        // MARK: - Installing

        func install(_ manifest: PackageManifest, on device: DeviceCTL.Device) async throws {
            logger.info("installing \(manifest.package.software.bundleID) on a connected device")
            try await install(manifest.targetLocation, bundleID: manifest.package.id, on: device)
            track(manifest, on: device)
        }

        /// Installs an IPA or an app bundle once the device is done with the
        /// previous one: it only accepts one installation at a time.
        func install(_ file: URL, bundleID: String, on device: DeviceCTL.Device) async throws {
            let previous = installQueue[device.id]
            let task = Task {
                await previous?.value
                try await withProcess(for: bundleID, on: device) { process in
                    try await DeviceCTL.install(ipa: file, to: device, process: process)
                }
            }
            installQueue[device.id] = Task { _ = try? await task.value }
            try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
        }

        func verifyLaunch(bundleID: String, on device: DeviceCTL.Device) async throws -> LaunchOutcome {
            let outcome = try await withProcess(for: bundleID, on: device) { process in
                try await DeviceCTL.launch(bundleID: bundleID, on: device, process: process)
            }
            logger.info("launch check for \(bundleID): \(outcome)")
            return outcome
        }

        // MARK: - Authorized accounts

        func isAuthorized(_ accountID: String, on device: DeviceCTL.Device) -> Bool {
            _authorizedAccounts.wrappedValue[device.id]?.contains(accountID) == true
        }

        func rememberAuthorization(of accountID: String, on device: DeviceCTL.Device) {
            guard !isAuthorized(accountID, on: device) else { return }
            _authorizedAccounts.wrappedValue[device.id, default: []].insert(accountID)
        }

        /// Bundle IDs on the device, to notice when the user downloads an app.
        func installedBundleIDs(on device: DeviceCTL.Device) async throws -> Set<String> {
            try await Set(DeviceCTL.listApps(for: device).map(\.bundleIdentifier))
        }

        func cancel(_ bundleID: String, on device: DeviceCTL.Device) {
            // Terminating a process that has not started raises an exception.
            guard let process = processes[device.id]?[bundleID], process.isRunning else { return }
            process.terminate()
        }

        private func withProcess<T: Sendable>(
            for bundleID: String,
            on device: DeviceCTL.Device,
            _ body: (Process) async throws -> T,
        ) async throws -> T {
            try Task.checkCancellation()
            let process = Process()
            processes[device.id, default: [:]][bundleID] = process
            defer { processes[device.id]?[bundleID] = nil }
            return try await body(process)
        }

        private func track(_ manifest: PackageManifest, on device: DeviceCTL.Device) {
            let account = manifest.account.account
            let info = InstalledAppInfo(
                package: manifest.package,
                storeID: account.store,
                region: ApplePackage.Configuration.countryCode(for: account.store) ?? "--",
                accountID: account.email,
            )
            var tracked = _tracked.wrappedValue
            tracked[device.id, default: []] = tracked[device.id, default: []].filter { $0.id != info.id }
            tracked[device.id]?.insert(info)
            _tracked.wrappedValue = tracked
            refreshRows(for: device)
        }

        // MARK: - Installed apps

        /// Drops apps the user removed and picks up versions updated elsewhere.
        func loadApps(on device: DeviceCTL.Device) async {
            guard let tracked = _tracked.wrappedValue[device.id], !tracked.isEmpty else {
                apps[device.id] = []
                return
            }
            refreshRows(for: device)
            do {
                let installed = try await DeviceCTL.listApps(for: device)
                let versions = Dictionary(installed.map { ($0.bundleIdentifier, $0.version) }, uniquingKeysWith: { first, _ in first })
                let current = (_tracked.wrappedValue[device.id] ?? []).compactMap { info -> InstalledAppInfo? in
                    guard let version = versions[info.id] else { return nil }
                    var info = info
                    info.package.software.version = version
                    return info
                }
                _tracked.wrappedValue[device.id] = Set(current)
                refreshRows(for: device)
            } catch {
                logger.warning("failed to list installed apps: \(error)")
                deviceError = Self.describe(error)
            }
        }

        private func refreshRows(for device: DeviceCTL.Device) {
            let existing = Dictionary((apps[device.id] ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            apps[device.id] = (_tracked.wrappedValue[device.id] ?? [])
                .sorted { $0.package.software.name.localizedStandardCompare($1.package.software.name) == .orderedAscending }
                .map { info in
                    guard let row = existing[info.id] else { return InstalledApp(info: info) }
                    row.info = info
                    return row
                }
        }

        // MARK: - Updates

        func availableUpdates(on device: DeviceCTL.Device) -> [InstalledApp] {
            (apps[device.id] ?? []).filter { $0.availableUpdate != nil }
        }

        func checkForUpdates(on device: DeviceCTL.Device) async {
            guard checkingDevices.insert(device.id).inserted else { return }
            defer { checkingDevices.remove(device.id) }
            let rows = (apps[device.id] ?? []).filter { !$0.state.isBusy }
            await rows.forEachConcurrently(limit: 4) { await self.checkForUpdate($0) }
        }

        private func checkForUpdate(_ app: InstalledApp) async {
            app.state = .checking
            do {
                let latest = try await StoreCatalog.latest(of: app.info.package, region: app.info.region)
                let isNewer = VersionComparison.isNewer(latest.software.version, than: app.info.package.software.version)
                app.state = isNewer ? .available(latest) : .upToDate
            } catch {
                logger.warning("failed to check \(app.id) for updates: \(error)")
                app.state = .failed(error.localizedDescription)
            }
        }

        func updateAll(on device: DeviceCTL.Device) {
            update(availableUpdates(on: device), on: device)
        }

        func update(_ apps: [InstalledApp], on device: DeviceCTL.Device) {
            guard updatingDevices.insert(device.id).inserted else { return }
            updateTasks[device.id] = Task {
                defer {
                    updatingDevices.remove(device.id)
                    updateTasks[device.id] = nil
                }
                // One at a time: a device only accepts one installation at once.
                for app in apps where !Task.isCancelled {
                    await performUpdate(app, on: device)
                }
            }
        }

        /// Stops the current update and skips the remaining ones.
        func stopUpdates(on device: DeviceCTL.Device) {
            updateTasks[device.id]?.cancel()
            for app in apps[device.id] ?? [] {
                switch app.state {
                case let .downloading(manifest):
                    Downloads.this.suspend(request: manifest)
                case .installing:
                    cancel(app.id, on: device)
                default:
                    break
                }
            }
        }

        private func performUpdate(_ app: InstalledApp, on device: DeviceCTL.Device) async {
            guard let latest = app.availableUpdate else { return }
            do {
                let manifest = try await Downloads.this.obtain(latest, accountID: app.info.accountID)
                app.state = .downloading(manifest)
                try await manifest.waitUntilDownloaded()
                app.state = .installing
                try await install(manifest, on: device)
                app.state = .upToDate
            } catch is CancellationError {
                app.state = .available(latest)
            } catch {
                logger.warning("failed to update \(app.id): \(error)")
                app.state = .failed(Self.describe(error))
            }
        }

        // MARK: - Errors

        static func describe(_ error: Error) -> String {
            let chain = [error] + (error as NSError).underlyingErrors
            var messages: [String] = []
            for message in chain.flatMap(\.failureMessages) where !messages.contains(message) {
                messages.append(message)
            }
            return messages.joined(separator: "\n")
        }
    }

    extension DeviceCTL.DeviceType {
        var symbol: String {
            switch self {
            case .iPhone:
                "iphone"
            case .iPad:
                "ipad"
            case .appleWatch:
                "applewatch"
            }
        }

        var osVersionPrefix: String {
            switch self {
            case .iPhone:
                "iOS"
            case .iPad:
                "iPadOS"
            case .appleWatch:
                "watchOS"
            }
        }
    }

    private extension Error {
        var failureMessages: [String] {
            [localizedDescription, (self as NSError).userInfo[NSLocalizedFailureReasonErrorKey] as? String].compactMap(\.self)
        }
    }

    extension DeviceManager {
        struct InstalledAppInfo: Codable, Identifiable, Hashable {
            var id: String {
                package.id
            }

            var package: AppStore.AppPackage

            let storeID: String
            let region: String

            let accountID: String

            func hash(into hasher: inout Hasher) {
                hasher.combine(id)
            }
        }

        enum UpdateState {
            case unknown
            case checking
            case upToDate
            case available(AppStore.AppPackage)
            case downloading(PackageManifest)
            case installing
            case failed(String)

            var isBusy: Bool {
                switch self {
                case .checking, .downloading, .installing: true
                case .unknown, .upToDate, .available, .failed: false
                }
            }
        }

        @Observable
        @MainActor
        final class InstalledApp: Identifiable {
            nonisolated let id: String
            var info: InstalledAppInfo
            var state: UpdateState = .unknown

            init(info: InstalledAppInfo) {
                id = info.id
                self.info = info
            }

            var availableUpdate: AppStore.AppPackage? {
                if case let .available(package) = state {
                    return package
                }
                return nil
            }
        }
    }
#endif
