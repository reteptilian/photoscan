import Foundation
import ImageIO
import UniformTypeIdentifiers

struct CaptureSessionRecord: Codable, Identifiable, Sendable {
    let id: UUID
    let startedAt: Date
}
struct ScanProject: Codable, Sendable {
    var name: String
    var sessions: [CaptureSessionRecord] = []
}
struct ExportReceipt: Codable, Sendable {
    let revision: Int
    let exportedAt: Date
    let format: String
    let datePolicy: ExportDatePolicy
}
struct LibraryEntry: Identifiable, Sendable {
    let url: URL
    let manifest: ScanManifest
    let receipt: ExportReceipt?
    var id: UUID { manifest.assetID }
    var title: String { manifest.document.title.isEmpty ? "Scan \(manifest.index.formatted(.number.grouping(.never)))" : manifest.document.title }
    var pending: Bool { manifest.finished == nil }
    var needsExport: Bool { manifest.finished.map { $0.revision != receipt?.revision } ?? false }
    var exportStatus: String {
        if pending { return "Needs crop review" }
        guard let receipt else { return "Not exported" }
        return needsExport ? "Changed since export" : "Exported " + receipt.exportedAt.formatted(date: .abbreviated, time: .omitted)
    }
}
enum LibraryFilter: String, CaseIterable {
    case all = "All prints", review = "Needs review", undated = "Missing dates", export = "Needs export"
}
enum LibrarySort: String, CaseIterable {
    case capture = "Newest captured", original = "Original date", index = "Scan number"
}
enum ExportDatePolicy: String, Codable, CaseIterable, Sendable {
    case knownOnly = "Only exact recorded timestamps"
    case beginning = "Fill with start of year / month"
    case midpoint = "Fill with middle of year / month"
    var explanation: String {
        switch self {
        case .knownOnly: return "Partial dates and days without a time have no original timestamp. Your recorded date is included in the description."
        case .beginning: return "Missing month/day become January 1 or the first of the month; missing time becomes 12:00:00. Unknown years stay undated."
        case .midpoint: return "Missing month/day become July 1 or the 15th of the month; missing time becomes 12:00:00. Unknown years stay undated."
        }
    }
    func document(_ recorded: DocumentMetadata) throws -> DocumentMetadata {
        try recorded.validate()
        var exported = recorded
        let needsExplanation = recorded.exifDate == nil || recorded.approximate
        if self != .knownOnly, !recorded.date.isEmpty {
            let parts = recorded.date.split(separator: "-").map(String.init)
            if parts.count == 1 { exported.date += self == .beginning ? "-01-01" : "-07-01" }
            if parts.count == 2 { exported.date += self == .beginning ? "-01" : "-15" }
            if exported.time.isEmpty { exported.time = "12:00:00" }
            exported.approximate = false
        }
        if needsExplanation {
            let knowledge = recorded.date.isEmpty ? "unknown" : (recorded.approximate ? "approximately " : "") + recorded.date
            var note = "Original date knowledge: \(knowledge)."
            if recorded.date.count < 7 { note += " Month, day, and time unknown." }
            else if recorded.date.count < 10 { note += " Day and time unknown." }
            else if recorded.time.isEmpty { note += " Time unknown." }
            if let timestamp = exported.exifDate {
                note += " Sorting timestamp: \(timestamp), assigned during export (\(rawValue.lowercased()))."
            } else { note += " No original timestamp assigned." }
            exported.notes = [recorded.notes, note].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        try exported.validate()
        return exported
    }
}

/// Optional fields are patches: an unchecked field never replaces existing metadata.
struct MetadataPatch: Sendable {
    var title: String?
    var notes: String?
    var labels: [String]?
    var people: [String]?
    var date: String?
    var time: String?
    var approximate: Bool?
    func applying(to original: DocumentMetadata) throws -> DocumentMetadata {
        var result = original
        if let title { result.title = title }
        if let notes { result.notes = notes }
        if let labels { result.labels = labels }
        if let people { result.people = people }
        if let date { result.date = date }
        if let time { result.time = time }
        if let approximate { result.approximate = approximate }
        try result.validate()
        return result
    }
}

enum ProjectLibrary {
    static func project(_ folder: URL) throws -> ScanProject {
        let url = folder.appendingPathComponent(".photoscan-project.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return ScanProject(name: folder.lastPathComponent) }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ScanProject.self, from: Data(contentsOf: url))
    }
    static func rename(_ folder: URL, name: String) throws {
        try ScanArchive.locked(folder) {
            var project = try project(folder)
            project.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !project.name.isEmpty else { throw ArchiveError.invalidArchive }
            try ScanArchive.writeJSON(project, to: folder.appendingPathComponent(".photoscan-project.json"))
        }
    }
    static func beginSession(_ folder: URL, session: CaptureSessionRecord) throws {
        try ScanArchive.locked(folder) {
            var project = try project(folder)
            if !project.sessions.contains(where: { $0.id == session.id }) { project.sessions.append(session) }
            try ScanArchive.writeJSON(project, to: folder.appendingPathComponent(".photoscan-project.json"))
        }
    }
    static func receipts(_ folder: URL) throws -> [String: ExportReceipt] {
        let url = folder.appendingPathComponent(".photoscan-exports.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([String: ExportReceipt].self, from: Data(contentsOf: url))
    }
    static func entries(_ folder: URL) throws -> (ScanProject, [LibraryEntry], [String]) {
        var problems: [String] = []
        let project: ScanProject
        do { project = try self.project(folder) }
        catch {
            project = ScanProject(name: folder.lastPathComponent)
            problems.append("Project details could not be read: " + error.localizedDescription)
        }
        let records: [String: ExportReceipt]
        do { records = try receipts(folder) }
        catch { records = [:]; problems.append("Export history could not be read: " + error.localizedDescription) }
        var entries: [LibraryEntry] = []
        for url in try ScanArchive.assets(folder) {
            do {
                let manifest = try ScanArchive.read(url)
                // A completed source frame is represented by its individual prints.
                if manifest.extractedAssetIDs != nil { continue }
                entries.append(LibraryEntry(url: url, manifest: manifest, receipt: records[manifest.assetID.uuidString]))
            } catch { problems.append(url.lastPathComponent + ": " + error.localizedDescription) }
        }
        return (project, entries, problems)
    }
    static func thumbnail(_ url: URL, pixels: Int) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw ArchiveError.encoding }
        return image
    }
    static func exportBatch(_ entries: [LibraryEntry], to folder: URL, type: UTType,
                            policy: ExportDatePolicy) -> (completed: Int, problem: String?) {
        var completed = 0
        do {
            let names = try entries.map { try exportName($0.manifest, type: type, policy: policy) }
            guard Set(names).count == names.count else { throw ArchiveError.collision }
            // Preflight the entire selection so an existing file does not cause a partial batch.
            for name in names where FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
                throw CocoaError(.fileWriteFileExists, userInfo: [NSLocalizedDescriptionKey:
                    "An export named \(name) already exists. Choose a different folder or move the existing exports."])
            }
            for (entry, name) in zip(entries, names) {
                try ScanArchive.export(asset: entry.url, to: folder.appendingPathComponent(name), type: type, datePolicy: policy)
                completed += 1
            }
            return (completed, nil)
        } catch { return (completed, error.localizedDescription) }
    }
    static func exportName(_ manifest: ScanManifest, type: UTType, policy: ExportDatePolicy) throws -> String {
        let document = try policy.document(manifest.document)
        return ScanArchive.filename(document: document, index: manifest.index)
            .replacingOccurrences(of: ".heic", with: "." + (type == .jpeg ? "jpg" : type == .tiff ? "tiff" : "heic"))
    }
}
