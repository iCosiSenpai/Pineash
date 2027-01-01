//
//  BackgroundAssertion.swift
//  Pineash
//

#if canImport(UIKit)
    import UIKit

    /// Keeps a local server answering for a short while after the user leaves
    /// for Safari or the Home Screen, where iOS fetches files from it.
    @MainActor
    final class BackgroundAssertion {
        private var identifier = UIBackgroundTaskIdentifier.invalid

        func begin(_ name: String) {
            end()
            identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
                MainActor.assumeIsolated { self?.end() }
            }
        }

        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
    }
#endif
