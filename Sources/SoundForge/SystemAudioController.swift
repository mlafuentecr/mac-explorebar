import CoreAudio
import Foundation

struct SystemAudioDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
}

@MainActor
final class SystemAudioController: ObservableObject {
    @Published private(set) var devices: [SystemAudioDevice] = []
    @Published private(set) var defaultOutputDeviceID: AudioDeviceID?
    @Published private(set) var lastError: String?

    private let systemObject = AudioObjectID(kAudioObjectSystemObject)

    init() {
        refresh()
    }

    var defaultOutputDeviceName: String {
        guard let defaultOutputDeviceID,
              let device = devices.first(where: { $0.id == defaultOutputDeviceID }) else {
            return "System Default"
        }
        return device.name
    }

    func refresh() {
        var outputDeviceID = AudioDeviceID()
        var outputSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var outputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let defaultStatus = AudioObjectGetPropertyData(
            systemObject,
            &outputAddress,
            0,
            nil,
            &outputSize,
            &outputDeviceID
        )

        if defaultStatus == noErr {
            defaultOutputDeviceID = outputDeviceID
        }

        var deviceAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            systemObject,
            &deviceAddress,
            0,
            nil,
            &dataSize
        )

        guard sizeStatus == noErr else {
            lastError = "No se pudieron enumerar los dispositivos de audio."
            return
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        guard count > 0 else {
            devices = []
            return
        }

        var ids = [AudioDeviceID](repeating: 0, count: count)
        let devicesStatus = AudioObjectGetPropertyData(
            systemObject,
            &deviceAddress,
            0,
            nil,
            &dataSize,
            &ids
        )

        guard devicesStatus == noErr else {
            lastError = "No se pudieron leer los dispositivos de audio."
            return
        }

        devices = ids.map { id in
            SystemAudioDevice(id: id, name: deviceName(for: id))
        }
    }

    func setDefaultOutputDevice(_ deviceID: AudioDeviceID) {
        var newID = deviceID
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectSetPropertyData(
            systemObject,
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &newID
        )

        if status == noErr {
            lastError = nil
            refresh()
        } else {
            lastError = "macOS no permitió cambiar el dispositivo de salida."
        }
    }

    private func deviceName(for id: AudioDeviceID) -> String {
        var name = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(id),
            &address,
            0,
            nil,
            &size,
            &name
        )

        if status == noErr {
            return name as String
        }

        return "Dispositivo \(id)"
    }
}
