//
//  DeviceCertificates.swift
//  Pineash
//

#if os(macOS)
    import Foundation

    /// Finds the certificate of earlier versions on a connected device and
    /// removes it from here, so the user does not have to look for it.
    @Observable
    @MainActor
    final class DeviceCertificates {
        static let this = DeviceCertificates()

        private(set) var outdated = [DeviceCTL.Device.ID: [DeviceProfile]]()
        private(set) var removing = Set<DeviceProfile.ID>()
        /// Devices whose old certificates were removed in this session.
        private(set) var cleaned = Set<DeviceCTL.Device.ID>()
        private(set) var errorMessage: String?

        private init() {}

        func check(_ device: DeviceCTL.Device) async {
            do {
                outdated[device.id] = try await DeviceProfiles.list(udid: device.udid).filter { $0.isSharedAuthority && $0.isRemovable }
            } catch {
                // Not worth interrupting the user: this is only a cleanup.
                logger.info("could not read the device's profiles: \(error.localizedDescription)")
            }
        }

        func remove(_ profile: DeviceProfile, from device: DeviceCTL.Device) async {
            guard removing.insert(profile.id).inserted else { return }
            defer { removing.remove(profile.id) }
            errorMessage = nil
            do {
                try await DeviceProfiles.remove(profile, udid: device.udid)
                logger.info("removed an outdated certificate from a device")
                await check(device)
                if outdated[device.id]?.isEmpty != false {
                    cleaned.insert(device.id)
                }
            } catch {
                logger.warning("could not remove a profile: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
            }
        }
    }
#endif
