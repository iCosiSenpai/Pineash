//
//  ExecutableProtection.swift
//  Pineash
//

import Foundation

/// Tells whether Apple's DRM encrypts an executable. Such an app only runs
/// with its original signature, so it must never be signed again.
enum ExecutableProtection {
    static func isEncrypted(_ executable: URL) throws -> Bool {
        try isEncrypted(Data(contentsOf: executable, options: .mappedIfSafe))
    }

    static func isEncrypted(_ data: Data) -> Bool {
        sliceOffsets(in: data).contains { isSliceEncrypted(data, at: $0) }
    }

    /// Where each architecture starts in the file.
    private static func sliceOffsets(in data: Data) -> [Int] {
        guard let magic = data.integer(at: 0, bigEndian: true) else { return [] }
        let is64Bit = magic == 0xCAFE_BABF
        guard magic == 0xCAFE_BABE || is64Bit else { return [0] }
        let count = min(Int(data.integer(at: 4, bigEndian: true) ?? 0), 32)
        return (0 ..< count).compactMap { index in
            let entry = 8 + index * (is64Bit ? 32 : 20)
            // The upper half of a 64-bit offset is zero for any real app.
            return data.integer(at: entry + (is64Bit ? 12 : 8), bigEndian: true).map(Int.init)
        }
    }

    private static func isSliceEncrypted(_ data: Data, at start: Int) -> Bool {
        let headerSize: Int
        switch data.integer(at: start) {
        case 0xFEED_FACF: headerSize = 32
        case 0xFEED_FACE: headerSize = 28
        default: return false
        }
        guard let commandCount = data.integer(at: start + 16) else { return false }
        var offset = start + headerSize
        for _ in 0 ..< min(commandCount, 10000) {
            guard let command = data.integer(at: offset),
                  let size = data.integer(at: offset + 4), size >= 8
            else { return false }
            // LC_ENCRYPTION_INFO and LC_ENCRYPTION_INFO_64
            if command == 0x21 || command == 0x2C {
                return (data.integer(at: offset + 16) ?? 0) != 0
            }
            offset += Int(size)
        }
        return false
    }
}

private extension Data {
    func integer(at offset: Int, bigEndian: Bool = false) -> UInt32? {
        guard offset >= 0, offset <= count - 4 else { return nil }
        let bytes = self[(startIndex + offset) ..< (startIndex + offset + 4)]
        return (bigEndian ? Array(bytes) : bytes.reversed()).reduce(0) { $0 << 8 | UInt32($1) }
    }
}
