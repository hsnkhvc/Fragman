import AVFoundation
import Foundation

/// Telif derdi olmayan, fragmana özel sinematik bir müzik besteler.
///
/// Akor pedi her şablonda farklı bir duygu taşır; başlık kartlarındaki
/// "gümm" vuruşları ve film adından önceki yükselen gerilim kurguyla senkronizedir.
enum ScoreSynth {
    static let sampleRate = 44_100.0

    struct Style {
        /// MIDI nota numaraları.
        var chords: [[Int]]
        var chordLength: Double
        var padLevel: Float
        var pulse: Bool
        var bpm: Double
        var hitRoot: Int
    }

    static func style(for template: TrailerTemplate) -> Style {
        switch template {
        case .nostalgia:
            // Am – F – C – G
            Style(chords: [[45, 57, 60, 64, 69], [41, 53, 57, 60, 65], [36, 48, 55, 60, 64], [43, 55, 59, 62, 67]],
                  chordLength: 4.0, padLevel: 0.22, pulse: false, bpm: 70, hitRoot: 33)
        case .romance:
            // Fmaj7 – Em7 – Dm7 – Cmaj7
            Style(chords: [[41, 53, 57, 60, 64], [40, 52, 55, 59, 62], [38, 50, 57, 60, 65], [36, 48, 55, 59, 64]],
                  chordLength: 4.5, padLevel: 0.2, pulse: false, bpm: 64, hitRoot: 36)
        case .epic:
            // Dm – Bb – F – C
            Style(chords: [[38, 50, 57, 62, 65], [34, 46, 53, 58, 62], [41, 53, 57, 60, 65], [36, 48, 55, 60, 64]],
                  chordLength: 3.2, padLevel: 0.24, pulse: true, bpm: 90, hitRoot: 26)
        case .noir:
            // Cm – Ab – Fm – G
            Style(chords: [[36, 48, 55, 60, 63], [32, 44, 51, 56, 60], [29, 41, 53, 56, 60], [31, 43, 55, 59, 62]],
                  chordLength: 4.0, padLevel: 0.2, pulse: true, bpm: 72, hitRoot: 24)
        }
    }

    static func write(shots: [Shot], template: TrailerTemplate, to url: URL) throws {
        var starts: [Double] = []
        var t = 0.0
        for shot in shots {
            starts.append(t)
            t += shot.duration
        }
        let total = t + 0.5
        let frameCount = Int(total * sampleRate)

        guard
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)),
            let channels = buffer.floatChannelData
        else {
            throw RenderError.audioFailed
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)

        let mix = Mix(left: channels[0], right: channels[1], count: frameCount, sampleRate: sampleRate)
        mix.clear()

        let score = Self.style(for: template)
        mix.addPad(style: score, total: total)
        if score.pulse {
            mix.addPulse(from: total * 0.35, to: total - 7, bpm: score.bpm)
        }
        for (index, shot) in shots.enumerated() {
            if shot.riser { mix.addRiser(endingAt: starts[index], length: 2.6) }
            if shot.hit { mix.addHit(at: starts[index], rootMidi: score.hitRoot) }
        }
        mix.master(total: total)

        try? FileManager.default.removeItem(at: url)
        let file = try AVAudioFile(forWriting: url, settings: format.settings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buffer)
    }
}

// MARK: - Basit bir stereo karıştırıcı

private struct Mix {
    let left: UnsafeMutablePointer<Float>
    let right: UnsafeMutablePointer<Float>
    let count: Int
    let sampleRate: Double

    func clear() {
        for i in 0..<count {
            left[i] = 0
            right[i] = 0
        }
    }

    private func index(_ seconds: Double) -> Int {
        min(count, max(0, Int(seconds * sampleRate)))
    }

    private static func frequency(_ midi: Int) -> Double {
        440 * pow(2, Double(midi - 69) / 12)
    }

    /// Yavaşça açılıp kapanan, hafifçe detune edilmiş akor pedi. Fragman ilerledikçe yükselir.
    func addPad(style: ScoreSynth.Style, total: Double) {
        var k = 0
        while Double(k) * style.chordLength < total {
            let notes = style.chords[k % style.chords.count]
            let start = Double(k) * style.chordLength
            let duration = style.chordLength + 1.6
            let gain = style.padLevel / Float(notes.count)
            for note in notes {
                let f = Self.frequency(note)
                addTone(freq: f * 0.998, start: start, duration: duration, gain: gain, pan: 0.25, total: total)
                addTone(freq: f * 1.002, start: start, duration: duration, gain: gain, pan: 0.75, total: total)
            }
            k += 1
        }
    }

