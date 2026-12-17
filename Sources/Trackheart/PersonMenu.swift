import PulseKit
import SwiftUI

enum PersonDialog {
    case add, rename, delete
}

/// Shows whose turn it is, and switches, adds, renames or deletes people. The dialogs it asks for are
/// shown by `personDialogs`.
struct PersonMenu: View {
    let model: HeartModel
    @Binding var dialog: PersonDialog?

    var body: some View {
        let history = model.history.history
        Menu {
            Picker("Person", selection: Binding(get: { history.currentID }, set: { model.switchPerson(to: $0) })) {
                ForEach(history.people) { person in
                    Text(verbatim: person.name).tag(person.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("Add Person…") { dialog = .add }
            Button("Rename…") { dialog = .rename }
            Button("Delete Person…", role: .destructive) { dialog = .delete }
                .disabled(history.people.count < 2)
        } label: {
            Label {
                Text(verbatim: history.current.name)
            } icon: {
                Image(systemName: "person.crop.circle")
            }
            .labelStyle(.titleAndIcon)
        }
        .fixedSize()
    }
}

private struct PersonDialogs: ViewModifier {
    let model: HeartModel
    @Binding var dialog: PersonDialog?
    @State private var name = ""

    func body(content: Content) -> some View {
        let history = model.history.history
        let person = history.current
        content
            .onChange(of: dialog) { _, new in
                if let new { name = new == .rename ? person.name : "" }
            }
            .alert("Add a person", isPresented: isShowing(.add)) {
                TextField("Name", text: $name)
                Button("Add") { model.addPerson(named: name) }
                    .disabled(history.validName(name) == nil)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Each person has their own history.")
            }
            .alert("Rename \(person.name)", isPresented: isShowing(.rename)) {
                TextField("Name", text: $name)
                Button("Rename") { model.history.update { $0.rename(person.id, to: name) } }
                    .disabled(history.validName(name, for: person.id) == nil)
                Button("Cancel", role: .cancel) {}
            }
            .alert("Delete \(person.name)?", isPresented: isShowing(.delete)) {
                Button("Delete Person", role: .destructive) { model.deletePerson(person.id) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This also deletes all their readings, and can't be undone.")
            }
    }

    private func isShowing(_ kind: PersonDialog) -> Binding<Bool> {
        Binding(get: { dialog == kind }, set: { if !$0, dialog == kind { dialog = nil } })
    }
}

extension View {
    func personDialogs(_ dialog: Binding<PersonDialog?>, model: HeartModel) -> some View {
        modifier(PersonDialogs(model: model, dialog: dialog))
    }
}
