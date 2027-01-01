//
//  PackageManifest+Waiting.swift
//  Pineash
//

import Foundation

struct DownloadFailure: LocalizedError {
    let message: String

    var errorDescription: String? {
        message
    }
}

extension PackageManifest {
    /// Returns once the IPA is on disk and signed. A paused or deleted
    /// download counts as cancelled.
    func waitUntilDownloaded() async throws {
        while true {
            try Task.checkCancellation()
            switch state.status {
            case .completed:
                guard FileManager.default.fileExists(atPath: targetLocation.path) else {
                    throw DownloadFailure(message: String(localized: "The downloaded file is missing. Download it again."))
                }
                return
            case .failed:
                throw DownloadFailure(message: state.error ?? String(localized: "Download failed."))
            case .paused:
                throw CancellationError()
            case .pending, .downloading:
                guard await Downloads.this.manifests.contains(self) else { throw CancellationError() }
                try await Task.sleep(for: .milliseconds(300))
            }
        }
    }
}

@MainActor
extension Downloads {
    /// Reuses the download of exactly this version when there is one, and
    /// starts it otherwise.
    func obtain(_ package: AppStore.AppPackage, accountID: String) async throws -> PackageManifest {
        if let existing = downloadRequest(forArchive: package) {
            switch existing.state.status {
            case .completed where FileManager.default.fileExists(atPath: existing.targetLocation.path),
                 .pending,
                 .downloading:
                return existing
            case .paused:
                resume(request: existing)
                return existing
            case .completed, .failed:
                // Store links expire, so a stale download needs a new one.
                delete(request: existing)
            }
        }
        try await startDownload(for: package, accountID: accountID)
        guard let manifest = downloadRequest(forArchive: package) else {
            throw DownloadFailure(message: String(localized: "Download failed."))
        }
        return manifest
    }
}
