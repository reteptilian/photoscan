import AppKit
import Combine
import ImageIO
import CoreImage
import Network
import UniformTypeIdentifiers

struct ChartReference: Identifiable {
    let info: CaptureInfo
    let data: Data
    let preview: CGImage
    var id: UUID { info.request.assetID }
}
enum ScanPreview: String, CaseIterable { case finished = "Finished", original = "Source" }
struct CropReview: Identifiable {
    let id = UUID()
    let assetURL: URL
    let candidates: [PrintBoundary]
    let preview: CGImage
    let isRevision: Bool
}

@MainActor
final class DeskModel: ObservableObject {
    @Published var cameras: [NWBrowser.Result] = []
    @Published var status = "Searching for cameras"
    @Published var connected = false
    @Published var supportsLightMatching = false
    @Published var lightMatcher: LightMatchController?
    @Published var showCaptureSetup = false
    // Deliberately not persisted: every launch defaults to calibrated scanning.
    @Published var scanWithoutCalibration = false
    @Published var calibrationNotice: String?
    private var matchedSettings: CameraSettings?
    private var settingsCompletion: ((Result<CameraSettings, Error>) -> Void)?
    var captureSetup: CaptureSetup {
        CaptureSetup(hasArchive: folder != nil, connected: connected, supportsSettings: supportsSettings,
            supportsCalibration: supportsCalibration, supportsLightMatching: supportsLightMatching,
            hasSettings: settings != nil, locked: settings?.locked == true,
            lightsMatched: matchedSettings != nil, hasGray: grayBalance != nil, hasFlat: flatField != nil,
            withoutCalibration: scanWithoutCalibration)
    }
    var canCalibrate: Bool {
        connected && supportsCalibration && !busy && folder != nil && settings?.locked == true
            && lightMatcher == nil && matchedSettings != nil
    }
    var canCapture: Bool {
        captureSetup.step == .ready && !busy && lightMatcher == nil && chartReference == nil && cropReview == nil
    }
    var setupStatus: String {
        if lightMatcher != nil { return "Light matching in progress" }
        return captureSetup.status
    }
    func requestCapture() {
        guard !busy, cropReview == nil, chartReference == nil, lightMatcher == nil else { return }
        if canCapture { capture() } else { showCaptureSetup = true }
    }
    @Published var supportsSettings = false
    @Published var supportsCalibration = false
    @Published var cameraVersion = ""
    @Published var connectionPath = ""
    private var capturePhase = ""
    @Published var busy = false
    @Published private(set) var folder: URL?
    private let archiveSelection: ArchiveFolderSelection
    private var preparedArchive = false
    private var archiveRestoreFailed = false
    @Published var choosingProject = false
    @Published var project = ScanProject(name: "PhotoScan")
    @Published var library: [LibraryEntry] = []
    @Published var libraryProblems: [String] = []
    @Published var libraryLoading = false
    @Published var selectedIDs: Set<UUID> = []
    @Published var searchText = ""
    @Published var libraryFilter: LibraryFilter = .all
    @Published var librarySort: LibrarySort = .capture
    @Published var sessionFilter: UUID?
    @Published var recentProjects: [ArchiveFolderSelection.Recent] = []
    @Published var showExport = false
    @Published var exportWholeProject = false
    private var activeSession = CaptureSessionRecord(id: UUID(), startedAt: Date())
    private var libraryGeneration = 0
    @Published var preview: NSImage?
    @Published var latestURL: URL?
    @Published var dimensions = ""
    @Published var count = 0
    @Published var extractedAssets: [URL] = []
    @Published var error: String? = nil {
        didSet { if let error { ScanDiagnostics.shared.record("Desk error: " + error) } }
    }
    @Published var settings: CameraSettings?
    @Published var flatField: FlatFieldProfile?
    @Published var previewMode: ScanPreview = .finished
    @Published var finishedPreview: NSImage?
    @Published var cropReview: CropReview?
    @Published var assetURL: URL?
    @Published var document = DocumentMetadata()
    @Published var showMetadata = false
    @Published var finishedDimensions = ""
    var displayedPreview: NSImage? { previewMode == .original ? preview : finishedPreview }
    var displayedDimensions: String { previewMode == .original ? dimensions : finishedDimensions }
    @Published var grayBalance: GrayBalanceProfile?
    @Published var chartReference: ChartReference?
    private var referenceCapture = false
    private var chartCapture = false
    private var processing = false
    private var browser: NWBrowser?
    private var peer: ScanConnection?
    private var pending: CaptureRequest?
    private var pendingCommand: UUID?
    private var timeout: Task<Void, Never>?

