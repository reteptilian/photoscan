import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @ObservedObject var model: DeskModel
    @State private var showProblems = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.project.name).font(.headline).lineLimit(2)
                Spacer()
                if model.libraryLoading { ProgressView().controlSize(.small) }
                Button(action: model.refreshLibrary) { Image(systemName: "arrow.clockwise") }
                    .help("Refresh project").disabled(model.busy || model.libraryLoading)
            }
            .padding(.horizontal)
            TextField("Search scans", text: $model.searchText).textFieldStyle(.roundedBorder).padding(.horizontal)
            Picker("Show", selection: $model.libraryFilter) {
                ForEach(LibraryFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.padding(.horizontal)
            Picker("Session", selection: $model.sessionFilter) {
                Text("All sessions").tag(Optional<UUID>.none)
                ForEach(model.project.sessions.reversed()) { session in
                    Text(session.startedAt.formatted(date: .abbreviated, time: .shortened)).tag(Optional(session.id))
                }
            }.padding(.horizontal)
            Picker("Sort", selection: $model.librarySort) {
                ForEach(LibrarySort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.padding(.horizontal)
            List(selection: $model.selectedIDs) {
                ForEach(model.visibleEntries) { entry in
                    HStack(spacing: 10) {
                        LibraryThumbnail(entry: entry)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.title).lineLimit(2)
                            Text(entry.manifest.document.date.isEmpty ? "Date unknown" :
                                (entry.manifest.document.approximate ? "≈ " : "") + entry.manifest.document.date)
                                .foregroundStyle(.secondary)
                            Text(entry.exportStatus).font(.caption).foregroundStyle(entry.pending ? .orange : .secondary)
                        }
                        .font(.callout)
                    }
                    .tag(entry.id)

                }
            }
            .overlay {
                if model.visibleEntries.isEmpty && !model.libraryLoading {
                    Text(model.library.isEmpty ? "Capture photos to start this project." : "No scans match these filters.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                }
            }
            .disabled(model.busy || model.cropReview != nil || model.showMetadata || model.showExport)
            .onChange(of: model.visibleEntries.map(\.id)) { _, visible in
                model.selectedIDs.formIntersection(Set(visible))
            }
            .onChange(of: model.selectedIDs) { _, _ in model.selectionChanged() }
            HStack {
                Text("\(model.visibleEntries.count) scans · \(model.selectedIDs.count) selected").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !model.libraryProblems.isEmpty {
                    Button("\(model.libraryProblems.count) issues") { showProblems = true }
                }
            }.padding(.horizontal)
        }.padding(.vertical, 12).frame(minWidth: 260, idealWidth: 310, maxWidth: 390)
            .alert("Project issues", isPresented: $showProblems) {
                Button("OK", role: .cancel) {}
            } message: { Text(model.libraryProblems.joined(separator: "\n\n")) }
    }
}

private struct LibraryThumbnail: View {
    let entry: LibraryEntry
    @State private var image: NSImage?
    @State private var failed = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(.quaternary)
            if let image { Image(nsImage: image).resizable().scaledToFit() }
            else { Image(systemName: failed ? "exclamationmark.triangle" : "photo").foregroundStyle(.secondary) }
        }
        .frame(width: 76, height: 76)
        .task(id: "\(entry.id)-\(entry.manifest.finished?.revision ?? 0)") {
            image = nil; failed = false
            let entry = entry
            let result = await Task.detached(priority: .utility) {
                try? ProjectLibrary.thumbnail(entry.manifest.finished.map { entry.url.appendingPathComponent($0.filename) }
                    ?? ScanArchive.sourceURL(entry.manifest, asset: entry.url), pixels: 180)
            }.value
            guard !Task.isCancelled else { return }
            if let result { image = NSImage(cgImage: result, size: .zero) } else { failed = true }
        }
    }
}

struct ExportOptionsView: View {
    @ObservedObject var model: DeskModel
    @AppStorage("exportDatePolicy") private var policy: ExportDatePolicy = .midpoint
    @State private var format = "jpeg"
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export \(model.exportEntries.count) scans").font(.headline)
            Text("Finished scans are exported into one folder. Pending crop reviews are excluded. Exported means a file was saved; it does not confirm an upload.")
                .foregroundStyle(.secondary)
            Picker("Format", selection: $format) {
                Text("JPEG").tag("jpeg"); Text("HEIC").tag("heic"); Text("16-bit TIFF").tag("tiff")
            }
            Picker("Original timestamp", selection: $policy) {
                ForEach(ExportDatePolicy.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Text(policy.explanation).font(.callout)
            Text("Your recorded date stays unchanged in PhotoScan. Date knowledge and any filled timestamp are added to the exported description alongside your notes. No capture date is substituted for an unknown original date.")
                .font(.callout).foregroundStyle(.secondary)
            if let first = model.exportEntries.first,
               let doc = try? policy.document(first.manifest.document) {
                GroupBox("Example: \(first.title)") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Recorded: \(first.manifest.document.approximate ? "approximately " : "")\(first.manifest.document.date.isEmpty ? "unknown" : first.manifest.document.date)")
                        Text("Export timestamp: \(doc.exifDate ?? "none")")
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let error = model.error { Text(error).foregroundStyle(.red) }
            HStack {
                Button("Cancel") { model.showExport = false }
                Spacer()
                Button("Choose Export Folder…") {
                    model.exportBatch(type: format == "jpeg" ? .jpeg : format == "tiff" ? .tiff : .heic, policy: policy)
                }.keyboardShortcut(.defaultAction).disabled(model.exportEntries.isEmpty)
            }
        }.padding(24).frame(width: 570)
    }
}
