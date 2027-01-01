//
//  Installer+App.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import Foundation
import NIOSSL
import Vapor

extension Installer {
    private static let loopback = "127.0.0.1"
    private static let ports = 49152 ... 65000

    /// Starts a server on a free loopback port. Nothing on the local network
    /// can reach it, so no local network permission is needed either.
    static func startServer(
        tls: TLSConfiguration?,
        attempts: Int = 5,
        configure: (Application) throws -> Void,
    ) async throws -> (Application, Int) {
        var lastError: Error?
        for _ in 0 ..< attempts {
            let port = Int.random(in: ports)
            let app = try await Application.make()
            app.threadPool = .init(numberOfThreads: 1)
            app.http.server.configuration.tlsConfiguration = tls
            app.http.server.configuration.tcpNoDelay = true
            app.http.server.configuration.address = .hostname(loopback, port: port)
            app.routes.defaultMaxBodySize = "128mb"
            app.routes.caseInsensitive = false
            do {
                try configure(app)
                try await app.server.start(address: .hostname(loopback, port: port))
                return (app, port)
            } catch {
                logger.warning("local server could not use port \(port): \(error)")
                lastError = error
                try? await app.asyncShutdown()
            }
        }
        throw lastError ?? CancellationError()
    }

    static func stopServer(_ app: Application) {
        Task.detached {
            await app.server.shutdown()
            try? await app.asyncShutdown()
        }
    }
}
