//
//  main.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import Digger
import Logging
import SwiftUI

LoggingSystem.bootstrap { label in
    LogManagerHandler(label: label)
}

let logger = {
    var logger = Logger(label: "pineash")
    logger.logLevel = .debug
    return logger
}()

APLogger.verbose = false
APLogger.logger = Logger(label: "pineash.applepackage")

let version = [
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
    Bundle.main.infoDictionary?["CFBundleVersion"] as? String,
]
.compactMap { $0 ?? "?" }
.joined(separator: " ")

let bundleIdentifier = Bundle.main.bundleIdentifier!
logger.info("Pineash \(bundleIdentifier) \(version) starting up...")
logger.info("Platform: \(ProcessInfo.processInfo.operatingSystemVersionString)")

private let availableDirectories = FileManager
    .default
    .urls(for: .documentDirectory, in: .userDomainMask)
// Accounts, settings and downloads keep the names Asspp gave them, here and in
// the keychain, so that Pineash can replace it without losing anything.
let documentsDirectory = availableDirectories[0]
    .appendingPathComponent("Asspp")
let temporaryDirectory = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent(bundleIdentifier)

// The directories must exist before module-scope singletons touch them, so
// these stay on the launch path.
try? FileManager.default.createDirectory(at: documentsDirectory, withIntermediateDirectories: true)
try? FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)

// Pruning empty leftover directories and warming up hostName are not needed
// before the first frame; keep the recursive scans off the launch path.
Task.detached(priority: .background) {
    for base in [documentsDirectory, temporaryDirectory] {
        let enumerator = FileManager.default.enumerator(atPath: base.path)
        while let file = enumerator?.nextObject() as? String {
            let path = base.appendingPathComponent(file)
            if let content = try? FileManager.default.contentsOfDirectory(atPath: path.path),
               content.isEmpty
            {
                try? FileManager.default.removeItem(at: path)
            }
        }
    }
    _ = ProcessInfo.processInfo.hostName
}

DiggerManager.shared.maxConcurrentTasksCount = 3
DiggerManager.shared.startDownloadImmediately = true

App.main()

private struct App: SwiftUI.App {
    #if canImport(UIKit)
        @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #endif

    #if canImport(AppKit) && !canImport(UIKit)
        @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #endif

    var body: some Scene {
        #if os(macOS)
            Window(AppIdentity.name, id: "main-window") {
                MainView()
            }
            .defaultSize(width: 860, height: 640)
            .commands { SectionCommands() }
        #else
            WindowGroup(id: "main-window") {
                MainView()
            }
        #endif
    }
}
