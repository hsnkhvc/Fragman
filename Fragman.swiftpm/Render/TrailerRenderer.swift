import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UIKit

enum RenderError: LocalizedError {
    case writerFailed(String)
    case noVideoTrack
    case audioFailed
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .writerFailed(let detail): "Video yazılamadı. \(detail)"
        case .noVideoTrack: "Videolardan biri okunamadı."
        case .audioFailed: "Müzik oluşturulamadı."
        case .exportFailed(let detail): "Fragman dışa aktarılamadı. \(detail)"
        }
    }
}

/// Senaryodaki çekimleri kare kare çizip MP4 fragmana dönüştürür.
///
/// Akış: ScriptWriter → kareler (Core Image + AVAssetWriter) → müzik (ScoreSynth
/// veya kullanıcının dosyası) → birleştirme (AVAssetExportSession).
final class TrailerRenderer {
    private let gpuContext = CIContext(options: [.cacheIntermediates: false])
    /// Arka planda iOS GPU'ya izin vermez; o sırada kareler CPU ile (daha yavaş) çizilir.
    private lazy var cpuContext = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])
    private var ciContext: CIContext { AppActivity.isInBackground ? cpuContext : gpuContext }
    private let fps: Int32 = 30

    /// Fragmanı üretir ve çıktı dosyasının adını döndürür (proje klasörü içinde).
    func render(project: TrailerProject, watermark: Bool,
                progress: @escaping (Double) -> Void) async throws -> String {
        // Kareleri puanla: en iyi kareler seçilir, kadraj yüzlere göre kurulur.
        let analysis = await MediaAnalyzer.analyze(project: project) { p in progress(p * 0.08) }
        try Task.checkCancellation()

        let shots = ScriptWriter.makeShots(for: project, analysis: analysis)
        let directory = ProjectPaths.directory(project.id)
        let videoURL = directory.appendingPathComponent("render-video.mov")
        let scoreURL = directory.appendingPathComponent("render-score.caf")
        let effectsURL = directory.appendingPathComponent("render-effects.caf")
        let outputName = "Fragman-\(Int(Date().timeIntervalSince1970)).mp4"
        let outputURL = directory.appendingPathComponent(outputName)

        for url in [videoURL, scoreURL, effectsURL, outputURL] {
            try? FileManager.default.removeItem(at: url)
        }
        defer {
            try? FileManager.default.removeItem(at: videoURL)
            try? FileManager.default.removeItem(at: scoreURL)
            try? FileManager.default.removeItem(at: effectsURL)
        }

        let size = project.format.size(for: project.quality)
        try await writeVideo(shots: shots, size: size, template: project.template,
                             format: project.format, watermark: watermark, to: videoURL) { p in
            progress(0.08 + p * 0.77)
        }
        try Task.checkCancellation()

        let music: URL
        var effects: URL?
        let userSong = project.musicFileName.map { ProjectPaths.file($0, in: project.id) }
        if let userSong, FileManager.default.fileExists(atPath: userSong.path) {
            music = userSong
            // Kullanıcının şarkısının üstüne de vuruşlar ve gerilim sesi gelsin.
            if (try? ScoreSynth.write(shots: shots, template: project.template, to: effectsURL,
                                      effectsOnly: true)) != nil {
                effects = effectsURL
            }
        } else {
            try ScoreSynth.write(shots: shots, template: project.template, to: scoreURL)
            music = scoreURL
        }
        progress(0.9)

        try await Muxer.combine(video: videoURL, music: music, effects: effects,
                                plan: AudioPlan(shots: shots), to: outputURL)
        progress(1)
        return outputName
    }

    // MARK: - Video

    private enum Prepared {
        case black
        case title(CIImage)
        case still(CIImage, focus: CGPoint?)
        case video(VideoFrameSource, focus: CGPoint?)
    }

    private func writeVideo(shots: [Shot], size: CGSize, template: TrailerTemplate, format: TrailerFormat,
                            watermark: Bool, to url: URL, progress: (Double) -> Void) async throws {
        let width = Int(size.width)
        let height = Int(size.height)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: width * height * 8,
            ],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        guard writer.canAdd(input) else { throw RenderError.writerFailed("Girdi eklenemedi.") }
        writer.add(input)
        guard writer.startWriting() else {
            throw RenderError.writerFailed(writer.error?.localizedDescription ?? "")
        }
        writer.startSession(atSourceTime: .zero)

        let canvas = CGRect(origin: .zero, size: size)
        let look = Look(template: template, canvas: canvas)
        let black = CIImage(color: .black).cropped(to: canvas)
        let watermarkImage = watermark ? TextOverlay.watermark(size: size) : nil

        // Sinema formatında 2.39:1 siyah bantlar.
        var letterbox: CIImage?
        var subtitleInset = size.height * 0.12
        if format == .widescreen {
            let barHeight = ((size.height - size.width / 2.39) / 2).rounded()
            let bars = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: size.width, height: barHeight))
                .composited(over: CIImage(color: .black)
                    .cropped(to: CGRect(x: 0, y: size.height - barHeight, width: size.width, height: barHeight)))
            letterbox = bars
            subtitleInset = barHeight + size.height * 0.05
        }

        let totalFrames = shots.reduce(0) { $0 + frameCount($1) }
        var written: Int64 = 0
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        for (shotIndex, shot) in shots.enumerated() {
            try Task.checkCancellation()
            let prepared = try await prepare(shot, size: size, template: template)
            let subtitle = shot.subtitle.map { TextOverlay.subtitle($0, size: size, bottomInset: subtitleInset) }
            let frames = frameCount(shot)

            for frame in 0..<frames {
                while !input.isReadyForMoreMediaData {
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
                let ok: Bool = autoreleasepool {
                    let local = Double(frame) / Double(fps)
                    let p = frames > 1 ? Double(frame) / Double(frames - 1) : 0
                    var image = compose(prepared, shotIndex: shotIndex, local: local, progress: p,
                                        frame: Int(written), canvas: canvas, look: look, black: black)
                    if let subtitle {
                        // Altyazı yavaşça belirir.
                        image = fade(subtitle, by: min(1, local / 0.4)).composited(over: image)
                    }
                    if let letterbox { image = letterbox.composited(over: image) }
                    if let watermarkImage { image = watermarkImage.composited(over: image) }
                    if !shot.isMedia {
                        image = fade(image, by: edgeFade(local: local, duration: shot.duration, edge: 0.4))
                    }
                    image = image.composited(over: black).cropped(to: canvas)

                    guard let pool = adaptor.pixelBufferPool else { return false }
                    var buffer: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                    guard let buffer else { return false }
                    ciContext.render(image, to: buffer, bounds: canvas, colorSpace: colorSpace)
                    return adaptor.append(buffer, withPresentationTime: CMTime(value: written, timescale: fps))
                }
                guard ok else {
                    throw RenderError.writerFailed(writer.error?.localizedDescription ?? "")
                }
                written += 1
                if written % 8 == 0 { progress(Double(written) / Double(max(totalFrames, 1))) }
            }
        }

        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw RenderError.writerFailed(writer.error?.localizedDescription ?? "")
        }
    }

    private func frameCount(_ shot: Shot) -> Int {
        max(1, Int((shot.duration * Double(fps)).rounded()))
    }

    private func prepare(_ shot: Shot, size: CGSize, template: TrailerTemplate) async throws -> Prepared {
        switch shot.content {
        case .black:
            return .black
        case .title(let card):
            return .title(TextOverlay.titleCard(card, size: size, template: template))
        case .photo(let url):
            let maxPixel = max(size.width, size.height) * 1.6
            guard let image = ImageLoader.downsampled(url: url, maxPixel: maxPixel) else { return .black }
            return .still(CIImage(cgImage: image), focus: shot.focus)
        case .video(let url, let start):
            let source = try await VideoFrameSource.make(url: url, start: start, duration: shot.duration)
            return .video(source, focus: shot.focus)
        }
    }

    private func compose(_ prepared: Prepared, shotIndex: Int, local: Double, progress p: Double,
                         frame: Int, canvas: CGRect, look: Look, black: CIImage) -> CIImage {
        switch prepared {
        case .black:
            return black

        case .title(let card):
            // Başlık çok yavaş büyür: klasik fragman hissi.
            let scale = 1 + 0.06 * p
            let center = CGPoint(x: canvas.midX, y: canvas.midY)
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -center.x, y: -center.y)
            return card.transformed(by: transform).composited(over: black)

        case .still(let image, let focus):
            // Ken Burns: dönüşümlü yakınlaşma/uzaklaşma ve yavaş kaydırma.
            // Yüz/odak bulunduysa kadraj ona kilitlenir; yakınlaşma yüze doğru olur.
            let e = ease(p)
            let zoomIn = shotIndex % 2 == 0
            let zoom = zoomIn ? 1.04 + 0.12 * e : 1.16 - 0.12 * e
            let direction: CGFloat = shotIndex % 3 == 0 ? 1 : -1
            let pan = CGPoint(x: direction * (-0.5 + e), y: shotIndex % 4 == 1 ? (0.4 - 0.8 * e) : 0)
            let framed = aspectFill(image, canvas: canvas, zoom: zoom, pan: pan, focus: focus, focusAmount: 0.8)
            return look.grade(framed, frame: frame)

        case .video(let source, let focus):
            guard let image = source.frame(at: local) else { return black }
            let framed = aspectFill(image, canvas: canvas, zoom: 1 + 0.04 * p, pan: .zero,
                                    focus: focus, focusAmount: 1)
            return look.grade(framed, frame: frame)
        }
    }

    /// - Parameters:
    ///   - focus: Kadraj ortasına gelmesi istenen nokta (0…1, sol-alt köşe 0,0).
    ///   - focusAmount: 0 = sadece `pan`, 1 = tam odak. Görüntü kenarı hiçbir zaman kadraja girmez.
    private func aspectFill(_ image: CIImage, canvas: CGRect, zoom: CGFloat, pan: CGPoint,
                            focus: CGPoint? = nil, focusAmount: CGFloat = 0) -> CIImage {
        let e = image.extent
        guard e.width > 0, e.height > 0 else { return image }
        let scale = max(canvas.width / e.width, canvas.height / e.height) * zoom
        let w = e.width * scale
        let h = e.height * scale
        let extraX = w - canvas.width
        let extraY = h - canvas.height
        var tx = -extraX / 2 + pan.x * extraX / 2
        var ty = -extraY / 2 + pan.y * extraY / 2
        if let focus, focusAmount > 0 {
            let fx = min(0, max(-extraX, canvas.width / 2 - focus.x * w))
            let fy = min(0, max(-extraY, canvas.height / 2 - focus.y * h))
            tx += (fx - tx) * focusAmount
            ty += (fy - ty) * focusAmount
        }
        return image
            .transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: tx, y: ty))
            .cropped(to: canvas)
    }

    private func ease(_ x: Double) -> CGFloat {
        CGFloat(x * x * (3 - 2 * x))
    }

    private func edgeFade(local: Double, duration: Double, edge: Double) -> Double {
        let fadeIn = min(1, local / edge)
        let fadeOut = min(1, max(0, duration - local) / edge)
        return min(fadeIn, fadeOut)
    }

    /// RGB kanallarını çarparak siyaha doğru karartır.
    private func fade(_ image: CIImage, by amount: Double) -> CIImage {
        guard amount < 0.999 else { return image }
        let a = CGFloat(max(0, amount))
        let filter = CIFilter.colorMatrix()
        filter.inputImage = image
        filter.rVector = CIVector(x: a, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: a, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: a, w: 0)
        filter.aVector = CIVector(x: 0, y: 0, z: 0, w: a)
        return filter.outputImage ?? image
    }
}

