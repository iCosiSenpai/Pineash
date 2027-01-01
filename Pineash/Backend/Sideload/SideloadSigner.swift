//
//  SideloadSigner.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// What the user wants an app to be called on their device.
    struct SideloadChanges: Codable, Hashable, Sendable {
        var name: String
        var version: String
        var bundleID: String

        init(_ info: SideloadPackage.AppInfo) {
            name = info.name
            version = info.version
            bundleID = info.bundleID
        }

        enum Problem {
            case emptyName
            case invalidVersion
            case invalidBundleID
        }

        var problem: Problem? {
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .emptyName
            }
            // Numbers separated by dots, as in every Info.plist.
            if version.wholeMatch(of: /[0-9]+(\.[0-9]+){0,3}/) == nil {
                return .invalidVersion
            }
            if bundleID.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/) == nil {
                return .invalidBundleID
            }
            return nil
        }
    }

    /// Prepares an unpacked app for the user's device: applies their changes
    /// and signs it with their own certificate.
    enum SideloadSigner {
        struct Failure: LocalizedError {
            let message: String

            var errorDescription: String? {
                message
            }
        }

        struct Outcome: Sendable {
            let missingFeatures: [AppFeature]
            /// The app came with extensions or a watch app that were left out.
            let droppedExtensions: Bool
        }

        // MARK: - Extensions

        /// Bundle IDs of the app's extensions, after the user's changes.
        static func extensionIDs(in package: SideloadPackage, changes: SideloadChanges) -> [String] {
            extensions(in: package.app).compactMap { url in
                (PropertyList.read(url.appending(path: "Info.plist"))?["CFBundleIdentifier"] as? String)
                    .map { renamed($0, from: package.info.bundleID, to: changes.bundleID) }
            }
        }

        private static func extensions(in app: URL) -> [URL] {
            ["PlugIns", "Extensions"].flatMap { folder in
                (try? FileManager.default.contentsOfDirectory(at: app.appending(path: folder), includingPropertiesForKeys: nil)) ?? []
            }
            .filter { $0.pathExtension == "appex" }
        }

        /// iOS requires an extension's ID to start with its app's.
        static func renamed(_ id: String, from old: String, to new: String) -> String {
            id.hasPrefix(old + ".") ? new + id.dropFirst(old.count) : id
        }

        // MARK: - Signing

        @concurrent
        static func sign(_ package: SideloadPackage, changes: SideloadChanges, plan: SigningPlan) async throws -> Outcome {
            guard !package.isProtected else { throw CocoaError(.featureUnsupported) }
            let app = package.app
            let work = package.folder.appending(path: "Signing", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

            var droppedExtensions = removeLeftovers(in: app)
            var missing = Set<AppFeature>()

            // The original permissions disappear with the first change.
            let appEntitlements = requestedEntitlements(of: app)
            for appex in extensions(in: app) {
                let requested = requestedEntitlements(of: appex)
                var plist = PropertyList.read(appex.appending(path: "Info.plist")) ?? [:]
                let id = renamed(plist["CFBundleIdentifier"] as? String ?? "", from: package.info.bundleID, to: changes.bundleID)
                guard let profile = plan.extensionProfiles[id] else {
                    try FileManager.default.removeItem(at: appex)
                    droppedExtensions = true
                    continue
                }
                plist["CFBundleIdentifier"] = id
                plist["CFBundleShortVersionString"] = changes.version
                try PropertyList.write(plist, to: appex.appending(path: "Info.plist"))
                try signCode(inside: appex, identity: plan.identity)
                let entitlements = SigningEntitlements(requested: requested, profile: profile, bundleID: id)
                missing.formUnion(entitlements.missing)
                try sign(appex, profile: profile, entitlements: entitlements.granted, identity: plan.identity, work: work)
            }

            try apply(changes, to: app, original: package.info)
            try signCode(inside: app, identity: plan.identity)
            let entitlements = SigningEntitlements(requested: appEntitlements, profile: plan.profile, bundleID: changes.bundleID)
            missing.formUnion(entitlements.missing)
            try sign(app, profile: plan.profile, entitlements: entitlements.granted, identity: plan.identity, work: work)

            // iOS explains a bad signature poorly, so it is checked here.
            try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
            return Outcome(missingFeatures: missing.sorted(), droppedExtensions: droppedExtensions)
        }

        private static func sign(
            _ bundle: URL,
            profile: ProvisioningProfile,
            entitlements: [String: Any],
            identity: SigningIdentity,
            work: URL,
        ) throws {
            try profile.file.write(to: bundle.appending(path: "embedded.mobileprovision"))
            let file = work.appending(path: "\(UUID().uuidString).plist")
            try PropertyList.write(entitlements, to: file, format: .xml)
            try run("/usr/bin/codesign", signingArguments(identity) + ["--entitlements", file.path, bundle.path])
        }

        /// Signs frameworks and libraries, the innermost first. Extensions are
        /// bundles of their own and already signed.
        private static func signCode(inside bundle: URL, identity: SigningIdentity) throws {
            let files = FileManager.default.enumerator(at: bundle, includingPropertiesForKeys: nil)
            var nested: [URL] = []
            while let file = files?.nextObject() as? URL {
                if file.pathExtension == "appex" {
                    files?.skipDescendants()
                } else if ["framework", "dylib"].contains(file.pathExtension) {
                    nested.append(file)
                }
            }
            for file in nested.sorted(by: { $0.pathComponents.count > $1.pathComponents.count }) {
                try run("/usr/bin/codesign", signingArguments(identity) + [file.path])
            }
        }

        private static func signingArguments(_ identity: SigningIdentity) -> [String] {
            ["--force", "--sign", identity.fingerprint, "--timestamp=none", "--generate-entitlement-der"]
        }

        private static func requestedEntitlements(of bundle: URL) -> [String: Any] {
            guard let output = try? run("/usr/bin/codesign", ["--display", "--entitlements", "-", "--xml", bundle.path]) else { return [:] }
            return PropertyList.parse(output) ?? [:]
        }

        // MARK: - Changes

        /// Drops what belongs to the previous signature or only works for the
        /// original developer. Returns whether that included a watch app.
        private static func removeLeftovers(in app: URL) -> Bool {
            for name in ["_CodeSignature", "SC_Info", "embedded.mobileprovision", "com.apple.WatchPlaceholder"] {
                try? FileManager.default.removeItem(at: app.appending(path: name))
            }
            return (try? FileManager.default.removeItem(at: app.appending(path: "Watch"))) != nil
        }

        private static func apply(_ changes: SideloadChanges, to app: URL, original: SideloadPackage.AppInfo) throws {
            let file = app.appending(path: "Info.plist")
            var plist = PropertyList.read(file) ?? [:]
            plist["CFBundleIdentifier"] = changes.bundleID
            plist["CFBundleShortVersionString"] = changes.version
            // Limits the app to the models the store prepared this copy for.
            plist["UISupportedDevices"] = nil
            if changes.name != original.name {
                plist["CFBundleDisplayName"] = changes.name
                try removeTranslatedNames(in: app)
            }
            try PropertyList.write(plist, to: file)
        }

        /// Translations would win over the name the user chose.
        private static func removeTranslatedNames(in app: URL) throws {
            let folders = try FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: nil)
            for folder in folders where folder.pathExtension == "lproj" {
                let file = folder.appending(path: "InfoPlist.strings")
                guard var strings = PropertyList.read(file), strings["CFBundleDisplayName"] != nil else { continue }
                strings["CFBundleDisplayName"] = nil
                try PropertyList.write(strings, to: file)
            }
        }

        // MARK: - Tools

        @discardableResult
        private static func run(_ tool: String, _ arguments: [String]) throws -> Data {
            try Task.checkCancellation()
            let process = Process()
            let output = Pipe()
            let errors = Pipe()
            process.executableURL = URL(filePath: tool)
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = errors
            process.standardInput = FileHandle.nullDevice
            try process.run()
            // Neither stream is long enough to fill its buffer while the other
            // is being read.
            let data = try output.fileHandleForReading.readToEnd() ?? Data()
            let message = try errors.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw Failure(message: String(decoding: message, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
            }
            return data
        }
    }
#endif
