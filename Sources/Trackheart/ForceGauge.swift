import SwiftUI

/// How hard the finger is pressing, against the range where a pulse comes through best.
///
/// The range comes from one person's recording: 9 to 11 g and around 70 g read well, and above
/// 110 g the pulse faded.
struct ForceGauge: View {
    static let target = 5...90
    private static let fullScale = 180.0

    let force: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Finger pressure")
                Spacer()
                Text(force.map { grams($0, .abbreviated) } ?? "–")
                    .monospacedDigit()
            }
            .font(.callout)
            .foregroundStyle(.secondary)

            GeometryReader { geometry in
                let width = geometry.size.width
                let low = width * Double(Self.target.lowerBound) / Self.fullScale
                let high = width * Double(Self.target.upperBound) / Self.fullScale
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                        .frame(height: 8)
                    Capsule().fill(.red.opacity(0.35))
                        .frame(width: high - low, height: 8)
                        .padding(.leading, low)
                    if let force {
                        Capsule().fill(.primary)
                            .frame(width: 4, height: 18)
                            .padding(.leading, min(1, Double(force) / Self.fullScale) * (width - 4))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 18)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Finger pressure")
        .accessibilityValue(force.map { Text(grams($0, .wide)) } ?? Text("No finger"))
    }

    /// The system translates the unit and gets its plurals right in every language.
    private func grams(_ value: Int, _ width: Measurement<UnitMass>.FormatStyle.UnitWidth) -> String {
        Measurement(value: Double(value), unit: UnitMass.grams)
            .formatted(.measurement(width: width, usage: .asProvided).locale(.app))
    }
}
