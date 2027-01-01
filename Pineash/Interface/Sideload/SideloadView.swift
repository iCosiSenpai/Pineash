//
//  SideloadView.swift
//  Pineash
//

#if os(macOS)
    import SwiftUI
    import UniformTypeIdentifiers

    /// Installs an app from a file, signed with the user's own certificate.
    struct SideloadView: View {
        @State private var flow = SideloadFlow.this
        @State private var deviceManager = DeviceManager.this
        @State private var isChoosingFile = false

        var body: some View {
            NavigationStack {
                Form {
                    if let package = flow.package {
                        SideloadPackageSections(package: package, flow: flow)
                    } else {
                        filePicker
                        if let device = deviceManager.selectedDevice {
                            SideloadedAppsSection(device: device)
                        }
                    }
                }
                .formStyle(.grouped)
                .navigationTitle("Sideload")
                .toolbar {
                    if flow.package != nil {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Close") { flow.close() }
                                .disabled(flow.isRunning)
                        }
                    }
                }
            }
            .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .data]) { result in
                if case let .success(file) = result {
                    flow.open(file)
                }
            }
            .task {
                await deviceManager.loadDevices()
                guard let device = deviceManager.selectedDevice else { return }
                await SideloadLibrary.this.refresh(on: device)
                await SideloadLibrary.this.renewExpiring(on: device)
            }
        }

        private var filePicker: some View {
            Section {
                VStack(spacing: 12) {
                    if flow.isOpening {
                        ProgressView("Opening the app…")
                    } else {
                        Image(systemName: "shippingbox")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text("Drop an IPA file here")
                            .font(.headline)
                        Text("\(AppIdentity.name) signs it with your certificate, installs it and renews it before it expires.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Choose File…") { isChoosingFile = true }
                            .controlSize(.large)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                if let error = flow.openingError {
                    Notice(kind: .failure, title: Text("The file could not be opened"), message: Text(error))
                }
            }
        }
    }

    // MARK: - An open file

    private struct SideloadPackageSections: View {
        let package: SideloadPackage
        let flow: SideloadFlow
        @State private var deviceManager = DeviceManager.this

        var body: some View {
            Section {
                SideloadHeader(package: package)
                if package.isProtected {
                    Notice(
                        kind: .attention,
                        title: Text("This app comes from the App Store"),
                        message: Text("It keeps Apple's signature, so its name, version and ID cannot change."),
                    )
                }
            }
            if !package.isProtected {
                SideloadChangesSection(package: package, changes: changes, isSeparateCopy: flow.isSeparateCopy)
                    .disabled(flow.isRunning || flow.phase == .needsSigning)
            }
            Section {
                DeviceRow(isDisabled: flow.isRunning || flow.phase == .needsSigning)
                if flow.phase != .ready {
                    SideloadJourney(flow: flow, package: package)
                }
                actions
            } footer: {
                if flow.phase == .ready, let plan = flow.plan {
                    Text("Signed by \(plan.profile.teamName). Works until \(plan.expirationDate.formatted(date: .long, time: .omitted)).")
                }
            }
            .task(id: deviceManager.selectedDeviceID) {
                if let device = deviceManager.selectedDevice {
                    await flow.prepare(for: device)
                }
            }
        }

        /// `Binding($flow.changes)` would trap while the page closes, when the
        /// text fields read the value one last time after it is gone.
        private var changes: Binding<SideloadChanges> {
            Binding {
                flow.changes ?? SideloadChanges(package.info)
            } set: { newValue in
                if flow.changes != nil {
                    flow.changes = newValue
                }
            }
        }

        private var actions: some View {
            HStack {
                Spacer()
                switch flow.phase {
                case .running, .needsSigning:
                    Button("Cancel", role: .cancel) { flow.stop() }
                case .needsAuthorization, .needsDeveloperTrust, .deviceLocked:
                    Button("Open Again") { flow.retryLaunch() }
                case .needsDeveloperMode:
                    Button("Try Again") {
                        Task {
                            await deviceManager.loadDevices()
                            install()
                        }
                    }
                case .ready, .failed, .installed:
                    Button(flow.phase == .installed ? "Install Again" : "Install") { install() }
                        .buttonStyle(.borderedProminent)
                        .disabled(deviceManager.selectedDevice == nil || (!package.isProtected && flow.changes?.problem != nil))
                }
            }
            .controlSize(.large)
        }

        private func install() {
            guard let device = deviceManager.selectedDevice else { return }
            flow.start(on: device)
        }
    }

    private struct SideloadHeader: View {
        let package: SideloadPackage
        @State private var icon: NSImage?

        var body: some View {
            HStack(spacing: 16) {
                Group {
                    if let icon {
                        Image(nsImage: icon)
                            .resizable()
                            .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    } else {
                        Image(systemName: "app.dashed")
                            .resizable()
                            .fontWeight(.ultraLight)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(package.info.name)
                        .font(.title2.bold())
                    Text("Version \(package.info.version)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .task(id: package.id) { icon = package.icon.flatMap(NSImage.init(contentsOf:)) }
        }
    }

    private struct SideloadChangesSection: View {
        let package: SideloadPackage
        @Binding var changes: SideloadChanges
        let isSeparateCopy: Bool

        var body: some View {
            Section {
                TextField("Name", text: $changes.name)
                TextField("Version", text: $changes.version)
                    .monospacedDigit()
                TextField("Bundle ID", text: $changes.bundleID)
                    .autocorrectionDisabled()
            } header: {
                Text("On Your Device")
            } footer: {
                switch changes.problem {
                case .emptyName:
                    Text("Enter a name.").foregroundStyle(.red)
                case .invalidVersion:
                    Text("Use only numbers and dots, such as 1.2.0.").foregroundStyle(.red)
                case .invalidBundleID:
                    Text("Use letters, numbers and hyphens separated by dots, such as com.example.app.").foregroundStyle(.red)
                case nil:
                    if isSeparateCopy, changes.bundleID != package.info.bundleID {
                        Text("\(package.info.name) is already on the device from the App Store. This copy gets its own ID, so both stay.")
                    } else {
                        Text("Change them if you like. The same bundle ID updates the app and keeps its data.")
                    }
                }
            }
        }
    }

    // MARK: - Progress

    private struct SideloadJourney: View {
        let flow: SideloadFlow
        let package: SideloadPackage

        private var name: String {
            package.isProtected ? package.info.name : flow.changes?.name ?? package.info.name
        }

        var body: some View {
            if flow.phase == .installed {
                Notice(
                    kind: .success,
                    title: Text("Installed on \(flow.device?.name ?? "")"),
                    message: Text("\(name) opened correctly."),
                )
                limitations
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(flow.steps, id: \.self) { step in
                        JourneyRow(title: title(of: step), status: status(of: step)) { EmptyView() }
                    }
                }
                .padding(.vertical, 6)
                guidance
            }
        }

        @ViewBuilder
        private var limitations: some View {
            if let outcome = flow.outcome {
                if !outcome.missingFeatures.isEmpty {
                    let features = outcome.missingFeatures.map(\.title).formatted(.list(type: .and))
                    Text("Without the original developer's signature these do not work: \(features).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if outcome.droppedExtensions {
                    Text("Widgets, extensions or the watch app were left out, because your certificate does not cover them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }

        @ViewBuilder
        private var guidance: some View {
            switch flow.phase {
            case .needsSigning:
                SigningGuide(bundleID: flow.changes?.bundleID ?? package.info.bundleID)
            case .needsDeveloperMode:
                Notice(
                    kind: .attention,
                    title: Text("Turn on Developer Mode"),
                    message: Text("iOS asks for it before it opens apps signed on a Mac. It is needed once per device."),
                )
                NumberedSteps(steps: [
                    Text("On the device, open Settings › Privacy & Security › Developer Mode."),
                    Text("Turn it on, let the device restart and confirm."),
                ])
                openSettings(.privacy)
            case .needsDeveloperTrust:
                Notice(
                    kind: .attention,
                    title: Text("Trust your certificate"),
                    message: Text("\(name) is installed, but iOS wants you to approve who signed it. This is needed once."),
                )
                NumberedSteps(steps: [
                    Text("On the device, open Settings › General › VPN & Device Management."),
                    Text("Choose your account under Developer App and tap Trust."),
                ])
                openSettings(.profiles)
            case .needsAuthorization:
                AuthorizationGuide(appName: name, accountID: package.purchaser, device: flow.device)
            case .deviceLocked:
                Notice(
                    kind: .attention,
                    title: Text("Unlock the device"),
                    message: Text("\(name) is installed. It opens as soon as you unlock the device."),
                )
            case let .failed(_, message):
                Notice(kind: .failure, title: Text("Something went wrong"), message: Text(message))
            case .ready, .running, .installed:
                EmptyView()
            }
        }

        @ViewBuilder
        private func openSettings(_ page: DeviceCTL.SettingsPage) -> some View {
            if let device = flow.device {
                OpenSettingsButton("Open That Page on \(device.name)", page: page, device: device)
            }
        }

        private func title(of step: SideloadFlow.Step) -> Text {
            switch step {
            case .sign: Text("Sign with your certificate")
            case .install: Text("Install")
            case .launch: Text("Open to check it works")
            }
        }

        private func status(of step: SideloadFlow.Step) -> JourneyRowStatus {
            guard let current = flow.currentStep else { return .pending }
            if step.rawValue < current.rawValue {
                return .done
            }
            guard step == current else { return .pending }
            return switch flow.phase {
            case .running: .active
            case .failed: .failed
            default: .attention
            }
        }
    }

    /// Helps create the certificate and profile Apple requires. Both free and
    /// paid accounts work.
    private struct SigningGuide: View {
        let bundleID: String
        @Environment(\.openURL) private var openURL
        @State private var errorMessage: String?

        var body: some View {
            Notice(
                kind: .attention,
                title: Text("Apple's permission is missing"),
                message: Text("Xcode can get it for free with your Apple Account. This continues on its own as soon as it is there."),
            )
            NumberedSteps(steps: [
                Text("In Xcode, open Settings › Accounts and add your Apple Account if it is not there."),
                Text("Choose Prepare with Xcode, select your team under Signing & Capabilities and your device at the top."),
                Text("Press Run once."),
            ])
            HStack {
                Button("Prepare with Xcode") { prepare() }
                    .buttonStyle(.borderedProminent)
                Button("Get Xcode") {
                    if let url = URL(string: "macappstore://apps.apple.com/app/id497799835") {
                        openURL(url)
                    }
                }
            }
            Text("With a free account apps work for 7 days, then Xcode has to renew the permission. With a paid one they work for up to a year.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }

        private func prepare() {
            do {
                try SigningProject.open(bundleID: bundleID, teamID: ProvisioningProfile.installed().first?.teamID)
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Installed apps

    private struct SideloadedAppsSection: View {
        let device: DeviceCTL.Device
        @State private var library = SideloadLibrary.this

        var body: some View {
            let apps = library.apps(on: device)
            if !apps.isEmpty {
                Section {
                    ForEach(apps) { app in
                        SideloadedAppRow(app: app, device: device)
                    }
                } header: {
                    Label(device.name, systemImage: device.type.symbol)
                } footer: {
                    Text("Apps about to expire are renewed when \(AppIdentity.name) is open and the device is in reach.")
                }
            }
        }
    }

    private struct SideloadedAppRow: View {
        let app: SideloadedApp
        let device: DeviceCTL.Device
        @State private var library = SideloadLibrary.this

        var body: some View {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.changes.name)
                        .font(.headline)
                    if let failure = library.failures[app.id] {
                        Text(failure)
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    } else {
                        Text("Version \(app.changes.version), works until \(app.expirationDate.formatted(date: .long, time: .omitted))")
                            .font(.subheadline)
                            .foregroundStyle(SideloadLibrary.needsRenewal(app) ? .orange : .secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if library.renewing.contains(app.id) {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    if library.failures[app.id] != nil {
                        Button("Prepare with Xcode") {
                            try? SigningProject.open(bundleID: app.changes.bundleID, teamID: ProvisioningProfile.installed().first?.teamID)
                        }
                    }
                    Button("Renew") { Task { await library.renew(app, on: device) } }
                }
            }
            .padding(.vertical, 4)
            .contextMenu {
                Button("Stop Renewing", role: .destructive) { library.forget(app) }
            }
        }
    }
#endif
