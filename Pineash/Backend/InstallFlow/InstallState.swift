//
//  InstallState.swift
//  Pineash
//

import Foundation

/// How a version on offer compares with the one on the device.
enum InstallState: Equatable {
    case notInstalled
    case outdated
    case installed

    init(installed: String?, offered: String) {
        guard let installed else {
            self = .notInstalled
            return
        }
        self = VersionComparison.isNewer(offered, than: installed) ? .outdated : .installed
    }
}
