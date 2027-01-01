//
//  Installer.swift
//  AppInstaller
//
//  Created by 秋星桥 on 2024/7/10.
//

import ApplePackage
import Foundation
import Vapor

/// Serves one IPA to this device over HTTPS so iOS can install it through
/// `itms-services://`. It only listens on the loopback interface.
@Observable
class Installer: Identifiable, @unchecked Sendable {
    @ObservationIgnored let id: UUID
    @ObservationIgnored let app: Application
    @ObservationIgnored let archive: AppStore.AppPackage
    @ObservationIgnored let host: String
    @ObservationIgnored let port: Int

    enum Status {
        case ready
        case sendingManifest
        case sendingPayload
        case completed(Result<Void, Error>)
    }

    @MainActor
    var status: Status = .ready

    init(
        archive: AppStore.AppPackage,
        path packagePath: URL,
        identity: LocalTLSIdentity,
        host: String,
    ) async throws {
        let id: UUID = .init()
        self.id = id
        self.archive = archive
        self.host = host

        // Vapor snapshots its routes when the server starts, so they are
        // registered first and reach the installer through a relay.
        let relay = Relay()
        (app, port) = try await Self.startServer(tls: Self.makeTLSConfiguration(identity)) { app in
            app.get("*") { req in
                guard let installer = relay.installer else { return Response(status: .badGateway) }
                return try await installer.respond(to: req, packagePath: packagePath)
            }
        }
        relay.installer = self
        logger.info("installer \(id) listening at port \(port) for host \(host)")
    }

    private final class Relay: @unchecked Sendable {
        weak var installer: Installer?
    }

    private func respond(to req: Request, packagePath: URL) async throws -> Response {
        switch req.url.path {
        case plistEndpoint.path:
            await MainActor.run { self.status = .sendingManifest }
            logger.info("sending manifest for installer id: \(id)")
            return Response(status: .ok, version: req.version, headers: [
                "Content-Type": "text/xml",
            ], body: .init(data: installManifestData))
        case displayImageSmallEndpoint.path:
            return Response(status: .ok, version: req.version, headers: [
                "Content-Type": "image/png",
            ], body: .init(data: displayImageSmallData))
        case displayImageLargeEndpoint.path:
            return Response(status: .ok, version: req.version, headers: [
                "Content-Type": "image/png",
            ], body: .init(data: displayImageLargeData))
        case payloadEndpoint.path:
            await MainActor.run { self.status = .sendingPayload }
            logger.info("starting payload transfer for installer id: \(id)")
            return try await req.fileio.asyncStreamFile(
                at: packagePath.path,
                chunkSize: 64 * 1024,
            ) { [weak self] result in
                guard let self else { return }
                await MainActor.run { self.status = .completed(result) }
                if case .success = result {
                    logger.info("payload transfer completed for installer id: \(id)")
                } else {
                    logger.error("payload transfer failed for installer id: \(id)")
                }
            }
        default:
            logger.warning("unknown request path: \(req.url.path) for installer id: \(id)")
            return Response(status: .notFound)
        }
    }

    deinit {
        destroy()
    }

    func destroy() {
        guard !app.didShutdown else { return }
        logger.info("destroying installer id: \(id)")
        Self.stopServer(app)
    }
}
