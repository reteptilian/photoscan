import Foundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

@main
struct ProjectLibrarySmoke {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("photoscan-library-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = CaptureSessionRecord(id: UUID(), startedAt: Date(timeIntervalSince1970: 1_790_000_000))
        try ProjectLibrary.rename(folder, name: "Mom's old photos")
        try ProjectLibrary.beginSession(folder, session: session)
        try ProjectLibrary.beginSession(folder, session: session)
        let project = try ProjectLibrary.project(folder)
        precondition(project.name == "Mom's old photos" && project.sessions.count == 1)
        let image = CIImage(color: CIColor(red: 0.3, green: 0.4, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 180, height: 120))
        let bytes = FlatField.context().jpegRepresentation(of: image, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [:])!
        func save() throws -> URL {
            let info = CaptureInfo(request: CaptureRequest(assetID: UUID(), side: .front), capturedAt: session.startedAt,
                fileExtension: "jpg", width: 180, height: 120, camera: "Mock")
            return try ScanArchive.save(info, data: bytes, folder: folder, profile: nil, sessionID: session.id)
        }
        let pending = try save()
        var entries = try ProjectLibrary.entries(folder).1
        precondition(entries.count == 1 && entries[0].pending && entries[0].manifest.sessionID == session.id)
        let firstDoc = DocumentMetadata(title: "Picnic", notes: "Original handwritten note", labels: ["family"], people: ["Mom"], date: "1978", approximate: true)
        var recipe = try ScanArchive.read(pending).recipe; recipe.cropReviewed = true
        _ = try ScanArchive.regenerate(asset: pending, document: firstDoc, recipe: recipe)
        let first = try ScanArchive.read(pending)
        let before = try Data(contentsOf: pending.appendingPathComponent("metadata.json"))
        let middle = try ExportDatePolicy.midpoint.document(firstDoc)
        precondition(middle.exifDate == "1978:07:01 12:00:00")
        precondition(middle.notes.contains(firstDoc.notes) && middle.notes.contains("approximately 1978"))
        precondition(middle.notes.contains("assigned during export"))
        let beginning = try ExportDatePolicy.beginning.document(firstDoc)
        precondition(beginning.exifDate == "1978:01:01 12:00:00")
        let known = try ExportDatePolicy.knownOnly.document(firstDoc)
        precondition(known.exifDate == nil && known.notes.contains("approximately 1978"))
        let month = try ExportDatePolicy.midpoint.document(DocumentMetadata(date: "2000-02"))
        precondition(month.exifDate == "2000:02:15 12:00:00")
        let day = try ExportDatePolicy.midpoint.document(DocumentMetadata(date: "2000-02-29"))
        precondition(day.exifDate == "2000:02:29 12:00:00")
        let exact = DocumentMetadata(notes: "Known date", date: "1956-07-12", time: "14:05:06")
        let exactExport = try ExportDatePolicy.midpoint.document(exact)
        precondition(exactExport == exact)
        for policy in ExportDatePolicy.allCases {
            let unknown = try policy.document(DocumentMetadata())
            precondition(unknown.exifDate == nil && unknown.notes.contains("unknown"))
        }
        let secondDoc = DocumentMetadata(title: "Different", notes: "Keep this note", labels: ["other"], date: "1960-05-02", time: "10:00:00")
        let patch = MetadataPatch(date: "1980", time: "", approximate: true)
        let patched = try patch.applying(to: secondDoc)
        precondition(patched.title == secondDoc.title && patched.notes == secondDoc.notes && patched.labels == secondDoc.labels)
        precondition(patched.date == "1980" && patched.time.isEmpty && patched.approximate)
        let cleared = try MetadataPatch(notes: "").applying(to: secondDoc)
        precondition(cleared.notes.isEmpty && cleared.date == secondDoc.date)
        let destination = folder.appendingPathComponent("exports")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for type: UTType in [.jpeg, .heic, .tiff] {
            let name = try ProjectLibrary.exportName(first, type: type, policy: .midpoint)
            precondition(name.hasPrefix("1978-07-01_000001"))
            let url = destination.appendingPathComponent(name)
            try ScanArchive.export(asset: pending, to: url, type: type, datePolicy: .midpoint)
            let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [String: Any]
            let exif = props[kCGImagePropertyExifDictionary as String] as! [String: Any]
            let iptc = props[kCGImagePropertyIPTCDictionary as String] as! [String: Any]
            precondition(exif[kCGImagePropertyExifDateTimeOriginal as String] as? String == middle.exifDate)
            precondition(iptc[kCGImagePropertyIPTCCaptionAbstract as String] as? String == middle.notes)
            precondition(CGImageSourceCreateImageAtIndex(source, 0, nil)!.width == 180)
            let originalExport = try Data(contentsOf: url)
            do { try ScanArchive.export(asset: pending, to: url, type: type); fatalError("Replaced existing export") } catch {}
            let preserved = try Data(contentsOf: url)
            precondition(originalExport == preserved)
        }
        let after = try Data(contentsOf: pending.appendingPathComponent("metadata.json"))
        precondition(before == after, "Export must not change recorded knowledge")
        entries = try ProjectLibrary.entries(folder).1
        precondition(entries[0].receipt != nil && !entries[0].needsExport)
        recipe.quarterTurns = 1
        _ = try ScanArchive.regenerate(asset: pending, recipe: recipe)
        entries = try ProjectLibrary.entries(folder).1
        precondition(entries[0].needsExport)
        let thumbnail = try ProjectLibrary.thumbnail(ScanArchive.sourceURL(first, asset: pending), pixels: 64)
        precondition(max(thumbnail.width, thumbnail.height) <= 64)
        // A completed shared frame is hidden; prints remain independently browsable.
        let frame = try save()
        let boundaries = [PrintBoundary(corners: [CGPoint(x: 0.05, y: 0.05), CGPoint(x: 0.45, y: 0.05), CGPoint(x: 0.45, y: 0.95), CGPoint(x: 0.05, y: 0.95)]),
                          PrintBoundary(corners: [CGPoint(x: 0.55, y: 0.05), CGPoint(x: 0.95, y: 0.05), CGPoint(x: 0.95, y: 0.95), CGPoint(x: 0.55, y: 0.95)])]
        let children = try ScanArchive.extract(frame: frame, boundaries: boundaries)
        entries = try ProjectLibrary.entries(folder).1
        precondition(entries.count == 3 && !entries.contains { $0.url == frame })
        for child in children { let record = try ScanArchive.read(child); precondition(record.sessionID == session.id) }
        let batchFolder = folder.appendingPathComponent("batch-exports")
        try FileManager.default.createDirectory(at: batchFolder, withIntermediateDirectories: true)
        let batch = ProjectLibrary.exportBatch(entries, to: batchFolder, type: .jpeg, policy: .beginning)
        precondition(batch.completed == 3 && batch.problem == nil)
        let repeatBatch = ProjectLibrary.exportBatch(entries, to: batchFolder, type: .jpeg, policy: .beginning)
        precondition(repeatBatch.completed == 0 && repeatBatch.problem != nil)
        // A collision later in the list must prevent even the first file from being created.
        let firstName = try ProjectLibrary.exportName(entries[0].manifest, type: .jpeg, policy: .beginning)
        try FileManager.default.removeItem(at: batchFolder.appendingPathComponent(firstName))
        let collision = ProjectLibrary.exportBatch(entries, to: batchFolder, type: .jpeg, policy: .beginning)
        precondition(collision.completed == 0 && !FileManager.default.fileExists(atPath: batchFolder.appendingPathComponent(firstName).path))
        let bad = folder.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: bad.appendingPathComponent("metadata.json"))
        let loaded = try ProjectLibrary.entries(folder)
        precondition(loaded.1.count == 3 && loaded.2.count == 1)
        try Data("broken".utf8).write(to: folder.appendingPathComponent(".photoscan-project.json"))
        let damagedProject = try ProjectLibrary.entries(folder)
        precondition(damagedProject.1.count == 3 && damagedProject.2.count == 2)
        print("ProjectLibrarySmoke passed")
    }
}