// MARK: - Renk düzenleme ("look")

private struct Look {
    let template: TrailerTemplate
    let canvas: CGRect

    struct Params {
        var gains: (r: CGFloat, g: CGFloat, b: CGFloat)
        var lift: CGFloat
        var saturation: Float
        var contrast: Float
        var sepia: Float
        var vignette: Float
        var grain: CGFloat
    }

    var params: Params {
        switch template {
        case .nostalgia:
            Params(gains: (1.06, 1.0, 0.88), lift: 0.03, saturation: 0.82, contrast: 1.05,
                   sepia: 0.25, vignette: 0.9, grain: 0.10)
        case .romance:
            Params(gains: (1.05, 0.99, 0.96), lift: 0.04, saturation: 0.95, contrast: 0.94,
                   sepia: 0, vignette: 0.5, grain: 0.04)
        case .epic:
            Params(gains: (1.02, 1.0, 1.05), lift: 0.0, saturation: 0.85, contrast: 1.22,
                   sepia: 0, vignette: 1.0, grain: 0.05)
        case .noir:
            Params(gains: (1, 1, 1), lift: 0.0, saturation: 0, contrast: 1.35,
                   sepia: 0, vignette: 1.1, grain: 0.14)
        }
    }

    func grade(_ image: CIImage, frame: Int) -> CIImage {
        let p = params
        var out = image

        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = out
        matrix.rVector = CIVector(x: p.gains.r, y: 0, z: 0, w: 0)
        matrix.gVector = CIVector(x: 0, y: p.gains.g, z: 0, w: 0)
        matrix.bVector = CIVector(x: 0, y: 0, z: p.gains.b, w: 0)
        matrix.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        matrix.biasVector = CIVector(x: p.lift, y: p.lift, z: p.lift, w: 0)
        out = matrix.outputImage ?? out

        let controls = CIFilter.colorControls()
        controls.inputImage = out
        controls.saturation = p.saturation
        controls.contrast = p.contrast
        controls.brightness = 0
        out = controls.outputImage ?? out

        if p.sepia > 0 {
            let sepia = CIFilter.sepiaTone()
            sepia.inputImage = out
            sepia.intensity = p.sepia
            out = sepia.outputImage ?? out
        }

        if p.vignette > 0 {
            let vignette = CIFilter.vignetteEffect()
            vignette.inputImage = out
            vignette.center = CGPoint(x: canvas.midX, y: canvas.midY)
            vignette.radius = Float(hypot(canvas.width, canvas.height) / 2 * 0.75)
            vignette.intensity = p.vignette
            vignette.falloff = 0.6
            out = vignette.outputImage ?? out
        }

        if p.grain > 0, let noise = CIFilter.randomGenerator().outputImage {
            // Her karede farklı bir bölge: canlı film greni.
            let offset = CGFloat((frame * 7919) % 2048)
            let k = p.grain * 2
            let grey = CIFilter.colorMatrix()
            grey.inputImage = noise.transformed(by: CGAffineTransform(translationX: -offset, y: -offset * 0.7))
            grey.rVector = CIVector(x: 0, y: k, z: 0, w: 0)
            grey.gVector = CIVector(x: 0, y: k, z: 0, w: 0)
            grey.bVector = CIVector(x: 0, y: k, z: 0, w: 0)
            grey.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            grey.biasVector = CIVector(x: 0.5 - k / 2, y: 0.5 - k / 2, z: 0.5 - k / 2, w: 1)
            if let grain = grey.outputImage?.cropped(to: canvas) {
                let blend = CIFilter.softLightBlendMode()
                blend.inputImage = grain
                blend.backgroundImage = out
                out = blend.outputImage ?? out
            }
        }

        return out.cropped(to: canvas)
    }
}

