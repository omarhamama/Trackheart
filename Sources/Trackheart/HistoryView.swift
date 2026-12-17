import PulseKit
import SwiftUI
import UniformTypeIdentifiers

struct HistoryView: View {
    let history: HistoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<Reading.ID> = []
    @State private var export: CSVFile?
    @State private var isExporting = false
    @State private var isConfirmingDeletion = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SavingToggle(history: history)
            ReadingList(history: history, selection: $selection)
            HStack {
                Button("Delete All…", role: .destructive) { isConfirmingDeletion = true }
                    .disabled(history.readings.isEmpty)
                Spacer()
                Button("Export…") {
                    export = CSVFile(text: history.readings.csv())
                    isExporting = true
                }
                .disabled(history.readings.isEmpty)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 400)
        .fileExporter(
            isPresented: $isExporting, document: export, contentType: .commaSeparatedText,
            defaultFilename: "Trackheart"
        ) { result in
            if case .failure(let error) = result { history.failure = error.localizedDescription }
        }
        .confirmationDialog("Delete all saved readings?", isPresented: $isConfirmingDeletion) {
            Button("Delete All", role: .destructive) { history.deleteAll() }
        } message: {
            Text("This can't be undone.")
        }
        .historyAlert(history)
    }
}

private struct SavingToggle: View {
    @Bindable var history: HistoryStore

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("Save my readings")
                Text("They stay on this Mac.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Spacer()
            Toggle("Save my readings", isOn: $history.isSaving)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

private struct ReadingList: View {
    let history: HistoryStore
    @Binding var selection: Set<Reading.ID>

    var body: some View {
        List(history.readings, selection: $selection) { reading in
            ReadingRow(date: reading.date, bpm: Int(reading.bpm.rounded()), duration: reading.duration)
        }
        .listStyle(.bordered)
        .contextMenu(forSelectionType: Reading.ID.self) { ids in
            Button("Delete", role: .destructive) { history.delete(ids) }
        }
        .onDeleteCommand { history.delete(selection) }
        .overlay {
            if history.readings.isEmpty {
                ContentUnavailableView(
                    "No saved readings", systemImage: "heart.text.clipboard",
                    description: history.isSaving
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
    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        // Only ever written, never opened.
        throw CocoaError(.featureUnsupported)
    }

    func fileWrapper(configuration: WriteConfiguration) -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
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
