//
//  InstallJourneyView.swift
//  Pineash
//

import SwiftUI

/// Shows where an app is on its way from the App Store to the device, and what
/// to do when it stops.
struct InstallJourneyView: View {
    let flow: InstallFlow
    let appName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(InstallFlow.Step.allCases, id: \.self) { step in
                JourneyStep(step: step, flow: flow)
            }
        }
        .padding(.vertical, 6)
        .animation(.smooth, value: flow.phase)

        switch flow.phase {
        case .needsAuthorization:
            #if os(macOS)
                AuthorizationGuide(appName: appName, accountID: flow.accountID, device: flow.device)
            #endif
            retryLaunchButton
        case .deviceLocked:
            Notice(
                kind: .attention,
                title: Text("Unlock the device"),
                message: Text("\(appName) is installed. It opens as soon as you unlock the device."),
            )
            retryLaunchButton
        case let .failed(_, message):
            Notice(kind: .failure, title: Text("Something went wrong"), message: Text(message))
            Button("Try Again") { flow.retry() }
        case .idle, .acquiringLicense, .running, .readyToInstall, .verified:
            EmptyView()
        }
    }

    @ViewBuilder
    private var retryLaunchButton: some View {
        #if os(macOS)
            Button("Open Again") { flow.retryLaunch() }
        #endif
    }
}

private struct JourneyStep: View {
    let step: InstallFlow.Step
    let flow: InstallFlow

    private var status: JourneyRowStatus {
        if flow.isDone(step) {
            return .done
        }
        guard flow.currentStep == step else { return .pending }
        return switch flow.phase {
        case .failed: .failed
        case .needsAuthorization, .deviceLocked: .attention
        case .readyToInstall: .pending
        default: .active
        }
    }

    private var title: Text {
        switch step {
        case .download: Text("Download")
        case .install: Text("Install")
        #if os(macOS)
            case .launch: Text("Open to check it works")
        #endif
        }
    }

    var body: some View {
        JourneyRow(title: title, status: status) {
            if step == .download, status == .active {
                if let manifest = flow.manifest {
                    DownloadProgress(manifest: manifest)
                } else if flow.phase == .acquiringLicense {
                    Text("Adding it to the account…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

enum JourneyRowStatus {
    case pending
    case active
    case done
    case attention
    case failed
}

/// One step on the way to the device, with a mark for how it is going.
struct JourneyRow<Detail: View>: View {
    let title: Text
    let status: JourneyRowStatus
    @ViewBuilder var detail: Detail

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            marker
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 6) {
                title
                    .foregroundStyle(status == .pending ? .secondary : .primary)
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityStatus)
    }

    @ViewBuilder
    private var marker: some View {
        switch status {
        case .pending:
            Image(systemName: "circle")
                .foregroundStyle(.tertiary)
        case .active:
            ProgressView()
                .controlSize(.small)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .attention:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case .failed:
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }

    private var accessibilityStatus: Text {
        switch status {
        case .pending: Text("Waiting")
        case .active: Text("In Progress")
        case .done: Text("Completed")
        case .attention: Text("Needs attention")
        case .failed: Text("Failed")
        }
    }
}

/// Progress of one download. Kept apart so its frequent updates redraw
/// nothing else.
struct DownloadProgress: View {
    let manifest: PackageManifest

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: manifest.state.percent)
            Text(manifest.statusText)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

extension PackageManifest {
    var statusText: String {
        if let error = state.error {
            return error
        }
        let percent = state.percent.formatted(.percent.precision(.fractionLength(0)))
        return switch state.status {
        case .pending:
            String(localized: "Waiting…")
        case .downloading:
            state.speed.isEmpty ? percent : String(localized: "\(percent) at \(state.speed)/s")
        case .paused:
            String(localized: "Paused at \(percent)")
        case .completed:
            String(localized: "Ready to install")
        case .failed:
            String(localized: "Download failed.")
        }
    }
}
