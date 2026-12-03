import Foundation
import CoreImage

@main
struct LibraryModelSmoke {
    @MainActor
    static func main() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("photoscan-model-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "PhotoScan.LibraryModelSmoke." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let selection = ArchiveFolderSelection(defaults: defaults)
        try selection.select(folder)
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6)).cropped(to: CGRect(x: 0, y: 0, width: 120, height: 80))
        let bytes = FlatField.context().jpegRepresentation(of: image, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [:])!
        func save(title: String, finish: Bool) throws -> URL {
            let info = CaptureInfo(request: CaptureRequest(assetID: UUID(), side: .front), capturedAt: Date(),
                fileExtension: "jpg", width: 120, height: 80, camera: "Mock")
            let url = try ScanArchive.save(info, data: bytes, folder: folder, profile: nil)
            if finish {
                var recipe = try ScanArchive.read(url).recipe; recipe.cropReviewed = true
                _ = try ScanArchive.regenerate(asset: url, document: DocumentMetadata(title: title, notes: title + " note"), recipe: recipe)
            }
            return url
        }
        let first = try save(title: "First", finish: true)
        let second = try save(title: "Second", finish: true)
        let pending = try save(title: "Pending", finish: false)
        let model = DeskModel(archiveSelection: selection)
        func settle() async throws {
            for _ in 0..<1000 {
                if !model.busy && !model.libraryLoading { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            fatalError("Model operation timed out")
        }
        model.prepareArchiveFolder(); try await settle()
        precondition(model.library.count == 3 && model.count == 2)
        model.selectedIDs = [UUID(uuidString: first.lastPathComponent)!]
        model.selectionChanged(); try await settle()
        precondition(model.document.title == "First" && model.latestURL != nil && model.finishedPreview != nil)
        model.selectedIDs.insert(UUID(uuidString: second.lastPathComponent)!)
        model.editSelected(patch: MetadataPatch(date: "1978", time: "", approximate: true)); try await settle()
        let firstRecord = try ScanArchive.read(first), secondRecord = try ScanArchive.read(second)
        precondition(firstRecord.document.title == "First" && secondRecord.document.title == "Second")
        precondition(firstRecord.document.date == "1978" && secondRecord.document.date == "1978")
        precondition(firstRecord.document.notes == "First note" && secondRecord.document.notes == "Second note")
        model.rotate(); try await settle()
        let rotatedFirst = try ScanArchive.read(first), rotatedSecond = try ScanArchive.read(second)
        precondition(rotatedFirst.finished!.width == 80 && rotatedSecond.finished!.width == 80)
        model.editSelected(patch: MetadataPatch(date: "1978-02-30", time: "", approximate: false)); try await settle()
        precondition(model.error != nil, "Batch errors must remain visible after preview refresh")
        let unchanged = try ScanArchive.read(first)
        precondition(unchanged.document.date == "1978")
        model.libraryFilter = .review
        precondition(model.visibleEntries.count == 1 && model.visibleEntries[0].url.resolvingSymlinksInPath() == pending.resolvingSymlinksInPath())
        model.selectedIDs = [UUID(uuidString: pending.lastPathComponent)!]
        model.selectionChanged(); try await settle()
        precondition(model.assetURL?.resolvingSymlinksInPath() == pending.resolvingSymlinksInPath() && model.latestURL == nil && model.preview != nil)
        model.skipCrop(); try await settle()
        precondition(model.latestURL != nil && model.count == 3)
        model.libraryFilter = .all; model.searchText = "Second"
        precondition(model.visibleEntries.count == 1 && model.visibleEntries[0].url.resolvingSymlinksInPath() == second.resolvingSymlinksInPath())
        let other = folder.appendingPathComponent("other-project")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        let otherSelection = ArchiveFolderSelection(defaults: defaults)
        try otherSelection.select(other)
        let recent = otherSelection.recent.first!
        model.openRecent(recent); try await settle()
        precondition(model.library.isEmpty && model.assetURL == nil && model.selectedIDs.isEmpty && model.count == 0)
        print("LibraryModelSmoke passed")
    }
}
