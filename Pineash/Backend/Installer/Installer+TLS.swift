//
//  Installer+TLS.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import CryptoKit
import Foundation
import NIOSSL

extension Installer {
    static func makeTLSConfiguration(_ identity: LocalTLSIdentity) throws -> TLSConfiguration {
        let certificate = try NIOSSLCertificate(bytes: Array(identity.serverCertificate), format: .der)
        let pem = try P256.Signing.PrivateKey(rawRepresentation: identity.serverKey).pemRepresentation
        let key = try NIOSSLPrivateKey(bytes: Array(pem.utf8), format: .pem)
        return .makeServerConfiguration(
            certificateChain: [.certificate(certificate)],
            privateKey: .privateKey(key),
        )
    }

    /// Picks a name that reaches this device. Some routers drop DNS answers
    /// pointing at 127.0.0.1, which used to break installation silently.
    @concurrent
    static func reachableHost() async -> String {
        let host = LocalCertificateIssuer.publicHost
        if resolvesToLoopback(host) {
            return host
        }
        logger.warning("\(host) does not resolve to this device, using \(LocalCertificateIssuer.fallbackHost)")
        return LocalCertificateIssuer.fallbackHost
    }

    private static func resolvesToLoopback(_ host: String) -> Bool {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_STREAM
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &result) == 0, let result else { return false }
        defer { freeaddrinfo(result) }
        guard let address = result.pointee.ai_addr else { return false }
        return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            UInt32(bigEndian: $0.pointee.sin_addr.s_addr) == INADDR_LOOPBACK
        }
    }
}