    init(archiveSelection: ArchiveFolderSelection = ArchiveFolderSelection()) {
        self.archiveSelection = archiveSelection
    }

    func start() {
        ScanDiagnostics.shared.record("Desk launch: " + ScanHello.current(.desk).summary)
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: ScanWire.service, domain: nil), using: ScanWire.parameters())
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated {
                self?.cameras = results.sorted { String(describing: $0.endpoint) < String(describing: $1.endpoint) }
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed(let error), .waiting(let error): self?.error = error.localizedDescription
                default: break
                }
            }
        }
        self.browser = browser
        browser.start(queue: .main)
    }
    func connect(_ camera: NWBrowser.Result) {
        guard !busy else { return }
        disconnect()
        error = nil; status = "Connecting to camera"
        let peer = ScanConnection(NWConnection(to: camera.endpoint, using: ScanWire.parameters()), app: .desk)
        self.peer = peer
        peer.onPath = { [weak self] path in self?.connectionPath = path }
        peer.onReceiveProgress = { [weak self] received, total in
            guard let self, self.pending != nil else { return }
            self.capturePhase = "Receiving image: \(received * 100 / total)%"
            self.status = self.capturePhase
        }
        peer.onTransportReady = { [weak self] in self?.status = "Checking camera compatibility" }
        peer.onReady = { [weak self, weak peer] in
            self?.supportsLightMatching = peer?.supports(ScanCapability.lightMatching) == true
            self?.supportsSettings = peer?.supports(ScanCapability.settings) == true
            self?.supportsCalibration = peer?.supports(ScanCapability.settings) == true
                && peer?.supports(ScanCapability.captureSettings) == true
            self?.cameraVersion = peer?.session.remote?.summary ?? ""
            self?.status = "Waiting for camera readiness"
            self?.timeout = Task { [weak self, weak peer] in
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, self?.connected == false else { return }
                peer?.close("Camera readiness timed out. Keep the phone app open and reconnect.")
            }
        }
        peer.onClose = { [weak self] reason in
            self?.lightMatcher?.invalidate("Camera disconnected. Reconnect and restart light matching.")
            self?.calibrationNotice = "Camera disconnected. Reconnect and repeat light matching, gray balance, and flat field."
            self?.matchedSettings = nil; self?.supportsLightMatching = false
            let completion = self?.settingsCompletion; self?.settingsCompletion = nil
            completion?(.failure(ScanCompatibilityError(reason: reason)))
            self?.connected = false; self?.peer = nil
            self?.settings = nil
            self?.supportsSettings = false; self?.supportsCalibration = false; self?.cameraVersion = ""
            self?.flatField = nil
            self?.grayBalance = nil; self?.chartReference = nil
            self?.finish(); self?.connectionPath = ""; self?.status = "Disconnected"; self?.error = reason
        }
        peer.onMessage = { [weak self] message, image in
            guard let self else { return }
            if message.kind == "diagnostic", self.peer?.supports(ScanCapability.diagnostics) == true,
               let text = message.text, text.utf8.count <= 64 * 1024 {
                for line in text.split(separator: "\n") { ScanDiagnostics.shared.record("Phone relay: " + line) }
                return
            }
            guard self.connected || message.kind == "ready" else { return }
            switch message.kind {
            case "ready":
                self.timeout?.cancel(); self.timeout = nil
                self.connected = true; self.status = "Camera ready"
            case "lightPreview":
                self.lightMatcher?.receive(message, data: image)
            case "settings":
                self.settings = message.settings
                self.lightMatcher?.observe(message.settings)
                if let matched = self.matchedSettings,
                   message.settings.map({ matched.matchesLocked($0) }) != true {
                    self.calibrationNotice = "Camera settings changed. Repeat light matching, gray balance, and flat field."
                    self.matchedSettings = nil; self.flatField = nil; self.grayBalance = nil; self.chartReference = nil
                }
                self.invalidateIncompatibleProfiles()
                if message.settings?.locked != true { self.flatField = nil; self.grayBalance = nil; self.chartReference = nil }
                if let commandID = message.commandID, commandID == self.pendingCommand {
                    let completion = self.settingsCompletion; self.settingsCompletion = nil
                    self.finish(); self.status = message.settings?.locked == true ? "Settings locked" : "Automatic settings"
                    if let settings = message.settings { completion?(.success(settings)) }
                    else { completion?(.failure(ScanCompatibilityError(reason: "Missing camera settings."))) }
                }
            case "error":
                let captureError = message.request != nil && message.request == self.pending
                let settingsError = message.commandID != nil && message.commandID == self.pendingCommand
                guard captureError || settingsError else { return }
                let completion = settingsError ? self.settingsCompletion : nil
                if settingsError { self.settingsCompletion = nil }
                self.error = message.text; self.finish(); self.status = "Camera ready"
                completion?(.failure(ScanCompatibilityError(reason: message.text ?? "Camera command failed.")))
            case "captureProgress":
                guard message.request == self.pending, let stage = message.text else { return }
                self.capturePhase = stage; self.status = stage
            case "photo":
                guard let info = message.capture, info.request == self.pending else { return }
                self.save(info, image: image)
            default: break
            }
        }
        peer.start()
    }
    func disconnect() {
        peer?.close()
        peer = nil; connected = false; finish()
        calibrationNotice = "New camera connection requires light matching, gray balance, and flat field."
        matchedSettings = nil; supportsLightMatching = false
        lightMatcher?.invalidate("Camera disconnected. Reconnect and restart light matching.")
        settings = nil
        supportsSettings = false; supportsCalibration = false; cameraVersion = ""; connectionPath = ""
        flatField = nil
        grayBalance = nil; chartReference = nil
    }
    func setLocked(_ locked: Bool) {
        guard connected, supportsSettings, !busy, settings != nil else { return }
        if !locked {
            matchedSettings = nil; flatField = nil; grayBalance = nil; chartReference = nil
            calibrationNotice = "Camera unlocked. Repeat light matching, gray balance, and flat field."
        }
        issueSettingsCommand(locked ? "lockSettings" : "unlockSettings") { [weak self] result in
            if case .failure(let error) = result { self?.error = error.localizedDescription }
        }
    }
    private func issueSettingsCommand(_ kind: String, completion: @escaping (Result<CameraSettings, Error>) -> Void) {
        guard connected, supportsSettings, !busy else {
            completion(.failure(ScanCompatibilityError(reason: "Camera is unavailable or busy."))); return
        }
        settingsCompletion = completion
        let commandID = UUID()
        pendingCommand = commandID; busy = true; error = nil
        status = "Configuring camera settings"
        peer?.send(ScanMessage(kind: kind, commandID: commandID))
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self, self.pendingCommand == commandID else { return }
            self.peer?.close("Settings command timed out. Reconnect and try again.")
        }
    }
    func startLightMatching() {
        guard connected, supportsLightMatching, !busy, lightMatcher == nil else { return }
        showCaptureSetup = true
        matchedSettings = nil; calibrationNotice = nil
        flatField = nil; grayBalance = nil; chartReference = nil; error = nil
        let matcher = LightMatchController(send: { [weak self] message in self?.peer?.send(message) },
            command: { [weak self] kind, completion in
                guard let self else { return }
                self.issueSettingsCommand(kind, completion: completion)
            })
        matcher.onFinalized = { [weak self] settings in self?.matchedSettings = settings }
        lightMatcher = matcher
    }
    func closeLightMatching() {
        guard !busy, lightMatcher?.adjusting != true else { return }
        if lightMatcher?.cameraReady != true { matchedSettings = nil }
        lightMatcher?.stop(); lightMatcher = nil
    }
    private func invalidateIncompatibleProfiles() {
        guard let settings else { flatField = nil; grayBalance = nil; chartReference = nil; return }
        if let reference = flatField?.reference.settings, !reference.matchesLocked(settings) { flatField = nil }
        if let reference = grayBalance?.reference.settings, !reference.matchesLocked(settings) { grayBalance = nil }
        if let reference = chartReference?.info.settings, !reference.matchesLocked(settings) { chartReference = nil }
    }
    func prepareArchiveFolder() {
        guard !preparedArchive else { return }
        preparedArchive = true
        do {
            folder = try archiveSelection.restore()
        } catch {
            archiveRestoreFailed = true
            self.error = "The saved archive folder is unavailable. Reconnect its drive or choose another folder. " + error.localizedDescription
        }
        recentProjects = archiveSelection.recent
        if folder == nil { chooseFolder() } else { refreshLibrary() }
    }
    func chooseFolder() {
        guard !busy, !choosingProject, cropReview == nil, chartReference == nil, lightMatcher == nil else { return }
        choosingProject = true
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.canCreateDirectories = true; panel.allowsMultipleSelection = false
        panel.title = "Open PhotoScan Project"
        panel.message = archiveRestoreFailed
            ? "Reconnect the project's drive or choose another project folder."
            : "Choose an existing archive or an empty folder. Each project keeps its original captures and finished scans together."
        panel.prompt = "Open Project"
        panel.directoryURL = folder
        ScanDiagnostics.shared.record("Project chooser opening")
        panel.begin { [weak self] response in
            self?.choosingProject = false
            ScanDiagnostics.shared.record("Project chooser completed: \(response == .OK ? "selected" : "cancelled")")
            guard response == .OK, let url = panel.url else { return }
            self?.openProject(url)
        }
    }
    func newProject() {
        guard !busy, !choosingProject, cropReview == nil, chartReference == nil, lightMatcher == nil else { return }
        choosingProject = true
        let panel = NSSavePanel()
        panel.title = "New PhotoScan Project"; panel.prompt = "Create Project"
        panel.nameFieldStringValue = "My old prints"
        panel.message = "Choose a name and location for a new project folder."
        panel.begin { [weak self] response in
            self?.choosingProject = false
            guard response == .OK, let url = panel.url else { return }
            do {
                // Never replace or adopt an existing directory through New Project.
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
                self?.openProject(url)
            } catch { self?.error = error.localizedDescription }
        }
    }
    private func openProject(_ url: URL) {
        ScanDiagnostics.shared.record("Project folder validation starting")
        defer { ScanDiagnostics.shared.record("Project folder validation completed") }
        do {
            try archiveSelection.select(url)
            adoptProject(url)
        } catch { self.error = "Could not open project. " + error.localizedDescription }
    }
    func openRecent(_ item: ArchiveFolderSelection.Recent) {
        guard !busy, !choosingProject, cropReview == nil, chartReference == nil, lightMatcher == nil else { return }
        do { adoptProject(try archiveSelection.selectRecent(item)) }
        catch { self.error = "Project unavailable. Reconnect its drive or use Open Project. " + error.localizedDescription }
    }
    private func adoptProject(_ url: URL) {
        archiveRestoreFailed = false
        if folder?.resolvingSymlinksInPath().standardizedFileURL != url.resolvingSymlinksInPath().standardizedFileURL {
            flatField = nil; grayBalance = nil; chartReference = nil
            calibrationNotice = "Project changed. Capture new gray-balance and flat-field references."
            activeSession = CaptureSessionRecord(id: UUID(), startedAt: Date())
            clearSelectedAsset(); selectedIDs = []; library = []; sessionFilter = nil
            searchText = ""; libraryFilter = .all
        }
        folder = url; error = nil; recentProjects = archiveSelection.recent
        refreshLibrary()
    }
    func capture() {
        guard canCapture else { return }
        showCaptureSetup = false
        beginCapture(reference: false)
    }
    func captureFlatField() {
        guard canCalibrate else { return }
        beginCapture(reference: true)
    }
    func captureGrayChart() {
        guard canCalibrate else { return }
        beginCapture(reference: false, chart: true)
    }
    private func beginCapture(reference: Bool, chart: Bool = false) {
        guard connected, !busy, cropReview == nil, lightMatcher == nil, folder != nil, settings?.locked == true else { return }
        if !scanWithoutCalibration && matchedSettings == nil { error = "Complete Match Lights before capturing calibration references."; return }
        referenceCapture = reference
        chartCapture = chart
        let request = CaptureRequest(assetID: UUID(), side: .front)
        pending = request; busy = true; error = nil
        status = reference ? "Capturing flat field" : (chart ? "Capturing DKC-Pro chart" : "Capturing and receiving")
        capturePhase = peer?.supports(ScanCapability.captureProgress) == true
            ? "Waiting for the phone to acknowledge Capture" : "Waiting for captured image (phone has no progress reporting)"
        status = capturePhase
        peer?.send(ScanMessage(kind: "capture", request: request, settings: settings))
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.pending == request else { return }
            self.peer?.close("Capture timed out after 60 seconds. Last stage: \(self.capturePhase). Reconnect and try again.")
        }
    }
    private func finish() {
        timeout?.cancel(); timeout = nil; pending = nil; pendingCommand = nil; busy = processing
    }
    private func save(_ info: CaptureInfo, image: Data) {
        guard let folder else { return }
        guard let captured = info.settings, let current = settings, current.matchesLocked(captured) else {
            finish(); error = "Camera settings changed during capture. Check calibration and try again."; return
        }
        let reference = referenceCapture
        let chart = chartCapture
        let profile = !scanWithoutCalibration && !reference && !chart ? flatField : nil
        let session = activeSession
        let balance = !scanWithoutCalibration && !reference && !chart ? grayBalance : nil
        processing = true; finish()
        status = reference ? "Building flat field" : "Saving and processing"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<(URL?, FlatFieldProfile?, CGImage?), Error> in
                do {
                    if reference {
                        return .success((nil, try ScanArchive.saveReference(info, data: image, folder: folder), nil))
                    }
                    if chart { return .success((nil, nil, try GrayChartPreview.make(image))) }
                    try ProjectLibrary.beginSession(folder, session: session)
                    let url = try ScanArchive.save(info, data: image, folder: folder, profile: profile, grayBalance: balance, sessionID: session.id)
                    return .success((url, nil, try? GrayChartPreview.make(image)))
                } catch { return .failure(error) }
            }.value
            processing = false; finish()
            switch result {
            case .success(let (url, calibration, chartPreview)):
                if let calibration {
                    if connected, let current = settings, calibration.reference.settings?.matchesLocked(current) == true { flatField = calibration }
                    status = "Flat field saved"
                } else if chart, let chartPreview {
                    if connected, let current = settings, info.settings?.matchesLocked(current) == true { chartReference = ChartReference(info: info, data: image, preview: chartPreview) }
                    status = "Select the neutral gray patch"
                } else if let url {
                    assetURL = url; latestURL = nil; finishedPreview = nil; finishedDimensions = ""
                    document = DocumentMetadata(); previewMode = .finished
                    extractedAssets = []
                    preview = chartPreview.map { NSImage(cgImage: $0, size: .zero) }; dimensions = "\(info.width) x \(info.height)"
                    status = "Source saved; crop review pending"
                    libraryFilter = .all; searchText = ""; sessionFilter = nil
                    selectedIDs = [info.request.assetID]; refreshLibrary()
                    detectPrint()
                }
            case .failure(let failure):
                error = failure.localizedDescription; status = "Save failed"
            }
        }
    }
    func clearFlatField() {
        flatField = nil
    }
    func clearGrayBalance() { grayBalance = nil }
    func detectPrint() {
        guard !busy, let assetURL else { return }
        ScanDiagnostics.shared.record("Review asset: " + assetURL.lastPathComponent)
        busy = true; processing = true; error = nil; status = "Detecting prints"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<([PrintBoundary], CGImage, Bool), Error> in
                do {
                    let manifest = try ScanArchive.read(assetURL)
                    let preview = try ScanArchive.previewImage(manifest, asset: assetURL)
                    let candidates = (try? PrintCrop.detect(CoreImage.CIImage(cgImage: preview))) ?? []
                    return .success((manifest.finished != nil ? [manifest.recipe.crop ?? .manual] : candidates, preview, manifest.finished != nil))
                } catch { return .failure(error) }
            }.value
            processing = false; finish()
            switch result {
            case .success(let (candidates, preview, revision)):
                cropReview = CropReview(assetURL: assetURL, candidates: candidates, preview: preview, isRevision: revision)
                status = candidates.isEmpty ? "No boundary detected; manual crop available" : "Review print boundaries"
            case .failure(let failure): error = failure.localizedDescription; status = "Review pending; detection failed"
            }
        }
    }
    func selectExtracted(_ url: URL) {
        guard !busy, let id = UUID(uuidString: url.lastPathComponent) else { return }
        selectedIDs = [id]
        loadAsset(url)
    }
    func extractPrints(_ boundaries: [PrintBoundary]) {
        guard !busy, let review = cropReview, !review.isRevision else { return }
        busy = true; processing = true; error = nil; status = "Extracting prints"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<[URL], Error> in
                Result { try ScanArchive.extract(frame: review.assetURL, boundaries: boundaries) }
            }.value
            processing = false; finish()
            switch result {
            case .success(let assets):
                extractedAssets = assets; count += assets.count
                if let first = assets.first { selectExtracted(first) }
                cropReview = nil; refreshLibrary(); status = "\(assets.count) prints saved"
            case .failure(let failure):
                error = failure.localizedDescription; status = "Extraction failed; source preserved"
            }
        }
    }
    func saveCrop(_ boundary: PrintBoundary) { publish(crop: boundary, review: true) }
    func skipCrop() { publish(crop: nil, review: true) }
    func saveMetadata(_ draft: DocumentMetadata) { publish(metadata: draft) }
    func rotate() {
        if selectedIDs.count > 1 { editSelected(rotation: true); return }
        guard let assetURL, let manifest = try? ScanArchive.read(assetURL) else { return }
        publish(turns: manifest.recipe.quarterTurns + 1)
    }
    private func publish(crop: PrintBoundary? = nil, review: Bool = false, metadata: DocumentMetadata? = nil, turns: Int? = nil) {
        guard !busy, let assetURL else { return }
        busy = true; processing = true; error = nil; status = "Rendering finished scan"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                do {
                    var recipe = try ScanArchive.read(assetURL).recipe
                    if review { recipe.crop = crop; recipe.cropReviewed = true }
                    if let turns { recipe.quarterTurns = turns }
                    return .success(try ScanArchive.regenerate(asset: assetURL, document: metadata, recipe: recipe))
                } catch { return .failure(error) }
            }.value
            processing = false; finish()
            switch result {
            case .success(let url):
                if latestURL == nil { count += 1 }
                latestURL = url; previewMode = .finished
                if let manifest = try? ScanArchive.read(assetURL), let final = manifest.finished {
                    document = manifest.document; finishedDimensions = "\(final.width) x \(final.height)"
                }
                cropReview = nil; showMetadata = false; refreshLibrary(); status = "Finished scan saved"
                loadAsset(assetURL)
            case .failure(let failure): error = failure.localizedDescription; status = latestURL == nil ? "Source saved; finish pending" : "Previous finished revision preserved"
            }
        }
    }
    func calibrateGray(target: DKCGrayTarget, selection: CGRect) {
        guard !busy, let chart = chartReference, let folder, settings?.locked == true else { return }
        busy = true; processing = true; error = nil; status = "Calibrating gray balance"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<GrayBalanceProfile, Error> in
                do { return .success(try ScanArchive.saveGrayReference(chart.info, data: chart.data, folder: folder, target: target, selection: selection)) }
                catch { return .failure(error) }
            }.value
            processing = false; finish()
            switch result {
            case .success(let profile):
                if connected, let current = settings, profile.reference.settings?.matchesLocked(current) == true { grayBalance = profile }
                chartReference = nil; status = "Gray balance saved"
            case .failure(let failure): error = failure.localizedDescription; status = "Calibration failed"
            }
        }
    }
    func revealDiagnostics() {
        ScanDiagnostics.shared.record("Diagnostics revealed")
        NSWorkspace.shared.activateFileViewerSelecting([ScanDiagnostics.shared.url])
    }
    func reveal() {
        if let latestURL { NSWorkspace.shared.activateFileViewerSelecting([latestURL]) }
    }
    func revealSource() {
        guard let assetURL, let manifest = try? ScanArchive.read(assetURL) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([ScanArchive.sourceURL(manifest, asset: assetURL)])
    }
    func name(_ camera: NWBrowser.Result) -> String {
        if case .service(let name, _, _, _) = camera.endpoint { return name }
        return String(describing: camera.endpoint)
    }
}