    private func addTone(freq: Double, start: Double, duration: Double, gain: Float, pan: Float, total: Double) {
        let i0 = index(start)
        let i1 = index(start + duration)
        guard i0 < i1 else { return }
        let w = 2 * Double.pi * freq / sampleRate
        let attack = 1.2
        let release = 1.6
        let totalSamples = total * sampleRate
        for i in i0..<i1 {
            let n = Double(i - i0)
            let t = n / sampleRate
            var env = min(1, t / attack)
            let remaining = duration - t
            if remaining < release { env *= max(0, remaining / release) }
            let build = 0.5 + 0.5 * (Double(i) / totalSamples)
            let ph = w * n
            let v = (sin(ph) + 0.22 * sin(2 * ph) + 0.08 * sin(3 * ph)) * env * build
            let s = Float(v) * gain
            left[i] += s * (1 - pan)
            right[i] += s * pan
        }
    }

    /// Kalp atışı gibi alçak davul vuruşları.
    func addPulse(from start: Double, to end: Double, bpm: Double) {
        guard end > start else { return }
        let beat = 60 / bpm
        var t = start
        var n = 0
        while t < end {
            let progress = (t - start) / (end - start)
            addKick(at: t, gain: Float(0.25 + 0.35 * progress))
            // Kalp atışı: iki vuruş bir çift.
            if n % 2 == 0 { addKick(at: t + beat * 0.28, gain: Float(0.15 + 0.2 * progress)) }
            t += beat
            n += 1
        }
    }

    private func addKick(at start: Double, gain: Float) {
        let i0 = index(start)
        let i1 = index(start + 0.45)
        var phase = 0.0
        for i in i0..<i1 {
            let t = Double(i - i0) / sampleRate
            let f = 45 + 75 * exp(-t / 0.04)
            phase += 2 * Double.pi * f / sampleRate
            let s = Float(sin(phase) * exp(-t / 0.16)) * gain
            left[i] += s
            right[i] += s
        }
    }

    /// Fragmanların meşhur "BRAAAM" vuruşu.
    func addHit(at start: Double, rootMidi: Int) {
        let f = Self.frequency(rootMidi)
        let i0 = index(start)
        let i1 = index(start + 3.8)
        var noiseLP = 0.0
        for i in i0..<i1 {
            let t = Double(i - i0) / sampleRate
            let env = min(1, t / 0.008) * exp(-t / 1.3)
            var v = 0.0
            for h in 1...7 {
                let hd = Double(h)
                v += sin(2 * Double.pi * f * hd * t + hd) / hd * exp(-t * hd * 0.3)
            }
            v += 0.9 * sin(2 * Double.pi * (f / 2) * t)
            noiseLP += 0.15 * (Double.random(in: -1...1) - noiseLP)
            v += noiseLP * exp(-t / 0.12) * 1.5
            let l = Float(v * env * 0.22)
            left[i] += l
            right[i] += l * 0.96
        }
    }

    /// Film adından önce yükselen gerilim.
    func addRiser(endingAt end: Double, length: Double) {
        let start = max(0, end - length)
        let i0 = index(start)
        let i1 = index(end)
        guard i0 < i1 else { return }
        let span = Double(i1 - i0)
        var lp = 0.0
        var phase = 0.0
        for i in i0..<i1 {
            let x = Double(i - i0) / span
            let alpha = 0.01 + 0.45 * x * x
            lp += alpha * (Double.random(in: -1...1) - lp)
            phase += 2 * Double.pi * (180 + 900 * x * x) / sampleRate
            let amp = pow(x, 2.4)
            let v = (lp * 0.9 + sin(phase) * 0.25) * amp * 0.35
            left[i] += Float(v)
            right[i] += Float(v * 0.9)
        }
    }

    /// Giriş/çıkış fade'i ve yumuşak sınırlayıcı.
    func master(total: Double) {
        let fadeIn = 0.6 * sampleRate
        let fadeOutStart = Double(count) - 2.8 * sampleRate
        for i in 0..<count {
            var g = 1.0
            let d = Double(i)
            if d < fadeIn { g = d / fadeIn }
            if d > fadeOutStart { g *= max(0, 1 - (d - fadeOutStart) / (2.8 * sampleRate)) }
            left[i] = Float(tanh(Double(left[i]) * 1.4) * g * 0.9)
            right[i] = Float(tanh(Double(right[i]) * 1.4) * g * 0.9)
        }
    }
}
