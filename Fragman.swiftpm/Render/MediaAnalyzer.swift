import AVFoundation
import CoreGraphics
import Foundation
import Vision

/// Bir fotoğrafın veya videonun kalitesi ve kadrajın odağı.
struct MediaAnalysis {
    /// Yüksek olan önce seçilir. Analiz yoksa 0.5 sayılır.
    var score: Double
    /// Kadrajın ortalanacağı nokta: 0…1, sol-alt köşe (0,0) — Core Image ve Vision koordinatları.
    var focus: CGPoint?
    /// Videolarda en iyi karenin zamanı (saniye); çekim bu anın çevresinden alınır.
    var bestTime: Double?
}

/// Fragmana girecek kareleri cihaz üzerinde (Vision ile) puanlar.
///
/// - Yüzler ve yüzlerin netliği (iOS 13+)
/// - iOS 18+: Apple'ın estetik puanı; ekran görüntüsü, fiş gibi "belge" kareleri geriye düşer
/// - Yüz yoksa dikkat çeken bölge (saliency) kadraj odağı olur
///
/// Hiçbir şey telefondan çıkmaz. Bir kare analiz edilemezse sessizce atlanır.
enum MediaAnalyzer {
    /// Analiz için küçültülmüş görüntünün uzun kenarı.
    private static let analysisSize: CGFloat = 768

    static func analyze(project: TrailerProject,
                        progress: (Double) -> Void = { _ in }) async -> [UUID: MediaAnalysis] {
        var result: [UUID: MediaAnalysis] = [:]
        let items = project.media
        for (index, item) in items.enumerated() {
            if Task.isCancelled { break }
            let url = ProjectPaths.file(item.fileName, in: project.id)
            switch item.kind {
            case .photo:
                let analysis: MediaAnalysis? = autoreleasepool {
                    guard let image = ImageLoader.downsampled(url: url, maxPixel: analysisSize) else { return nil }
                    return analyze(image: image)
                }
                if let analysis { result[item.id] = analysis }
            case .video:
                if let analysis = await analyzeVideo(url: url, duration: item.duration) {
                    result[item.id] = analysis
                }
            }
            progress(Double(index + 1) / Double(max(items.count, 1)))
        }
        return result
    }

    /// Videodan birkaç kare alır, en iyisini bulur.
    private static func analyzeVideo(url: URL, duration: Double?) async -> MediaAnalysis? {
        let asset = AVURLAsset(url: url)
        let length: Double
        if let duration, duration > 0 {
            length = duration
        } else if let loaded = try? await asset.load(.duration).seconds, loaded.isFinite, loaded > 0 {
            length = loaded
        } else {
            return nil
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: analysisSize, height: analysisSize)

        let samples = length < 3 ? 2 : 5
        var best: MediaAnalysis?
        for i in 0..<samples {
            if Task.isCancelled { break }
            let seconds = length * (Double(i) + 0.5) / Double(samples)
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            guard let cg = try? await generator.image(at: time).image else { continue }
            var frame = autoreleasepool { analyze(image: cg) }
            frame.bestTime = seconds
            if best == nil || frame.score > best!.score {
                best = frame
            }
        }
        return best
    }

    /// Tek bir karenin puanı ve odağı.
    static func analyze(image: CGImage) -> MediaAnalysis {
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        let faces = VNDetectFaceCaptureQualityRequest()
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
        var requests: [VNRequest] = [faces, saliency]

        #if compiler(>=6.0)
        var aestheticsRequest: VNRequest?
        if #available(iOS 18.0, *) {
            let request = VNCalculateImageAestheticsScoresRequest()
            aestheticsRequest = request
            requests.append(request)
        }
        #endif

        try? handler.perform(requests)

        var score = 0.5

        #if compiler(>=6.0)
        if #available(iOS 18.0, *),
           let request = aestheticsRequest as? VNCalculateImageAestheticsScoresRequest,
           let observation = request.results?.first {
            // overallScore -1…1 arası.
            score = 0.5 + 0.5 * Double(observation.overallScore)
            if observation.isUtility { score -= 0.6 }
        }
        #endif

        // Yüzler: net, iyi çekilmiş bir yüz kareyi öne çıkarır.
        let faceObservations = faces.results ?? []
        var focus: CGPoint?
        if !faceObservations.isEmpty {
            let bestQuality = faceObservations.compactMap { $0.faceCaptureQuality }.max() ?? 0.3
            score += 0.1 + 0.25 * Double(bestQuality)

            // Büyük yüzlerin ortası (kalabalıkta arkadaki küçük yüzler odağı kaydırmasın).
            let largest = faceObservations.map { $0.boundingBox.width * $0.boundingBox.height }.max() ?? 0
            let main = faceObservations.filter { $0.boundingBox.width * $0.boundingBox.height >= largest * 0.3 }
            let union = main.dropFirst().reduce(main[0].boundingBox) { $0.union($1.boundingBox) }
            focus = CGPoint(x: union.midX, y: union.midY)
        } else if let objects = saliency.results?.first?.salientObjects,
                  let object = objects.max(by: { $0.confidence < $1.confidence }) {
            focus = CGPoint(x: object.boundingBox.midX, y: object.boundingBox.midY)
        }

        return MediaAnalysis(score: score, focus: focus, bestTime: nil)
    }
}