// MARK: - Video kareleri

/// Bir video klibin karelerini sırayla okur.
final class VideoFrameSource {
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private let orientation: CGImagePropertyOrientation
    private let start: Double
    private var current: CIImage?
    private var pending: CMSampleBuffer?

    private init(reader: AVAssetReader, output: AVAssetReaderTrackOutput,
                 orientation: CGImagePropertyOrientation, start: Double) {
        self.reader = reader
        self.output = output
        self.orientation = orientation
        self.start = start
    }

    deinit {
        if reader.status == .reading { reader.cancelReading() }
    }

    static func make(url: URL, start: Double, duration: Double) async throws -> VideoFrameSource {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw RenderError.noVideoTrack
        }
        let transform = try await track.load(.preferredTransform)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw RenderError.noVideoTrack }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                       duration: CMTime(seconds: duration + 0.3, preferredTimescale: 600))
        guard reader.startReading() else { throw RenderError.noVideoTrack }
        return VideoFrameSource(reader: reader, output: output,
                                orientation: Self.orientation(for: transform), start: start)
    }

    /// Klibin başından `local` saniye sonraki kare.
    func frame(at local: Double) -> CIImage? {
        let target = start + local + 0.001
        while true {
            if pending == nil {
                pending = output.copyNextSampleBuffer()
                if pending == nil { return current }
            }
            guard let sample = pending else { return current }
            let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            if pts <= target || current == nil {
                if let pixelBuffer = CMSampleBufferGetImageBuffer(sample) {
                    let image = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
                    current = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX,
                                                                      y: -image.extent.minY))
                }
                pending = nil
                if pts > target { return current }
            } else {
                return current
            }
        }
    }

    private static func orientation(for t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a, t.b, t.c, t.d) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }
}

