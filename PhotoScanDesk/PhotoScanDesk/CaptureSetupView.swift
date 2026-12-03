import SwiftUI
import Network

struct CaptureSetupView: View {
    @ObservedObject var model: DeskModel
    private var setup: CaptureSetup { model.captureSetup }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Prepare to Scan").font(.title2.bold())
                Spacer()
                Button("Close") { model.showCaptureSetup = false }.disabled(model.busy)
            }
            Toggle("Scan without Calibration", isOn: $model.scanWithoutCalibration)
                .disabled(model.busy || model.lightMatcher != nil || model.chartReference != nil)
            Text(model.scanWithoutCalibration
                ? "For quick testing. Camera settings must still be locked; scans will use no calibration corrections. This choice resets when you quit the app."
                : "Each session requires light matching, gray balance, and a flat-field reference. Keep the camera, lights, polarizers, and print height fixed after calibration.")
                .font(.callout).foregroundStyle(.secondary)
            if !model.scanWithoutCalibration {
                HStack(spacing: 20) {
                    milestone("Lights matched", done: setup.lightsMatched)
                    milestone("Gray balance", done: setup.hasGray)
                    milestone("Flat field", done: setup.hasFlat)
                }.font(.callout)
                if setup.step != .ready, let notice = model.calibrationNotice {
                    Text(notice).font(.callout).foregroundStyle(.secondary)
                }
            }
            Text(setup.status).font(.headline)
            stepContent
        }
        .padding().frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.3))
    }

    private func milestone(_ title: String, done: Bool) -> some View {
        Label(title, systemImage: done ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(done ? .green : .secondary)
    }

    @ViewBuilder private var stepContent: some View {
        switch setup.step {
        case .archive:
            Text("Choose where to save original captures, calibration references, and finished scans.")
            Button("Choose Archive Folder…", action: model.chooseFolder).disabled(model.busy)
        case .camera:
            Text("Open PhotoScanCamera on your phone and keep both devices on the same network.")
            Menu("Connect Camera") {
                if model.cameras.isEmpty { Text("Searching for cameras…") }
                ForEach(model.cameras, id: \.endpoint) { camera in
                    Button(model.name(camera)) { model.connect(camera) }
                }
            }.disabled(model.busy)
        case .unsupported:
            Text("This camera does not support the settings and calibration needed for this mode. Update PhotoScanCamera, then reconnect.")
        case .waitingForSettings:
            Text("Keep the camera app open. If settings do not arrive, disconnect and reconnect the camera.")
        case .lock:
            Text("Place a photo at the scanning position so the camera can settle focus and exposure, then lock its settings.")
            Button("Lock Camera Settings") { model.setLocked(true) }.disabled(model.busy)
        case .lights:
            Text("Place a matte gray card at the print position. The guide helps you adjust the polarizer, match both lights, and establish locked camera settings.")
            Button("Match Lights", action: model.startLightMatching).disabled(model.busy)
        case .gray:
            Text("With both lights on, place the DKC-Pro gray chart at the print position. Capture it, choose the 12% or 18% target, then drag a rectangle inside that neutral patch to save gray balance.")
            Button("Capture Gray Chart", action: model.captureGrayChart).disabled(!model.canCalibrate)
        case .flat:
            Text("Replace the chart with a uniform, flat, matte neutral reference at the same height, covering the entire camera view. Keep the final lighting and locked camera setup unchanged. Avoid glare, shadows, and clipped highlights.")
            Button("Capture Flat Field", action: model.captureFlatField).disabled(!model.canCalibrate)
        case .ready:
            Text("Remove the calibration reference and place your photos in the capture area. Keep the camera and lighting setup unchanged.")
            Button("Capture Photo", systemImage: "camera", action: model.capture)
                .buttonStyle(.borderedProminent).disabled(!model.canCapture)
        }
    }
}