extension DeskModel {
    var selectedEntries: [LibraryEntry] { library.filter { selectedIDs.contains($0.id) }.sorted { $0.manifest.index < $1.manifest.index } }
    var editableSelection: Bool { !selectedEntries.isEmpty && selectedEntries.allSatisfy { !$0.pending } }
    var visibleEntries: [LibraryEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return library.filter { entry in
            let doc = entry.manifest.document
            let matchesQuery = query.isEmpty || ([entry.title, doc.notes, doc.date, String(entry.manifest.index)] + doc.labels + doc.people)
                .joined(separator: " ").localizedCaseInsensitiveContains(query)
            let matchesFilter: Bool
            switch libraryFilter {
            case .all: matchesFilter = true
            case .review: matchesFilter = entry.pending
            case .undated: matchesFilter = doc.date.isEmpty
            case .export: matchesFilter = entry.needsExport
            }
            return matchesQuery && matchesFilter && (sessionFilter == nil || entry.manifest.sessionID == sessionFilter)
        }.sorted { a, b in
            switch librarySort {
            case .capture:
                if a.manifest.capture.capturedAt != b.manifest.capture.capturedAt { return a.manifest.capture.capturedAt > b.manifest.capture.capturedAt }
            case .original:
                let left = a.manifest.document.date, right = b.manifest.document.date
                if left != right { return right.isEmpty || (!left.isEmpty && left < right) }
            case .index: break
            }
            return a.manifest.index < b.manifest.index
        }
    }
    func refreshLibrary() {
        guard let folder else { return }
        libraryGeneration += 1
        let generation = libraryGeneration
        libraryLoading = true
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try ProjectLibrary.entries(folder) }
            }.value
            guard generation == libraryGeneration, self.folder == folder else { return }
            libraryLoading = false
            switch result {
            case .success(let (project, entries, problems)):
                self.project = project; library = entries; libraryProblems = problems
                count = entries.filter { !$0.pending }.count
                selectedIDs.formIntersection(Set(entries.map(\.id)))
            case .failure(let failure):
                library = []; libraryProblems = [failure.localizedDescription]
            }
        }
    }
    func renameProject(_ name: String) {
        guard !busy, let folder else { return }
        do { try ProjectLibrary.rename(folder, name: name); refreshLibrary() }
        catch { self.error = error.localizedDescription }
    }
    private func clearSelectedAsset() {
        assetURL = nil; latestURL = nil; preview = nil; finishedPreview = nil
        dimensions = ""; finishedDimensions = ""; document = DocumentMetadata(); extractedAssets = []
    }
    func selectionChanged() {
        guard !busy, cropReview == nil else { return }
        error = nil
        showCaptureSetup = false
        if let assetURL, selectedEntries.contains(where: { $0.url == assetURL }) { return }
        guard let entry = selectedEntries.first else { clearSelectedAsset(); return }
        loadAsset(entry.url)
    }
    private func loadAsset(_ url: URL) {
        guard !busy else { return }
        busy = true; processing = true
        clearSelectedAsset()
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { () -> (ScanManifest, CGImage, CGImage?) in
                    let manifest = try ScanArchive.read(url)
                    let source = try ProjectLibrary.thumbnail(ScanArchive.sourceURL(manifest, asset: url), pixels: 1600)
                    let final = try manifest.finished.map { try ProjectLibrary.thumbnail(url.appendingPathComponent($0.filename), pixels: 1600) }
                    return (manifest, source, final)
                }
            }.value
            processing = false; finish()
            switch result {
            case .success(let (manifest, source, final)):
                guard selectedIDs.contains(manifest.assetID) else { clearSelectedAsset(); return }
                assetURL = url; document = manifest.document; previewMode = .finished
                preview = NSImage(cgImage: source, size: .zero)
                dimensions = "\(manifest.capture.width) x \(manifest.capture.height)"
                if let output = manifest.finished, let final {
                    latestURL = url.appendingPathComponent(output.filename)
                    finishedPreview = NSImage(cgImage: final, size: .zero)
                    finishedDimensions = "\(output.width) x \(output.height)"
                }
            case .failure(let failure): error = "Could not open scan. " + failure.localizedDescription
            }
        }
    }
    func editSelected(patch: MetadataPatch? = nil, rotation: Bool = false) {
        guard !busy, editableSelection else { return }
        let entries = selectedEntries
        busy = true; processing = true; error = nil; status = "Updating \(entries.count) scans"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (Int, String?) in
                var completed = 0
                do {
                    // Validate every metadata patch before beginning any rendering.
                    if let patch { for entry in entries { _ = try patch.applying(to: entry.manifest.document) } }
                    for entry in entries {
                        let current = try ScanArchive.read(entry.url)
                        var recipe = current.recipe
                        if rotation { recipe.quarterTurns += 1 }
                        _ = try ScanArchive.regenerate(asset: entry.url,
                            document: try patch?.applying(to: current.document), recipe: recipe)
                        completed += 1
                    }
                    return (completed, nil)
                } catch { return (completed, error.localizedDescription) }
            }.value
            processing = false; finish()
            refreshLibrary()
            if let problem = result.1 { error = "Updated \(result.0) of \(entries.count) scans. " + problem }
            else { showMetadata = false }
            status = "Updated \(result.0) of \(entries.count) scans"
            if let url = assetURL { loadAsset(url) }
        }
    }
    func beginExport(all: Bool) {
        exportWholeProject = all; showExport = true
    }
    var exportEntries: [LibraryEntry] {
        (exportWholeProject ? library : selectedEntries).filter { !$0.pending }.sorted { $0.manifest.index < $1.manifest.index }
    }
    func exportBatch(type: UTType, policy: ExportDatePolicy) {
        guard !busy, let folder, !exportEntries.isEmpty else { return }
        let entries = exportEntries
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.title = "Export \(entries.count) scans"; panel.prompt = "Export Here"
        panel.message = "Choose a folder outside the PhotoScan project. Existing files will not be replaced."
        panel.begin { [weak self] response in
            guard let self, response == .OK, let destination = panel.url else { return }
            let root = folder.resolvingSymlinksInPath().standardizedFileURL.path
            let target = destination.resolvingSymlinksInPath().standardizedFileURL.path
            guard target != root, !target.hasPrefix(root + "/") else {
                self.error = "Choose an export folder outside the project so exports can be kept separately."; return
            }
            self.showExport = false; self.busy = true; self.processing = true; self.error = nil
            self.status = "Exporting \(entries.count) scans"
            Task {
                let result = await Task.detached(priority: .userInitiated) {
                    ProjectLibrary.exportBatch(entries, to: destination, type: type, policy: policy)
                }.value
                self.processing = false; self.finish(); self.refreshLibrary()
                self.status = "Exported \(result.0) of \(entries.count) scans"
                if let problem = result.1 { self.error = "Exported \(result.0) of \(entries.count) scans. " + problem }
            }
        }
    }
}
