import SwiftUI

struct MetadataEditor: View {
    @ObservedObject var model: DeskModel
    @State private var draft: DocumentMetadata
    @State private var labels: String
    @State private var people: String
    @State private var applyTitle = false
    @State private var applyDate = false
    @State private var applyLabels = false
    @State private var applyPeople = false
    @State private var applyNotes = false
    private let batch: Bool
    init(model: DeskModel) {
        self.model = model
        batch = model.selectedIDs.count > 1
        let initial = model.selectedEntries.first?.manifest.document ?? model.document
        _draft = State(initialValue: initial)
        _labels = State(initialValue: initial.labels.joined(separator: ", "))
        _people = State(initialValue: initial.people.joined(separator: ", "))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(batch ? "Edit \(model.selectedIDs.count) scans" : "Scan Metadata").font(.headline)
            if batch {
                Text("Check the fields to replace on every selected scan. Values below start with the first scan; unchecked fields keep each scan's own values. Checking an empty field clears it.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Replace title", isOn: $applyTitle)
            }
            TextField("Title", text: $draft.title).disabled(batch && !applyTitle)
            if batch { Toggle("Replace original date and time", isOn: $applyDate) }
            VStack(alignment: .leading, spacing: 8) {
                TextField("Original date: YYYY, YYYY-MM, YYYY-MM-DD, or blank", text: $draft.date)
                Toggle("Approximate date", isOn: $draft.approximate)
                TextField("Original time (optional): HH:mm:ss", text: $draft.time)
            }.disabled(batch && !applyDate)
            Text("Record only what you know. Time requires an exact day. Export can fill missing components for chronological sorting without changing this record.")
                .font(.caption).foregroundStyle(.secondary)
            if batch { Toggle("Replace labels", isOn: $applyLabels) }
            TextField("Labels, separated by commas", text: $labels).disabled(batch && !applyLabels)
            if batch { Toggle("Replace people", isOn: $applyPeople) }
            TextField("People, separated by commas", text: $people).disabled(batch && !applyPeople)
            if batch { Toggle("Replace description / notes", isOn: $applyNotes) }
            else { Text("Description / notes") }
            TextEditor(text: $draft.notes).frame(height: 90).disabled(batch && !applyNotes)
            if let error = model.error { Text(error).foregroundStyle(.red) }
            HStack {
                Button("Cancel") { model.showMetadata = false }
                Spacer()
                Button("Save") {
                    draft.labels = list(labels); draft.people = list(people)
                    if batch {
                        model.editSelected(patch: MetadataPatch(title: applyTitle ? draft.title : nil,
                            notes: applyNotes ? draft.notes : nil, labels: applyLabels ? draft.labels : nil,
                            people: applyPeople ? draft.people : nil, date: applyDate ? draft.date : nil,
                            time: applyDate ? draft.time : nil, approximate: applyDate ? draft.approximate : nil))
                    } else { model.saveMetadata(draft) }
                }.keyboardShortcut(.defaultAction)
                    .disabled(batch && !applyTitle && !applyDate && !applyLabels && !applyPeople && !applyNotes)
            }
        }.padding(20).frame(width: 560).disabled(model.busy)
            .interactiveDismissDisabled(model.busy)
    }
    private func list(_ value: String) -> [String] {
        value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
