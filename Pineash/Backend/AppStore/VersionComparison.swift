//
//  VersionComparison.swift
//  Pineash
//

import Foundation

enum VersionComparison {
    /// Compares dotted versions number by number, so 1.10 is newer than 1.9
    /// and 2.0 is the same as 2.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = normalized(candidate)
        let rhs = normalized(current)
        return lhs.compare(rhs, options: [.numeric]) == .orderedDescending
    }

    private static func normalized(_ version: String) -> String {
        var parts = version.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false)
        while parts.count > 1, let last = parts.last, !last.isEmpty, last.allSatisfy({ $0 == "0" }) {
            parts.removeLast()
        }
        return parts.joined(separator: ".")
    }
}
