//
//  SigningProject.swift
//  Pineash
//

#if os(macOS)
    import AppKit

    /// A one-file Xcode project that makes Xcode create the missing profile.
    /// Only Xcode may talk to the user's developer account, so it has to be
    /// the one asking Apple for it.
    enum SigningProject {
        @MainActor
        static func open(bundleID: String, teamID: String?) throws {
            // Outside the app's container, where Xcode can read it freely.
            let folder = URL(filePath: "/private/tmp/PineashSigning/\(UUID().uuidString)", directoryHint: .isDirectory)
            NSWorkspace.shared.open(try create(in: folder, bundleID: bundleID, teamID: teamID))
        }

        static func create(in folder: URL, bundleID: String, teamID: String?) throws -> URL {
            let project = folder.appending(path: "Signing.xcodeproj", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
            try Data(source.utf8).write(to: folder.appending(path: "App.swift"))
            try Data(projectFile(bundleID: bundleID, teamID: teamID ?? "").utf8).write(to: project.appending(path: "project.pbxproj"))
            return project
        }

        private static let source = """
        import SwiftUI

        // Press Run once: Xcode asks Apple for the permission your app needs.
        // This placeholder is replaced by the real app right after.
        @main struct SigningApp: App {
            var body: some Scene { WindowGroup { ProgressView() } }
        }
        """

        private static func projectFile(bundleID: String, teamID: String) -> String {
            """
            // !$*UTF8*$!
            {
                archiveVersion = 1;
                classes = {};
                objectVersion = 56;
                objects = {
                    A1 = {isa = PBXBuildFile; fileRef = A2; };
                    A2 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = App.swift; sourceTree = "<group>"; };
                    A3 = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Signing.app; sourceTree = BUILT_PRODUCTS_DIR; };
                    A4 = {isa = PBXGroup; children = (A2, A5); sourceTree = "<group>"; };
                    A5 = {isa = PBXGroup; children = (A3); name = Products; sourceTree = "<group>"; };
                    A6 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (A1); runOnlyForDeploymentPostprocessing = 0; };
                    A7 = {isa = PBXNativeTarget; buildConfigurationList = B1; buildPhases = (A6); buildRules = (); dependencies = (); name = Signing; productName = Signing; productReference = A3; productType = "com.apple.product-type.application"; };
                    A8 = {isa = PBXProject; attributes = {BuildIndependentTargetsInParallel = 1; }; buildConfigurationList = B2; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base); mainGroup = A4; productRefGroup = A5; projectDirPath = ""; projectRoot = ""; targets = (A7); };
                    B1 = {isa = XCConfigurationList; buildConfigurations = (B3); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; };
                    B2 = {isa = XCConfigurationList; buildConfigurations = (B4); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; };
                    B3 = {isa = XCBuildConfiguration; name = Debug; buildSettings = {
                        CODE_SIGN_STYLE = Automatic;
                        CURRENT_PROJECT_VERSION = 1;
                        DEVELOPMENT_TEAM = "\(teamID)";
                        GENERATE_INFOPLIST_FILE = YES;
                        INFOPLIST_KEY_UILaunchScreen_Generation = YES;
                        INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
                        MARKETING_VERSION = 1.0;
                        PRODUCT_BUNDLE_IDENTIFIER = "\(bundleID)";
                        PRODUCT_NAME = "$(TARGET_NAME)";
                        SWIFT_VERSION = 5.0;
                        TARGETED_DEVICE_FAMILY = "1,2";
                    }; };
                    B4 = {isa = XCBuildConfiguration; name = Debug; buildSettings = {
                        IPHONEOS_DEPLOYMENT_TARGET = 17.0;
                        ONLY_ACTIVE_ARCH = YES;
                        SDKROOT = iphoneos;
                    }; };
                };
                rootObject = A8;
            }
            """
        }
    }
#endif
