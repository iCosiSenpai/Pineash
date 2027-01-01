//
//  CertificateServer.swift
//  Pineash
//

import Foundation
import Vapor

/// Hands this device's certificate authority to Safari, which is how iOS
/// offers to install a profile.
@MainActor
final class CertificateServer {
    static let shared = CertificateServer()

    private var running: Application?

    private init() {}

    func url(for certificate: Data) async throws -> URL {
        // Always a new server: iOS closes the sockets of a suspended app, so an
        // earlier one may no longer answer.
        stop()
        let (app, port) = try await Installer.startServer(tls: nil) { app in
            app.get("pineash.crt") { _ in
                Response(status: .ok, headers: [
                    "Content-Type": "application/x-x509-ca-cert",
                    "Content-Disposition": "attachment; filename=\"pineash.crt\"",
                ], body: .init(data: certificate))
            }
        }
        running = app
        return URL(string: "http://localhost:\(port)/pineash.crt")!
    }

    func stop() {
        guard let running else { return }
        Installer.stopServer(running)
        self.running = nil
    }
}
