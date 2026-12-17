import SwiftUI

/// The maker's name. Clicking it shows a short introduction and how to get in touch.
struct AuthorButton: View {
    @State private var isShowingCard = false

    var body: some View {
        Button("Created by Omar Hamama") { isShowingCard = true }
            .buttonStyle(.link)
            .popover(isPresented: $isShowingCard, arrowEdge: .top) {
                AuthorCard().appLanguage()
            }
    }
}

private struct AuthorCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "Omar Hamama")
                .font(.headline)
            // The whole introduction, in each language's Localizable.strings.
            Text("About Omar Hamama")
                .foregroundStyle(.secondary)
            Link(destination: URL(string: "mailto:OmarHamamax@gmail.com")!) {
                Text(verbatim: "OmarHamamax@gmail.com")
            }
        }
        // The footer's small type and one-line limit would otherwise carry over.
        .font(.body)
        .lineLimit(nil)
        .frame(width: 340, alignment: .leading)
        .padding(16)
    }
}
