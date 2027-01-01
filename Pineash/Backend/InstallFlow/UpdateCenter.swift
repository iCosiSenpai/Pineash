//
//  UpdateCenter.swift
//  Pineash
//

import ApplePackage
import Foundation

/// iOS does not let an app list what is installed, so on iPhone and iPad
/// updates are found by comparing the newest version downloaded here with the
/// one in the store.
@Observable
@MainActor
final class UpdateCenter {
    static let this = UpdateCenter()

    struct Update: Identifiable {
        var id: String {
            current.id.uuidString
        }

        let current: PackageManifest
        let latest: AppStore.AppPackage
    }

    private(set) var updates: [Update] = []
    private(set) var isChecking = false
    private(set) var isUpdating = false
    private(set) var lastChecked: Date?
    private(set) var failureCount = 0

    private static let checkInterval: TimeInterval = 6 * 60 * 60

    private init() {}

    /// Updates that are not already downloading or waiting to be installed.
    var pending: [Update] {
        updates.filter { Downloads.this.downloadRequest(forArchive: $0.latest) == nil }
    }

    func checkIfNeeded() async {
        if let lastChecked, Date.now.timeIntervalSince(lastChecked) < Self.checkInterval {
            return
        }
        await check()
    }

    func check() async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }

        let candidates = Self.newestDownloads(in: Downloads.this.manifests)
        var found: [Update] = []
        var failures = 0
        await candidates.forEachConcurrently(limit: 4) { manifest in
            let store = manifest.account.account.store
            guard let region = ApplePackage.Configuration.countryCode(for: store) else { return }
            do {
                let latest = try await StoreCatalog.latest(of: manifest.package, region: region)
                if VersionComparison.isNewer(latest.software.version, than: manifest.package.software.version) {
                    found.append(Update(current: manifest, latest: latest))
                }
            } catch {
                logger.warning("failed to check \(manifest.package.id) for updates: \(StoreDiagnostics.errorSummary(error))")
                failures += 1
            }
        }
        updates = found.sorted {
            $0.latest.software.name.localizedStandardCompare($1.latest.software.name) == .orderedAscending
        }
        failureCount = failures
        lastChecked = .now
    }

    /// Downloads every pending update. Returns the messages of those that
    /// could not start.
    func updateAll() async -> [String] {
        guard !isUpdating else { return [] }
        isUpdating = true
        defer { isUpdating = false }
        var messages: [String] = []
        for update in pending {
            do {
                try await self.update(update)
            } catch {
                messages.append("\(update.latest.software.name): \(error.localizedDescription)")
            }
        }
        return messages
    }

    func update(_ update: Update) async throws {
        _ = try await Downloads.this.obtain(update.latest, accountID: update.current.account.id)
    }

    /// The newest finished download of each app. Versions picked by hand from
    /// the version history are left alone: they are old on purpose.
    nonisolated static func newestDownloads(in manifests: [PackageManifest]) -> [PackageManifest] {
        var newest: [String: PackageManifest] = [:]
        for manifest in manifests where manifest.completed && manifest.package.externalVersionID == nil {
            let key = manifest.package.id + "|" + manifest.account.id
            if let known = newest[key],
               !VersionComparison.isNewer(manifest.package.software.version, than: known.package.software.version)
            {
                continue
            }
            newest[key] = manifest
        }
        return newest.values.sorted { $0.package.id < $1.package.id }
    }
}
