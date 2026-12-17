import PulseKit
import SwiftUI

/// The last few seconds of fingertip movement, newest on the right. The pulse is somewhere in here,
/// but usually too faint to pick out by eye.
struct WaveformView: View {
    let model: HeartModel
    private static let span = 8.0

    var body: some View {
        TimelineView(.animation(paused: model.status == .noFinger)) { timeline in
            Canvas { context, size in
                // Redraw on every refresh, though the value drawn is the model's newest data.
                _ = timeline.date
                draw(model.session, in: &context, size: size)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 120)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))
        // Time runs left to right in every language, as on a heart monitor.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func draw(_ session: PulseSession, in context: inout GraphicsContext, size: CGSize) {
        let middle = size.height / 2
        guard let newest = session.trace.last?.time else {
            var line = Path()
            line.move(to: CGPoint(x: 0, y: middle))
            line.addLine(to: CGPoint(x: size.width, y: middle))
            context.stroke(line, with: .style(.tertiary), lineWidth: 1.5)
            return
        }

        let visible = session.trace.drop { $0.time < newest - Self.span }
        // Fill the height, but do not magnify plain sensor jitter into a full-size wave.
        let tallest = max(0.008, visible.map { abs($0.value) }.max() ?? 0)
        func point(_ time: Double, _ value: Double) -> CGPoint {
            CGPoint(x: size.width * (1 - (newest - time) / Self.span),
                    y: middle - value / tallest * middle * 0.82)
        }

        var wave = Path()
        for (i, sample) in visible.enumerated() {
            let p = point(sample.time, sample.value)
            if i == 0 { wave.move(to: p) } else { wave.addLine(to: p) }
        }
        let color: Color = if case .locked = session.status { .red } else { .secondary }
        context.stroke(wave, with: .linearGradient(
            Gradient(colors: [color.opacity(0), color]),
            startPoint: .zero, endPoint: CGPoint(x: size.width * 0.35, y: 0)),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
    }
}
