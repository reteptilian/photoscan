import Foundation

/// One source of truth for both the capture guard and the next step shown to the user.
struct CaptureSetup {
    enum Step: Equatable {
        case archive, camera, unsupported, waitingForSettings, lock, lights, gray, flat, ready
    }
    var hasArchive = false
    var connected = false
    var supportsSettings = false
    var supportsCalibration = false
    var supportsLightMatching = false
    var hasSettings = false
    var locked = false
    var lightsMatched = false
    var hasGray = false
    var hasFlat = false
    var withoutCalibration = false

    var step: Step {
        if !hasArchive { return .archive }
        if !connected { return .camera }
        if !supportsSettings || (!withoutCalibration && (!supportsCalibration || !supportsLightMatching)) { return .unsupported }
        if !hasSettings { return .waitingForSettings }
        if withoutCalibration { return locked ? .ready : .lock }
        if !lightsMatched || !locked { return .lights }
        if !hasGray { return .gray }
        if !hasFlat { return .flat }
        return .ready
    }
    var status: String {
        switch step {
        case .archive: "Choose an archive folder"
        case .camera: "Connect a camera"
        case .unsupported: "Update the camera app to support this capture mode"
        case .waitingForSettings: "Waiting for camera settings"
        case .lock: "Lock camera settings before scanning"
        case .lights: "Next: match lights and lock the camera"
        case .gray: "Lights matched · Next: capture gray balance"
        case .flat: "Gray balance saved · Next: capture flat field"
        case .ready: withoutCalibration ? "Ready · Scanning without calibration" : "Ready · Calibration complete"
        }
    }
}