// MARK: - Ses + görüntü birleştirme

/// Ses kurgusu: videoların kendi sesleri, müziğin kısılacağı ve susacağı anlar.
struct AudioPlan {
    struct Clip {
        var url: URL
        var sourceStart: Double
        var at: Double
        var duration: Double
        var volume: Float
    }

    struct Span {
        var start: Double
        var end: Double
    }

    var clips: [Clip] = []
    /// Videonun kendi sesi öne çıkar, müzik kısılır.
    var ducks: [Span] = []
    /// Müzik tamamen susar (film adından önceki nefes).
    var silences: [Span] = []

    init(shots: [Shot]) {
        var t = 0.0
        for shot in shots {
            // Çok kısa (final kurgusu) kliplerin sesi kesik kesik duyulur; onlar sessiz kalır.
            if case .video(let url, let start) = shot.content, shot.duration >= 1.0 || shot.soundMoment {
                clips.append(Clip(url: url, sourceStart: start, at: t, duration: shot.duration,
                                  volume: shot.soundMoment ? 1.0 : 0.15))
                if shot.soundMoment { ducks.append(Span(start: t, end: t + shot.duration)) }
            }
            if shot.silence { silences.append(Span(start: t, end: t + shot.duration)) }
            t += shot.duration
        }
    }
}

