# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

**Note**: `CLAUDE.md` is a symlink to `AGENTS.md`. Edit `AGENTS.md` directly.

## Project Overview

Pineash is a multi-account App Store management app (iOS + macOS) for searching, downloading, and installing IPA files. It uses an Xcode workspace (`Pineash.xcworkspace`) with SPM dependencies including [ApplePackage](https://github.com/Lakr233/ApplePackage), the core library for App Store API communication, IPA handling, and signature injection.

Bundle ID: `io.github.icosisenpai.pineash`. Deployment targets: iOS 17.0, macOS 15.0. Supports iPhone, iPad, and Mac (native, not Catalyst).

Pineash continues [Lakr233/Asspp](https://github.com/Lakr233/Asspp), which is archived, from commit `6682eb8`. Accounts, settings and downloads keep Asspp's names in the keychain and in `Documents/Asspp`, so that Pineash can replace it without losing anything.

## Build Commands

```bash
# Build for iOS (device)
xcodebuild -workspace Pineash.xcworkspace -scheme Pineash -configuration Debug -destination 'generic/platform=iOS' build | xcbeautify

# Build for macOS
xcodebuild -workspace Pineash.xcworkspace -scheme Pineash -configuration Debug -destination 'platform=macOS' build | xcbeautify

# Build for iOS simulator
xcodebuild -workspace Pineash.xcworkspace -scheme Pineash -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17' build | xcbeautify

# Unit tests (hosted by the app; the macOS destination also covers DeviceCTL)
xcodebuild -workspace Pineash.xcworkspace -scheme Pineash -destination 'platform=macOS' test | xcbeautify

# Release packages, without any developer identity
Resources/Scripts/build.release.sh ios Pineash-unsigned.ipa
Resources/Scripts/build.release.sh macos Pineash-macOS.zip
```

**Important**: Always use `Pineash.xcworkspace` (not `.xcodeproj`) because the workspace manages SPM package resolution. Always pipe xcodebuild output through `xcbeautify` to reduce output verbosity and save tokens.

## Code Signing Setup

`Configuration/Developer.xcconfig` is gitignored and must exist for builds. It provides code signing settings:

```
DEVELOPMENT_TEAM = <your team ID>
CODE_SIGN_STYLE = Automatic
CODE_SIGN_IDENTITY = Apple Development
```

On macOS a Developer ID identity with manual signing is enough: the Mac build uses `Pineash-macOS.entitlements`, which has no keychain group, and keeps accounts in the login keychain.

A build phase script errors if this file is missing. An empty file is enough to build without signing, as the CI does. Release packages are built from a copy of the repository, so your signing settings never end up in them.

## Build Configuration

xcconfig hierarchy: `Debug.xcconfig`/`Release.xcconfig` → `Base.xcconfig` → `Version.xcconfig`, plus `Developer.xcconfig` for signing. The app's name (`APP_NAME`) and version numbers are in `Configuration/Version.xcconfig` (single source of truth); code reads the name from `AppIdentity.name`, so never write it in a string. The Mac has its own `Configuration/Info-macOS.plist`, which registers IPA files.

## Architecture

### App Entry Point

`Pineash/App/main.swift` — initializes logging (`LogManagerHandler`), configures `ApplePackage` device identifier, and sets up `Digger` download manager (max 3 concurrent). `MainView` is the root on every platform.

### Backend Layer (`Pineash/Backend/`)

- **AppStore/**: `AppStore` singleton manages accounts and device identifier. `StoreListing` is one app with its offers in every country the user has an account for, `AppStore.candidates(for:)` orders the accounts that can download it, `StoreLink` parses App Store links. `AuthenticationService` handles auth using ApplePackage's SAP-signed authenticator; `AddAccountView` retains the authenticator across verification-code attempts. `AppPackage`/`AppPackageArchive`/`UserAccount` are model wrappers around ApplePackage types.
- **Downloader/**: `Downloads` singleton manages download queue via `Digger`. `PackageManifest` tracks per-download state and IPA signature injection. Downloads persist to `Documents/Asspp/Packages/`.
- **Certificate/**: Creates and stores the per-device certificate authority and checks whether iOS trusts it. See `Resources/Document/LOCAL_CERTIFICATES.md`.
- **Installer/**: Vapor HTTPS server, loopback only, serving IPA files for OTA installation via `itms-services://`. `CertificateServer` hands the authority to Safari.
- **InstallFlow/**: `InstallFlow` takes one app from the store to a device in one action; `InstallCenter` keeps flows alive across pages. `UpdateCenter` finds updates on iOS by comparing downloads with the store. `InstalledApps` (iOS) remembers what was installed from here; iOS hides the list of apps, so a removed one is only noticed when opening it fails. Installing moves rows between sections, so the install sheet and its alerts are presented by `MainView` through `InstallCenter.this.present(_:)`, never by a row.
- **DeviceCTL/**: macOS-only device management via `devicectl` CLI. `DeviceManager.this` installs, updates and tracks apps on connected devices. Installations queue per device. `LaunchCheck` tells a missing FairPlay authorization from other launch failures, and `LaunchObstacle` waits for the user to remove it without opening the app. `DeviceProfiles` lists and removes configuration profiles through Apple's private MobileDevice framework, loaded at run time; the sandbox needs the `usbmuxd` exception in `Pineash-macOS.entitlements` for it.
- **Sideload/**: macOS-only. `SideloadPackage` unpacks an IPA, `SigningPlan` picks a certificate and profile among those Xcode keeps on the Mac, `SideloadSigner` applies name, version and bundle ID and signs with `codesign`, `SideloadFlow` drives the whole thing and `SideloadLibrary` keeps the original to renew it. Apps protected by FairPlay (`ExecutableProtection`) keep their signature and are never modified or decrypted. `SigningProject` writes a small Xcode project when a profile is missing.
- **LogManager.swift**: Thread-safe log singleton feeding `Settings/LogView`.

### Interface Layer (`Pineash/Interface/`)

SwiftUI views organized by feature: Home, Search, Download, Install, Installed and Sideload (macOS only), Account, Setting, plus `Shared` pieces (`AppRow`, `AppHeader`, `Notice`, `NumberedSteps`). `MainView` uses `NavigationSplitView` sidebar on macOS and `TabView` on iOS; `Navigator.this` holds the current section.

### Key Patterns

- **Observation**: `AppStore`, `Downloads`, `Installer`, `DeviceManager`, `PackageManifest` all use `@Observable` (not legacy `ObservableObject`).
- **Persistence**: Custom `@PublishedPersist` / `@Persist` property wrappers (in `Extension/PublishedPersist.swift`) back properties to file storage (`Documents/Config/`) or Keychain. Accounts stored in Keychain; downloads and settings use file storage.
- **Platform branching**: Heavy use of `#if os(macOS)` / `#if os(iOS)` / `#if canImport(UIKit)` for platform-specific code paths.
- **Singletons**: `AppStore.this`, `Downloads.this`, `DeviceManager.this`, `InstallCenter.this`, `UpdateCenter.this`, `LocalCertificateStore.this`, `DeviceCertificates.this`, `SideloadFlow.this` and `SideloadLibrary.this` are `@MainActor` singletons.
- **Credentials**: Passwords and tokens live in the keychain only. `PackageManifest` strips them, because manifests are saved as plain files.
- **Localization**: English, Italian and Simplified Chinese (zh-Hans) via `.xcstrings` format in `Pineash/App/`.

## Dependencies (SPM via Xcode)

- **ApplePackage** (remote) — App Store protocol, IPA handling
- **Vapor** — HTTPS server for iOS OTA installation
- **Digger** — Download manager with progress/speed tracking
- **Kingfisher** — Async image loading
- **swift-certificates** / **swift-asn1** — Per-device certificate authority
- **ZIPFoundation** — Unpacking sideloaded IPAs
- **KeychainAccess** — Keychain storage for accounts
- **AnyCodable** — Type-erased Codable values
- **ButtonKit** — Async button actions
- **swift-log** — Structured logging (`logger` global)

## Swift Code Style

- **Indentation**: 4 spaces. Opening brace on same line.
- **Naming**: PascalCase for types, camelCase for properties/methods. PascalCase filenames for types, `+` prefix for extension files.
- **Structure**: Early returns, guard statements for unwrapping, single responsibility per extension.
- **Modern Swift**: `@Observable` macro, `async/await`, `@MainActor`, opaque `some` types.
- **Memory**: `weak`/`unowned` references to break cycles, capture lists in closures.
