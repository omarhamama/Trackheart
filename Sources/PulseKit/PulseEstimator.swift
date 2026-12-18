import Foundation

public struct PulseEstimate: Equatable, Sendable {
    public var bpm: Double
    /// How far the rate stands out from noise. 1 is a level noise alone almost never reaches,
    /// however long or short the signal.
    public var strength: Double
}

/// Finds a pulse in the contact area of a resting fingertip.
///
/// Each beat swells the fingertip by about one step of the area reading or less, buried in jitter
/// several steps wide, so no single beat can be seen. But beats repeat: over tens of seconds they pile
/// up in the spectrum at the heart rate and at two and three times that rate, while noise spreads out.
///
/// Force would be the obvious signal, but the trackpad holds its force reading still until it has
/// changed by a gram or so. That hides the pulse and turns slow breathing into regular steps that
/// imitate one.
public enum PulseEstimator {
    public static let bpmRange = 48.0...180.0
    /// Samples per second the signal must have.
    public static let rate = 25.0

    /// Seconds per spectrum. Longer separates rates better, until the heart's own variation blurs it.
    private static let segment = 12.0
    private static let overtones = 3
    /// The most one place in the spectrum can add, so that a single stray line is not enough.
    private static let cap = 12.0
    /// Noise scores 1 on average, and at most about 1 + this / seconds. Measured on simulated noise.
    private static let noiseCeiling = 60.0

    /// - Parameter signal: evenly spaced contact area readings, `rate` per second.
    public static func estimate(_ signal: [Double]) -> PulseEstimate? {
        let length = Int(segment * rate)
        guard signal.count >= length else { return nil }

        // Average the spectra of half-overlapping segments that together cover the whole signal.
        let spare = signal.count - length
        let segments = Int((Double(spare) / Double(length / 2)).rounded()) + 1
        var spectrum: [Double] = []
        for i in 0..<segments {
            let start = segments == 1 ? spare : spare * i / (segments - 1)
            let part = prominence(flatten(signal[start..<(start + length)]))
            spectrum = spectrum.isEmpty ? part : zip(spectrum, part).map(+)
        }

        let scores = (Int(bpmRange.lowerBound)...Int(bpmRange.upperBound)).map { bpm in
            let parts = (1...overtones).map { k -> Double in
                let bin = k * bpm - Int(bpmRange.lowerBound)
                return bin < spectrum.count ? min(cap, spectrum[bin] / Double(segments)) : 0
            }
            // At half the true rate the pulse lands on the second place and leaves the first empty.
            // A real heart rate is itself the strongest part, or close to it.
            guard parts[0] >= 0.5 * parts[1] else { return 1.0 }
            // For the same reason the overtones may only add to a rate that is there itself. The
            // trackpad's own area reading ticks about 250 times a minute, and counted in full that
            // tick passes for the third overtone of a pulse of 83, or the second of one of 125.
            return parts.map { min($0, 2 * parts[0]) }.reduce(0, +) / Double(overtones)
        }
        // Skip the ends of the range: a peak there may just be the slope of something outside it.
        guard let best = scores.indices.dropFirst().dropLast().max(by: { scores[$0] < scores[$1] })
        else { return nil }
        let seconds = Double(signal.count) / rate
        return PulseEstimate(
            bpm: bpmRange.lowerBound + Double(best),
            strength: max(0, scores[best] - 1) * seconds / noiseCeiling)
    }

    /// Takes out drift and breathing, tames twitches, and fades the ends so they do not smear.
    private static func flatten(_ signal: ArraySlice<Double>) -> [Double] {
        let x = Array(signal)
        let n = x.count
        let reach = Int(0.55 * rate)
        var sums = [0.0]
        for v in x { sums.append(sums[sums.count - 1] + v) }
        var y = (0..<n).map { i in
            let (low, high) = (max(0, i - reach), min(n, i + reach + 1))
            return x[i] - (sums[high] - sums[low]) / Double(high - low)
        }
        let limit = 5 * y.map(abs).sorted()[n / 2]
        if limit > 0 { y = y.map { min(max($0, -limit), limit) } }
        return y.indices.map { i in
            y[i] * (0.5 - 0.5 * cos(2 * .pi * (Double(i) + 0.5) / Double(n)))
        }
    }

    /// Power at every whole BPM from the slowest rate to the overtones of the fastest, relative to
    /// the noise around it. Noise averages 1.
    private static func prominence(_ y: [Double]) -> [Double] {
        let top = bpmRange.upperBound * Double(overtones)
        let rates = Array(stride(from: bpmRange.lowerBound, through: top, by: 1))
        let power = rates.map { bpm in
            // Goertzel's method: the power at one frequency.
            let turn = 2 * cos(2 * .pi * bpm / 60 / rate)
            var s0 = 0.0, s1 = 0.0
            for v in y { (s0, s1) = (v + turn * s0 - s1, s0) }
            return s0 * s0 + s1 * s1 - turn * s0 * s1
        }

        // Noise is stronger at slower rates, so fit a sloped line to its logarithm near each point.
        let logRate = rates.map(log)
        let logPower = power.map { log($0 + 1e-14) }
        return power.indices.map { i in
            var n = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0
            for j in stride(from: max(0, i - 60), through: min(power.count - 1, i + 60), by: 3) {
                let (x, y) = (logRate[j], logPower[j])
                n += 1; sx += x; sy += y; sxx += x * x; sxy += x * y
            }
            let slope = (n * sxy - sx * sy) / (n * sxx - sx * sx)
            let level = (sy - slope * sx) / n + slope * logRate[i]
            // The average logarithm of noise sits 0.577 below the logarithm of its average.
            return power[i] / exp(level + 0.577)
        }
    }
}
