//
//  LaunchCheck.swift
//  Pineash
//

import Foundation

/// What happened when a freshly installed app was opened on the device.
enum LaunchOutcome: Equatable {
    case launched
    /// Apple's DRM refused to start the app because the device has never been
    /// authorized for the account that downloaded it.
    case needsAuthorization
    case deviceLocked
    /// Signed on this Mac, but the user has not approved the developer yet.
    case needsDeveloperTrust
    case failed(String)
}

enum LaunchCheck {
    static let reasonKey = "BSErrorCodeDescription"

    /// Reads the error chain `devicectl` reports for a failed launch.
    static func classify(_ error: NSError) -> LaunchOutcome {
        let chain = errorChain(error)
        if chain.contains(where: isFairPlayFailure) {
            return .needsAuthorization
        }
        if chain.contains(where: isLocked) {
            return .deviceLocked
        }
        if chain.contains(where: isUntrustedDeveloper) {
            return .needsDeveloperTrust
        }
        let reason = chain.lazy
            .compactMap { $0.userInfo[NSLocalizedFailureReasonErrorKey] as? String }
            .first
        return .failed(reason ?? error.localizedDescription)
    }

    private static func isFairPlayFailure(_ error: NSError) -> Bool {
        error.domain == "FBProcessExit"
            && (error.userInfo[reasonKey] as? String)?.lowercased() == "fairplay"
    }

    private static func isLocked(_ error: NSError) -> Bool {
        (error.userInfo[reasonKey] as? String)?.lowercased() == "locked"
    }

    /// iOS reports a bad signature the same way. Pineash verifies signatures
    /// before installing, so an unapproved developer is what is left.
    private static func isUntrustedDeveloper(_ error: NSError) -> Bool {
        (error.userInfo[reasonKey] as? String)?.lowercased() == "security"
    }

    private static func errorChain(_ error: NSError) -> [NSError] {
        var chain = [error]
        while let next = chain.last?.userInfo[NSUnderlyingErrorKey] as? NSError, chain.count < 16 {
            chain.append(next)
        }
        return chain
    }
}
