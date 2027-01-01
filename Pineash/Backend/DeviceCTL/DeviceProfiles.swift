//
//  DeviceProfiles.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// A configuration profile installed on a device.
    struct DeviceProfile: Identifiable, Hashable {
        let id: String
        let name: String
        let uuid: String
        let version: Int
        let isRemovable: Bool

        /// Certificates that came with earlier versions and were the same for
        /// everyone. Matched by name: iOS does not report the certificate.
        var isSharedAuthority: Bool {
            SharedAuthority.all.contains { $0.name == name }
        }
    }

    /// Lists and removes configuration profiles over the cable or Wi-Fi, which
    /// `devicectl` cannot do. Talks to the same service Apple Configurator uses.
    enum DeviceProfiles {
        enum Failure: LocalizedError {
            case unavailable
            case notReachable
            case rejected(String?)

            var errorDescription: String? {
                switch self {
                case .unavailable:
                    String(localized: "This Mac cannot manage the device's profiles.")
                case .notReachable:
                    String(localized: "The device did not answer. Unlock it, keep it near this Mac and try again.")
                case let .rejected(reason):
                    reason ?? String(localized: "The device refused to remove the profile. Remove it from its Settings.")
                }
            }
        }

        private static let service = "com.apple.mobile.MCInstall"

        @concurrent
        static func list(udid: String) async throws -> [DeviceProfile] {
            try MobileDevice.withService(service, udid: udid) { try profiles(in: $0.request(["RequestType": "GetProfileList"])) }
        }

        @concurrent
        static func remove(_ profile: DeviceProfile, udid: String) async throws {
            let reply = try MobileDevice.withService(service, udid: udid) {
                try $0.request(removalRequest(for: profile))
            }
            guard reply["Status"] as? String == "Acknowledged" else {
                throw Failure.rejected(rejectionReason(in: reply))
            }
        }

        static func profiles(in reply: [String: Any]) -> [DeviceProfile] {
            let metadata = reply["ProfileMetadata"] as? [String: [String: Any]] ?? [:]
            return metadata.compactMap { id, details in
                guard let name = details["PayloadDisplayName"] as? String,
                      let uuid = details["PayloadUUID"] as? String
                else { return nil }
                return DeviceProfile(
                    id: id,
                    name: name,
                    uuid: uuid,
                    version: details["PayloadVersion"] as? Int ?? 1,
                    isRemovable: details["PayloadRemovalDisallowed"] as? Bool != true,
                )
            }
            .sorted { $0.name < $1.name }
        }

        static func removalRequest(for profile: DeviceProfile) throws -> [String: Any] {
            // The identifier travels as a property list inside the request.
            let identifier = try PropertyListSerialization.data(fromPropertyList: [
                "PayloadType": "Configuration",
                "PayloadIdentifier": profile.id,
                "PayloadUUID": profile.uuid,
                "PayloadVersion": profile.version,
            ] as [String: Any], format: .xml, options: 0)
            return ["RequestType": "RemoveProfile", "ProfileIdentifier": identifier]
        }

        private static func rejectionReason(in reply: [String: Any]) -> String? {
            let chain = reply["ErrorChain"] as? [[String: Any]]
            return chain?.lazy.compactMap { $0["LocalizedDescription"] as? String }.first
        }
    }

    /// The few entry points needed from Apple's MobileDevice framework. Loaded
    /// at run time, so a macOS without them only loses this feature.
    private enum MobileDevice {
        typealias DeviceCall = @convention(c) (CFTypeRef) -> Int32
        typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
        typealias CopyIdentifier = @convention(c) (CFTypeRef) -> Unmanaged<CFString>?
        typealias StartService = @convention(c) (CFTypeRef, CFString, CFDictionary?, UnsafeMutablePointer<Unmanaged<CFTypeRef>?>) -> Int32
        typealias Send = @convention(c) (CFTypeRef, CFPropertyList, CFPropertyListFormat) -> Int32
        typealias Receive = @convention(c) (
            CFTypeRef, UnsafeMutablePointer<Unmanaged<CFPropertyList>?>, UnsafeMutablePointer<CFPropertyListFormat>?,
            UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?,
        ) -> Int32
        typealias Invalidate = @convention(c) (CFTypeRef) -> Void

        fileprivate struct Library: @unchecked Sendable {
            let createList: CreateList
            let copyIdentifier: CopyIdentifier
            let connect: DeviceCall
            let validatePairing: DeviceCall
            let startSession: DeviceCall
            let stopSession: DeviceCall
            let disconnect: DeviceCall
            let startService: StartService
            let send: Send
            let receive: Receive
            let invalidate: Invalidate

            init?() {
                guard let handle = dlopen("/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice", RTLD_NOW) else { return nil }
                func symbol<T>(_ name: String, as _: T.Type) -> T? {
                    dlsym(handle, name).map { unsafeBitCast($0, to: T.self) }
                }
                guard let createList = symbol("AMDCreateDeviceList", as: CreateList.self),
                      let copyIdentifier = symbol("AMDeviceCopyDeviceIdentifier", as: CopyIdentifier.self),
                      let connect = symbol("AMDeviceConnect", as: DeviceCall.self),
                      let validatePairing = symbol("AMDeviceValidatePairing", as: DeviceCall.self),
                      let startSession = symbol("AMDeviceStartSession", as: DeviceCall.self),
                      let stopSession = symbol("AMDeviceStopSession", as: DeviceCall.self),
                      let disconnect = symbol("AMDeviceDisconnect", as: DeviceCall.self),
                      let startService = symbol("AMDeviceSecureStartService", as: StartService.self),
                      let send = symbol("AMDServiceConnectionSendMessage", as: Send.self),
                      let receive = symbol("AMDServiceConnectionReceiveMessage", as: Receive.self),
                      let invalidate = symbol("AMDServiceConnectionInvalidate", as: Invalidate.self)
                else { return nil }
                self.createList = createList
                self.copyIdentifier = copyIdentifier
                self.connect = connect
                self.validatePairing = validatePairing
                self.startSession = startSession
                self.stopSession = stopSession
                self.disconnect = disconnect
                self.startService = startService
                self.send = send
                self.receive = receive
                self.invalidate = invalidate
            }
        }

        private static let library = Library()

        struct Connection {
            fileprivate let reference: CFTypeRef
            fileprivate let library: Library

            func request(_ message: [String: Any]) throws -> [String: Any] {
                guard library.send(reference, message as CFDictionary, .xmlFormat_v1_0) == 0 else {
                    throw DeviceProfiles.Failure.notReachable
                }
                var reply: Unmanaged<CFPropertyList>?
                guard library.receive(reference, &reply, nil, nil, nil, nil) == 0,
                      let dictionary = reply?.takeRetainedValue() as? [String: Any]
                else { throw DeviceProfiles.Failure.notReachable }
                return dictionary
            }
        }

        static func withService<T>(_ name: String, udid: String, _ body: (Connection) throws -> T) throws -> T {
            guard let library else { throw DeviceProfiles.Failure.unavailable }
            let devices = library.createList()?.takeRetainedValue() as? [CFTypeRef] ?? []
            guard let device = devices.first(where: { library.copyIdentifier($0)?.takeRetainedValue() as String? == udid }),
                  library.connect(device) == 0
            else { throw DeviceProfiles.Failure.notReachable }
            defer { _ = library.disconnect(device) }

            guard library.validatePairing(device) == 0, library.startSession(device) == 0 else {
                throw DeviceProfiles.Failure.notReachable
            }
            var service: Unmanaged<CFTypeRef>?
            let status = library.startService(device, name as CFString, nil, &service)
            _ = library.stopSession(device)
            guard status == 0, let reference = service?.takeRetainedValue() else {
                throw DeviceProfiles.Failure.notReachable
            }
            defer { library.invalidate(reference) }
            return try body(Connection(reference: reference, library: library))
        }
    }
#endif
