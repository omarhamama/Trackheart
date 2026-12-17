import PulseKit
import SwiftUI
import UniformTypeIdentifiers

struct HistoryView: View {
    let model: HeartModel
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<Reading.ID> = []
    @State private var personDialog: PersonDialog?
    @State private var export: CSVFile?
    @State private var isExporting = false
    @State private var isConfirmingDeletion = false

    var body: some View {
        let store = model.history
        let person = store.history.current
        let readings = store.history.readings(for: person.id)
        VStack(alignment: .leading, spacing: 16) {
            PersonMenu(model: model, dialog: $personDialog)
            SavingToggle(store: store)
            ReadingList(store: store, readings: readings, isSaving: person.isSaving, selection: $selection)
            HStack {
                Button("Delete All…", role: .destructive) { isConfirmingDeletion = true }
                    .disabled(readings.isEmpty)
                Spacer()
                ExportButton(history: store.history) { file in
                    export = file
                    isExporting = true
                }
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 430)
        .onChange(of: person.id) { selection = [] }
        .fileExporter(
            isPresented: $isExporting, document: export, contentType: .commaSeparatedText,
            defaultFilename: export?.name
        ) { result in
            if case .failure(let error) = result { store.failure = error.localizedDescription }
        }
        .confirmationDialog("Delete all readings for \(person.name)?", isPresented: $isConfirmingDeletion) {
            Button("Delete All", role: .destructive) { store.update { $0.deleteAllReadings(for: person.id) } }
        } message: {
            Text("This can't be undone.")
        }
        .personDialogs($personDialog, model: model)
        .historyAlert(store)
    }
}

private struct SavingToggle: View {
    let store: HistoryStore

    var body: some View {
        let person = store.history.current
        HStack {
            VStack(alignment: .leading) {
                Text("Save my readings")
                Text("They stay on this Mac.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Spacer()
            Toggle("Save my readings", isOn: Binding(
                get: { person.isSaving },
                set: { isOn in store.update { $0.setSaving(isOn, for: person.id) } }))
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

/// Exports right away with one person, and asks whose readings with more.
private struct ExportButton: View {
    let history: History
    let export: (CSVFile) -> Void

    var body: some View {
        let person = history.current
        if history.people.count == 1 {
            Button("Export…") { exportEveryone() }
                .disabled(!history.hasReadings)
        } else {
            Menu("Export…") {
                Button("Only \(person.name)") {
                    export(CSVFile(name: "Trackheart \(person.name)", text: history.csv(for: person.id)))
                }
                .disabled(history.readings(for: person.id).isEmpty)
                Button("Everyone") { exportEveryone() }
            }
            .fixedSize()
            .disabled(!history.hasReadings)
        }
    }

    private func exportEveryone() {
        export(CSVFile(name: "Trackheart", text: history.csv()))
    }
}

private struct ReadingList: View {
    let store: HistoryStore
    let readings: [Reading]
    let isSaving: Bool
    @Binding var selection: Set<Reading.ID>

    var body: some View {
        List(readings, selection: $selection) { reading in
            ReadingRow(date: reading.date, bpm: Int(reading.bpm.rounded()), duration: reading.duration)
        }
        .listStyle(.bordered)
        .contextMenu(forSelectionType: Reading.ID.self) { ids in
            Button("Delete", role: .destructive) { store.update { $0.deleteReadings(ids) } }
        }
        .onDeleteCommand { store.update { $0.deleteReadings(selection) } }
        .overlay {
            if readings.isEmpty {
                ContentUnavailableView(
                    "No saved readings", systemImage: "heart.text.clipboard",
                    description: isSaving
                        ? Text("Your next reading will appear here.")
                        : Text("Turn on saving, then take a reading."))
            }
        }
    }
}

private struct ReadingRow: View {
    let date: Date
    let bpm: Int
    let duration: Double

    var body: some View {
        HStack {
            Text("\(bpm) BPM")
                .fontWeight(.semibold)
                .frame(width: 110, alignment: .leading)
            Text(date, format: Date.FormatStyle(date: .abbreviated, time: .shortened, locale: .app))
            Spacer()
            Text(Duration.seconds(max(1, duration.rounded())), format: .app)
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .padding(.vertical, 3)
    }
}

extension FormatStyle where Self == Duration.UnitsFormatStyle {
    fileprivate static var app: Self {
        .units(allowed: [.minutes, .seconds], width: .abbreviated).locale(.app)
    }
}

private struct CSVFile: FileDocument {
    static let readableContentTypes = [UTType.commaSeparatedText]
    let name: String
    let text: String

    init(name: String, text: String) {
        self.name = name.replacing("/", with: "-")
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        // Only ever written, never opened.
        throw CocoaError(.featureUnsupported)
    }

    func fileWrapper(configuration: WriteConfiguration) -> FileWrapper {
        // Without the byte order mark, Excel garbles names in Arabic and other scripts.
        FileWrapper(regularFileWithContents: Data("\u{FEFF}\(text)".utf8))
    }
}

extension View {
    /// Shows a problem with the history once, then clears it.
    func historyAlert(_ history: HistoryStore, isEnabled: Bool = true) -> some View {
        alert(
            "There's a problem with your history",
            isPresented: Binding(
                get: { isEnabled && history.failure != nil },
                set: { if !$0 { history.failure = nil } })
        ) {
        } message: {
            Text(history.failure ?? "")
        }
    }
}