/// Zaman içinde ses seviyesi; AVAudioMix rampalarına dönüştürülür.
private struct VolumeEnvelope {
    private var points: [(time: Double, volume: Float)]

    init(initial: Float) {
        points = [(0, initial)]
    }

    /// `start`…`end` arası `level` seviyesine iner, `ramp` süresinde geçiş yapar, sonra `base`e döner.
    mutating func dip(start: Double, end: Double, level: Float, ramp: Double, base: Float = 1) {
        guard end > start else { return }
        points += [(max(0, start - ramp), base), (start, level), (end, level), (end + ramp, base)]
    }

    mutating func fadeOut(endingAt end: Double, length: Double) {
        guard end > length else { return }
        points += [(end - length, 1), (end, 0)]
    }

    func parameters(for track: AVCompositionTrack) -> AVMutableAudioMixInputParameters {
        let params = AVMutableAudioMixInputParameters(track: track)
        var cleaned: [(time: Double, volume: Float)] = []
        for point in points.sorted(by: { $0.time < $1.time }) {
            if let last = cleaned.last, point.time <= last.time + 0.001 { continue }
            cleaned.append(point)
        }
        for (a, b) in zip(cleaned, cleaned.dropFirst()) {
            let range = CMTimeRange(start: CMTime(seconds: a.time, preferredTimescale: 600),
                                    end: CMTime(seconds: b.time, preferredTimescale: 600))
            params.setVolumeRamp(fromStartVolume: a.volume, toEndVolume: b.volume, timeRange: range)
        }
        return params
    }
}

enum Muxer {
    /// - Parameters:
    ///   - music: Otomatik müzik ya da kullanıcının şarkısı.
    ///   - effects: Şarkının üstüne eklenecek vuruşlar/gerilim sesi (sadece kullanıcı şarkısında).
    ///   - plan: Videoların kendi sesleri ve müziğin kısılacağı/susacağı anlar.
    static func combine(video: URL, music: URL, effects: URL?, plan: AudioPlan, to output: URL) async throws {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: video)

