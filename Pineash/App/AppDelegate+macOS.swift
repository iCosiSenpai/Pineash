//
//  AppDelegate+macOS.swift
//  Pineash
//

#if canImport(AppKit) && !canImport(UIKit)
    import AppKit

    class AppDelegate: NSObject, NSApplicationDelegate {
        var activityToken: NSObjectProtocol?

        func applicationWillFinishLaunching(_: Notification) {
            // Remove the "Show Tab Bar" / "Show All Tabs" items from the View
            // menu; this single-window app has no use for window tabbing.
            NSWindow.allowsAutomaticWindowTabbing = false
            // Apps unpacked by a session that did not end cleanly.
            try? FileManager.default.removeItem(at: temporaryDirectory.appending(path: "Sideload"))
        }

        func applicationDidFinishLaunching(_: Notification) {
            Task { @MainActor in
                self.observeDownloadCount()
            }
        }

        @MainActor
        private func observeDownloadCount() {
            withObservationTracking {
                let count = Downloads.this.runningTaskCount
                NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
                updateProcessActivity(isDownloading: count > 0)
            } onChange: {
                Task { @MainActor in
                    self.observeDownloadCount()
                }
            }
        }

        private func updateProcessActivity(isDownloading: Bool) {
            if isDownloading, activityToken == nil {
                activityToken = ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiated, .idleSystemSleepDisabled],
                    reason: "Downloading App Store packages",
                )
            } else if !isDownloading, let token = activityToken {
                ProcessInfo.processInfo.endActivity(token)
                activityToken = nil
            }
        }

        func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
            Downloads.this.runningTaskCount == 0
        }
    }
#endif
