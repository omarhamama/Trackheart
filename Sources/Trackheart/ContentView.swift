import PulseKit
import SwiftUI

struct ContentView: View {
    let model: HeartModel
    @State private var isShowingHistory = false
    @State private var personDialog: PersonDialog?

    var body: some View {
        Group {
            if let failure = model.failure {
                ContentUnavailableView(
                    "Can't read the trackpad", systemImage: "heart.slash", description: Text(failure))
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    RateView(model: model)
                    WaveformView(model: model)
                    ForceGauge(force: model.force)
                    FooterView(isReplay: model.isReplay)
                }
                .padding(28)
            }
        }
        .frame(minWidth: 560, minHeight: 440)
        .toolbar {
            PersonMenu(model: model, dialog: $personDialog)
            SoundButton(model: model)
            Button("History", systemImage: "clock.arrow.circlepath") { isShowingHistory = true }
                .help("History")
        }
        .sheet(isPresented: $isShowingHistory) {
            HistoryView(model: model).appLanguage()
        }
        .personDialogs($personDialog, model: model)
        .historyAlert(model.history, isEnabled: !isShowingHistory)
    }
}

private struct SoundButton: View {
    let model: HeartModel

    var body: some View {
        let title: LocalizedStringKey = model.isSoundOn ? "Turn Sound Off" : "Turn Sound On"
        Button(title, systemImage: model.isSoundOn ? "speaker.wave.2" : "speaker.slash") {
            model.isSoundOn.toggle()
        }
        .help(title)
    }
}

/// The heart, the number, and one line saying what to do next.
private struct RateView: View {
    let model: HeartModel

    var body: some View {
        HStack(spacing: 20) {
            BeatingHeart(beatCount: model.beatCount, isLive: model.isLocked)
            VStack(alignment: .leading, spacing: 2) {
                RateNumber(rate: model.lastRate, isLive: model.isLocked)
                StatusLine(status: model.status, guidance: guidance)
            }
        }
    }

    private var guidance: StatusLine.Guidance? {
        guard let force = model.force else { return nil }
        if model.extraFingers { return .oneFinger }
        if force < ForceGauge.target.lowerBound { return .harder }
        if force > ForceGauge.target.upperBound { return .lighter }
        return nil
    }
}

private struct BeatingHeart: View {
    let beatCount: Int
    let isLive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 64))
            .foregroundStyle(isLive ? AnyShapeStyle(.red) : AnyShapeStyle(.quaternary))
            .keyframeAnimator(initialValue: 1.0, trigger: beatCount) { [reduceMotion] heart, scale in
                heart.scaleEffect(reduceMotion ? 1 : scale)
            } keyframes: { _ in
                CubicKeyframe(1.16, duration: 0.09)
                SpringKeyframe(1.0, duration: 0.4, spring: .snappy)
            }
            .animation(.easeOut(duration: 0.3), value: isLive)
            .accessibilityHidden(true)
    }
}

private struct RateNumber: View {
    let rate: Int?
    let isLive: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(rate.map { $0.formatted(.number.locale(.app)) } ?? "––")
                .font(.system(size: 88, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: rate)
            Text("BPM")
                .font(.title2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(isLive ? .primary : .tertiary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Heart rate")
        .accessibilityValue(rate.map { Text("\($0) beats per minute") } ?? Text("No reading yet"))
    }
}

private struct StatusLine: View {
    enum Guidance { case oneFinger, harder, lighter }

    let status: PulseStatus
    let guidance: Guidance?

    var body: some View {
        text
            .font(.title3)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            // Some translations are too long for the smallest window.
            .minimumScaleFactor(0.7)
    }

    private var text: Text {
        switch status {
        case .noFinger:
            return Text("Rest one fingertip on the trackpad and keep still")
        case .locked:
            return Text("Reading your pulse")
        case .settling:
            return hint ?? Text("Hold still…")
        case .collecting(let progress):
            let percent = progress.formatted(.percent.precision(.fractionLength(0)).locale(.app))
            return hint ?? Text("Listening… \(percent). Keep still")
        case .searching:
            return hint ?? Text("No clear pulse yet. Relax your hand, or try another finger")
        }
    }

    private var hint: Text? {
        switch guidance {
        case .oneFinger: Text("Use just one finger")
        case .harder: Text("Press a little harder")
        case .lighter: Text("Press a little lighter")
        case nil: nil
        }
    }
}

private struct FooterView: View {
    let isReplay: Bool

    var body: some View {
        HStack {
            Text(isReplay ? "Playing back a recording, not your live pulse" : "For curiosity, not for medical use")
                .foregroundStyle(isReplay ? AnyShapeStyle(.orange) : AnyShapeStyle(.tertiary))
            Spacer()
            AuthorButton()
        }
        .font(.footnote)
        .lineLimit(1)
    }
}