        let duration = try await videoAsset.load(.duration)
        guard
            let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
            let compVideo = composition.addMutableTrack(withMediaType: .video,
                                                        preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw RenderError.noVideoTrack }
        try compVideo.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)

        var mixParams: [AVMutableAudioMixInputParameters] = []

        // 1. Müzik: ses anlarında kısılır, sessizlikte susar, sonda yumuşakça biter.
        if let added = try await addAudio(music, to: composition, limit: duration) {
            let (track, length) = added
            var envelope = VolumeEnvelope(initial: 1)
            for span in plan.ducks {
                envelope.dip(start: span.start, end: span.end, level: 0.22, ramp: 0.3)
            }
            for span in plan.silences {
                envelope.dip(start: span.start, end: span.end, level: 0, ramp: 0.04)
            }
            envelope.fadeOut(endingAt: length, length: 2.5)
            mixParams.append(envelope.parameters(for: track))
        }

        // 2. Kullanıcı şarkısının üstüne vuruşlar ve gerilim sesi.
        if let effects, let added = try? await addAudio(effects, to: composition, limit: duration) {
            let params = AVMutableAudioMixInputParameters(track: added.0)
            params.setVolume(0.85, at: .zero)
            mixParams.append(params)
        }

        // 3. Videoların kendi sesleri (kahkaha, konuşma, ortam sesi).
        if !plan.clips.isEmpty,
           let clipTrack = composition.addMutableTrack(withMediaType: .audio,
                                                       preferredTrackID: kCMPersistentTrackID_Invalid) {
            var envelope = VolumeEnvelope(initial: 0)
            var cursor = CMTime.zero
            var added = false
            for clip in plan.clips {
                let asset = AVURLAsset(url: clip.url)
                guard
                    let source = try? await asset.loadTracks(withMediaType: .audio).first,
                    let assetDuration = try? await asset.load(.duration)
                else { continue }
                let sourceStart = CMTime(seconds: clip.sourceStart, preferredTimescale: 600)
                let at = CMTimeMaximum(CMTime(seconds: clip.at, preferredTimescale: 600), cursor)
                let length = CMTimeMinimum(CMTimeMinimum(CMTime(seconds: clip.duration, preferredTimescale: 600),
                                                         assetDuration - sourceStart),
                                           duration - at)
                guard length.seconds > 0.2 else { continue }
                do {
                    if at > cursor {
                        clipTrack.insertEmptyTimeRange(CMTimeRange(start: cursor, end: at))
                    }
                    try clipTrack.insertTimeRange(CMTimeRange(start: sourceStart, duration: length),
                                                  of: source, at: at)
                } catch {
                    continue
                }
                cursor = at + length
                added = true
                let fade = min(0.08, length.seconds / 4)
                envelope.dip(start: at.seconds + fade, end: at.seconds + length.seconds - fade,
                             level: clip.volume, ramp: fade, base: 0)
            }
            if added {
                mixParams.append(envelope.parameters(for: clipTrack))
            } else {
                composition.removeTrack(clipTrack)
            }
        }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = mixParams

        guard let exporter = AVAssetExportSession(asset: composition,
                                                  presetName: AVAssetExportPresetHighestQuality) else {
            throw RenderError.exportFailed("")
        }
        exporter.outputURL = output
        exporter.outputFileType = .mp4
        exporter.audioMix = audioMix
        exporter.shouldOptimizeForNetworkUse = true
        await exporter.export()
        guard exporter.status == .completed else {
            throw RenderError.exportFailed(exporter.error?.localizedDescription ?? "")
        }
    }

    /// Bir ses dosyasını baştan, en fazla `limit` kadar ekler. Ses yoksa nil.
    private static func addAudio(_ url: URL, to composition: AVMutableComposition,
                                 limit: CMTime) async throws -> (AVMutableCompositionTrack, Double)? {
        let asset = AVURLAsset(url: url)
        guard
            let source = try await asset.loadTracks(withMediaType: .audio).first,
            let track = composition.addMutableTrack(withMediaType: .audio,
                                                    preferredTrackID: kCMPersistentTrackID_Invalid)
        else { return nil }
        let length = CMTimeMinimum(limit, try await asset.load(.duration))
        try track.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: source, at: .zero)
        return (track, length.seconds)
    }
}

// MARK: - Görsel yükleme

enum ImageLoader {
    /// Büyük fotoğrafları (48 MP HEIC gibi) yönünü düzelterek küçültür.
    static func downsampled(url: URL, maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return downsampled(source: source, maxPixel: maxPixel)
    }

    static func downsampled(data: Data, maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return downsampled(source: source, maxPixel: maxPixel)
    }

    private static func downsampled(source: CGImageSource, maxPixel: CGFloat) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxPixel),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// EXIF'teki çekim tarihi.
    static func captureDate(data: Data) -> Date? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
            let string = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: string)
    }
}
