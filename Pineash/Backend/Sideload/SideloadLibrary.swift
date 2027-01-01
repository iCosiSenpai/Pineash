//
//  SideloadLibrary.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// An app signed on this Mac, with what it takes to sign it again.
    struct SideloadedApp: Codable, Identifiable, Hashable, Sendable {
        let deviceID: DeviceCTL.Device.ID
        let changes: SideloadChanges
        /// Name of the original file in the library's folder.
        let archive: String
        var expirationDate: Date

        var id: String {
            "\(deviceID)/\(changes.bundleID)"
        }
    }

    /// Remembers sideloaded apps and renews them before Apple's permission
    /// runs out, after which iOS refuses to open them.
    @Observable
    @MainActor
    final class SideloadLibrary {
        static let this = SideloadLibrary()

        @ObservationIgnored
        private var _apps = Persist<[SideloadedApp]>(key: "SideloadedApps", defaultValue: [])

        private(set) var apps: [SideloadedApp] {
            get {
                access(keyPath: \.apps)
                return _apps.wrappedValue
            }
            set {
                withMutation(keyPath: \.apps) { _apps.wrappedValue = newValue }
            }
        }

        private(set) var renewing = Set<SideloadedApp.ID>()
        private(set) var failures: [SideloadedApp.ID: String] = [:]

        private static let folder = documentsDirectory.appending(path: "Sideload", directoryHint: .isDirectory)

        private init() {}

        func apps(on device: DeviceCTL.Device) -> [SideloadedApp] {
            apps.filter { $0.deviceID == device.id }
                .sorted { $0.changes.name.localizedStandardCompare($1.changes.name) == .orderedAscending }
        }

        func contains(_ bundleID: String, on device: DeviceCTL.Device) -> Bool {
            apps.contains { $0.deviceID == device.id && $0.changes.bundleID == bundleID }
        }

        // MARK: - Remembering

        func remember(_ package: SideloadPackage, changes: SideloadChanges, expirationDate: Date, on device: DeviceCTL.Device) throws {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let name = "\(package.id.uuidString).ipa"
            let destination = Self.folder.appending(path: name)
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.copyItem(at: package.archive, to: destination)
            }
            let app = SideloadedApp(deviceID: device.id, changes: changes, archive: name, expirationDate: expirationDate)
            apps = apps.filter { $0.id != app.id } + [app]
            removeUnusedArchives()
        }

        /// Stops renewing the app. It stays on the device until it expires.
        func forget(_ app: SideloadedApp) {
            apps.removeAll { $0.id == app.id }
            failures[app.id] = nil
            removeUnusedArchives()
        }

        /// Forgets the apps the user deleted from the device.
        func refresh(on device: DeviceCTL.Device) async {
            guard !apps(on: device).isEmpty, let installed = try? await DeviceManager.this.installedBundleIDs(on: device) else { return }
            let gone = apps(on: device).filter { !installed.contains($0.changes.bundleID) && !renewing.contains($0.id) }
            gone.forEach(forget)
        }

        private func removeUnusedArchives() {
            let used = Set(apps.map(\.archive))
            let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
            for file in files where !used.contains(file.lastPathComponent) {
                try? FileManager.default.removeItem(at: file)
            }
        }

        // MARK: - Renewing

        /// Free accounts get a week, paid ones up to a year.
        static func needsRenewal(_ app: SideloadedApp, at date: Date = .now) -> Bool {
            app.expirationDate.timeIntervalSince(date) < 3 * 24 * 60 * 60
        }

        /// Renews what is about to expire. Called whenever the device shows up.
        func renewExpiring(on device: DeviceCTL.Device) async {
            for app in apps(on: device) where Self.needsRenewal(app) {
                await renew(app, on: device)
            }
        }

        func renew(_ app: SideloadedApp, on device: DeviceCTL.Device) async {
            guard renewing.insert(app.id).inserted else { return }
            defer { renewing.remove(app.id) }
            failures[app.id] = nil
            do {
                let package = try await SideloadPackage.open(Self.folder.appending(path: app.archive))
                defer { package.discard() }
                let plan = await SigningPlan.find(
                    bundleID: app.changes.bundleID,
                    extensionIDs: SideloadSigner.extensionIDs(in: package, changes: app.changes),
                    deviceUDID: device.udid,
                )
                guard let plan, plan.expirationDate > app.expirationDate || !Self.needsRenewal(app) else {
                    throw SideloadSigner.Failure(message: String(localized: "Xcode has to renew its permission first. Choose Prepare with Xcode."))
                }
                _ = try await SideloadSigner.sign(package, changes: app.changes, plan: plan)
                try await DeviceManager.this.install(package.app, bundleID: app.changes.bundleID, on: device)
                if let index = apps.firstIndex(where: { $0.id == app.id }) {
                    apps[index].expirationDate = plan.expirationDate
                }
                logger.info("renewed a sideloaded app")
            } catch {
                logger.warning("could not renew a sideloaded app: \(error.localizedDescription)")
                failures[app.id] = DeviceManager.describe(error)
            }
        }
    }
#endif
