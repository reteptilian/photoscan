//
//  ContentView.swift
//  PhotoScanDesk
//
//  Created by Peter Esbensen on 10/6/26.
//

import Network
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var model: DeskModel
    @State private var showRename = false
    @State private var projectName = ""
    var body: some View {
        HSplitView {
            if model.folder != nil { LibraryView(model: model) }
            workspace
        }
        .alert("Project name", isPresented: $showRename) {
            TextField("Name", text: $projectName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.renameProject(projectName) }
        }
    }
    private var workspace: some View {
        VStack(spacing: 0) {
            HStack {
                Label(model.status, systemImage: model.connected ? "link" : "wifi")
                    .help([model.cameraVersion, model.connectionPath].filter { !$0.isEmpty }.joined(separator: "\n"))
                Spacer()
                if model.connected {
                    Button("Disconnect", systemImage: "xmark.circle", action: model.disconnect)
                        .disabled(model.busy)
                } else {
                    Menu("Cameras", systemImage: "iphone") {
                        if model.cameras.isEmpty { Text("No cameras found") }
                        ForEach(model.cameras, id: \.endpoint) { camera in
                            Button(model.name(camera)) { model.connect(camera) }
                        }
                    }
                    .disabled(model.busy)
                }
                Button("Logs", systemImage: "doc.text", action: model.revealDiagnostics)
                Menu("Project", systemImage: "folder") {
                    Button("New Project…", action: model.newProject)
                    Button("Open Project…", action: model.chooseFolder)
                    Menu("Recent Projects") {
                        ForEach(model.recentProjects) { item in
                            Button(item.name) { model.openRecent(item) }
                        }
                    }
                    Divider()
                    Button("Rename Project…") { projectName = model.project.name; showRename = true }
                        .disabled(model.folder == nil)
                    Button("Show Project Folder in Finder") {
                        if let folder = model.folder { NSWorkspace.shared.open(folder) }
                    }.disabled(model.folder == nil)
                }
                .disabled(model.busy || model.choosingProject || model.cropReview != nil || model.chartReference != nil || model.lightMatcher != nil || model.showMetadata || model.showExport)
                Button("Setup", systemImage: "checklist") { model.showCaptureSetup.toggle() }
                    .disabled(model.busy)
                Button("Capture", systemImage: "camera", action: model.requestCapture)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy || model.lightMatcher != nil || model.chartReference != nil || model.cropReview != nil)
                    .keyboardShortcut(.space, modifiers: [])
            }
            .padding()
            Divider()
            HStack {
                Text(model.setupStatus).font(.callout).foregroundStyle(model.scanWithoutCalibration ? .orange : .secondary)
                Spacer()
                Button("Review Prints", systemImage: "crop", action: model.detectPrint)
                    .disabled(model.busy || model.assetURL == nil || model.selectedIDs.count != 1)
                Picker("Preview", selection: $model.previewMode) {
                    ForEach(ScanPreview.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).frame(width: 200).disabled(model.preview == nil)
            }.padding(.horizontal).padding(.vertical, 10)
            DisclosureGroup("Camera & Calibration Details") {
                HStack {
                    Button(model.settings?.locked == true ? "Unlock Settings" : "Lock Settings") {
                        model.setLocked(model.settings?.locked != true)
                    }.disabled(!model.connected || !model.supportsSettings || model.busy || model.settings == nil)
                    Button("Repeat Light Matching", action: model.startLightMatching)
                        .disabled(!model.connected || !model.supportsLightMatching || model.busy)
                    Button("Clear Gray Balance", action: model.clearGrayBalance)
                        .disabled(model.grayBalance == nil || model.busy)
                    Button("Clear Flat Field", action: model.clearFlatField)
                        .disabled(model.flatField == nil || model.busy)
                    Spacer()
                }
                if let settings = model.settings {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) { settingsReadout(settings) }
                        VStack(alignment: .leading, spacing: 6) { settingsReadout(settings) }
                    }.font(.caption).monospacedDigit()
                }
            }.padding(.horizontal).padding(.bottom, 8)
            Divider()
            HStack {
                Button("Skip Crop Review", action: model.skipCrop)
                    .disabled(model.busy || model.assetURL == nil || model.latestURL != nil || model.selectedIDs.count != 1)
                Button("Edit Metadata") { model.showMetadata = true }
                    .disabled(model.busy || !model.editableSelection)
                    .keyboardShortcut("i", modifiers: .command)
                Button("Rotate Right", action: model.rotate)
                    .disabled(model.busy || !model.editableSelection)
                    .keyboardShortcut("]", modifiers: .command)
                Menu("Export") {
                    Button("Export Selected…") { model.beginExport(all: false) }.disabled(!model.selectedEntries.contains { !$0.pending })
                    Button("Export Project…") { model.beginExport(all: true) }
                        .disabled(!model.library.contains { !$0.pending })
                }.disabled(model.busy || model.folder == nil)
                Spacer()
                Button("Reveal Source", action: model.revealSource).disabled(model.assetURL == nil)
            }.padding(.horizontal).padding(.vertical, 8)
            Divider()
            ZStack {
                Color(nsColor: .textBackgroundColor)
                if model.showCaptureSetup {
                    ScrollView { CaptureSetupView(model: model) }
                } else if model.folder == nil {
                    VStack(spacing: 12) {
                        Image(systemName: "folder.badge.plus").font(.system(size: 48)).foregroundStyle(.secondary)
                        Text("Open a Project to Get Started").font(.title2)
                        Text("A project keeps your original captures and edits together.\nOpen an archive folder or create a project for your old prints.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        Button("New Project…", action: model.newProject).disabled(model.choosingProject)
                        Button("Open Project…", action: model.chooseFolder).disabled(model.choosingProject)
                            .buttonStyle(.borderedProminent)
                    }.padding(20)
                } else if let preview = model.displayedPreview {
                    Image(nsImage: preview).resizable().scaledToFit().padding(20)
                } else {
                    VStack {
                        Image(systemName: "photo").font(.system(size: 64)).foregroundStyle(.tertiary)
                        if model.assetURL != nil { Text("Needs crop review — choose Review Prints to continue").foregroundStyle(.secondary) }
                        else { Text("Select a scan to review, or press Capture.").foregroundStyle(.secondary) }
                    }
                }
                if model.busy { ProgressView().padding().background(.regularMaterial) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Text(model.folder?.path ?? "No archive folder selected").lineLimit(1).truncationMode(.middle)
                Spacer()
                Text(model.displayedDimensions)
                Text("\(model.count) saved")
                Button("Show in Finder", systemImage: "folder", action: model.reveal)
                    .disabled(model.latestURL == nil)
            }
            .font(.callout).padding()
            if let error = model.error {
                Text(error).foregroundStyle(.red).textSelection(.enabled).padding([.horizontal, .bottom])
            }
        }
        .frame(minWidth: 720, minHeight: 520)
        .task {
            model.start()
            // Present the initial picker after the window's first update.
            await Task.yield()
            model.prepareArchiveFolder()
        }
        .sheet(item: $model.lightMatcher) { matcher in
            LightMatchView(matcher: matcher, model: model)
        }
        .sheet(item: $model.chartReference) { chart in
            GrayChartView(chart: chart, model: model)
        }
        .sheet(isPresented: $model.showMetadata) { MetadataEditor(model: model) }
        .sheet(isPresented: $model.showExport) { ExportOptionsView(model: model) }
        .sheet(item: $model.cropReview) { review in
            CropReviewView(review: review, model: model)
        }
    }
    @ViewBuilder
    private func settingsReadout(_ settings: CameraSettings) -> some View {
        Text("ISO \(settings.iso, specifier: "%.0f")")
        Text("Shutter \(settings.exposureSeconds, specifier: "%.4f") s")
        Text("Focus \(settings.focusPosition, specifier: "%.3f")")
        Text("WB \(settings.whiteBalanceTemperature, specifier: "%.0f") K / \(settings.whiteBalanceTint, specifier: "%.1f")")
        Text("Max \(settings.width) x \(settings.height)")
    }
}

#Preview {
    ContentView(model: DeskModel())
}
