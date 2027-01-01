//
//  SideloadPackage.swift
//  Pineash
//

#if os(macOS)
    import Foundation
    import ZIPFoundation

    /// An IPA opened from a file, unpacked in a folder of its own.
    struct SideloadPackage: Identifiable, Sendable {
        enum Failure: LocalizedError {
            case notAnApp
            case notForDevices
            case unsafeContents

            var errorDescription: String? {
                switch self {
                case .notAnApp: String(localized: "This file does not contain an iPhone or iPad app.")
                case .notForDevices: String(localized: "This app was made for the simulator or another platform and cannot run on an iPhone or iPad.")
                case .unsafeContents: String(localized: "This file points outside its own folder and was not opened.")
                }
            }
        }

        let id: UUID
        /// The untouched copy, kept to sign the app again before it expires.
        let archive: URL
        let folder: URL
        let app: URL
        let info: AppInfo
        /// Protected by Apple's DRM: it comes from the App Store and keeps its
        /// original signature.
        let isProtected: Bool
        /// The account a protected app was downloaded with.
        let purchaser: String?

        struct AppInfo: Hashable, Sendable {
            let name: String
            let bundleID: String
            let version: String
            let minimumOSVersion: String
            let executable: String
        }

        /// Unpacks a copy of the file, which stays untouched.
        @concurrent
        static func open(_ file: URL) async throws -> SideloadPackage {
            let hasAccess = file.startAccessingSecurityScopedResource()
            defer {
                if hasAccess {
                    file.stopAccessingSecurityScopedResource()
                }
            }
            let id = UUID()
            let folder = temporaryDirectory.appending(path: "Sideload/\(id.uuidString)", directoryHint: .isDirectory)
            do {
                let contents = folder.appending(path: "Contents", directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
                let archive = folder.appending(path: "Original.ipa")
                try FileManager.default.copyItem(at: file, to: archive)
                // Refuses entries and links that lead outside the folder.
                do {
                    try FileManager.default.unzipItem(at: archive, to: contents)
                } catch Archive.ArchiveError.uncontainedSymlink {
                    throw Failure.unsafeContents
                } catch is Archive.ArchiveError {
                    throw Failure.notAnApp
                }

                let payload = contents.appending(path: "Payload", directoryHint: .isDirectory)
                let candidates = (try? FileManager.default.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil)) ?? []
                guard let app = candidates.first(where: { $0.pathExtension == "app" }) else { throw Failure.notAnApp }
                let info = try readInfo(of: app)
                return try SideloadPackage(
                    id: id,
                    archive: archive,
                    folder: folder,
                    app: app,
                    info: info,
                    isProtected: ExecutableProtection.isEncrypted(app.appending(path: info.executable)),
                    purchaser: purchaser(in: contents.appending(path: "iTunesMetadata.plist")),
                )
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
        }

        func discard() {
            try? FileManager.default.removeItem(at: folder)
        }

        // MARK: - Reading

        static func readInfo(of app: URL) throws -> AppInfo {
            guard let plist = PropertyList.read(app.appending(path: "Info.plist")),
                  let bundleID = plist["CFBundleIdentifier"] as? String,
                  let executable = plist["CFBundleExecutable"] as? String,
                  !executable.contains("/")
            else { throw Failure.notAnApp }
            if let platforms = plist["CFBundleSupportedPlatforms"] as? [String], !platforms.contains("iPhoneOS") {
                throw Failure.notForDevices
            }
            return AppInfo(
                name: plist["CFBundleDisplayName"] as? String ?? plist["CFBundleName"] as? String ?? executable,
                bundleID: bundleID,
                version: plist["CFBundleShortVersionString"] as? String ?? plist["CFBundleVersion"] as? String ?? "1.0",
                minimumOSVersion: plist["MinimumOSVersion"] as? String ?? "",
                executable: executable,
            )
        }

        private static func purchaser(in metadata: URL) -> String? {
            let plist = PropertyList.read(metadata)
            let download = plist?["com.apple.iTunesStore.downloadInfo"] as? [String: Any]
            let account = download?["accountInfo"] as? [String: Any]
            return account?["AppleID"] as? String ?? plist?["apple-id"] as? String
        }

        /// The largest icon next to the executable. Icons that only exist in
        /// the asset catalog are not found.
        var icon: URL? {
            let files = (try? FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            func size(_ file: URL) -> Int {
                (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            }
            return files
                .filter { $0.pathExtension == "png" && $0.lastPathComponent.hasPrefix("AppIcon") }
                .max { size($0) < size($1) }
        }
    }

    enum PropertyList {
        static func read(_ file: URL) -> [String: Any]? {
            guard let data = try? Data(contentsOf: file) else { return nil }
            return parse(data)
        }

        static func parse(_ data: Data) -> [String: Any]? {
            (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        }

        static func write(_ plist: [String: Any], to file: URL, format: PropertyListSerialization.PropertyListFormat = .binary) throws {
            try PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0).write(to: file)
        }
    }
#endif
