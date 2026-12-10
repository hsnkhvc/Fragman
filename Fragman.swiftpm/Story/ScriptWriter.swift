import Foundation

/// Fragmandaki tek bir başlık kartı.
struct TitleCard: Hashable {
    enum Style: Hashable {
        /// Sakin, serif bir cümle ("Her şey değişmeye başladı.")
        case statement
        /// Filmin adı — büyük, geniş aralıklı harfler.
        case main
    }

    var kicker: String?
    var text: String
    var style: Style
}

/// Kurgudaki tek bir çekim.
struct Shot {
    enum Content {
        case black
        case title(TitleCard)
        case photo(URL)
        case video(URL, start: Double)
    }

    var content: Content
    var duration: Double
    var subtitle: String? = nil
    /// Çekim başında müzikte "gümm" vuruşu.
    var hit = false
    /// Bu çekime doğru yükselen gerilim sesi.
    var riser = false

    var isMedia: Bool {
        switch content {
        case .photo, .video: true
        case .black, .title: false
        }
    }
}

/// Kullanıcının cevaplarından ve medyasından fragman senaryosunu yazar.
///
/// Fotoğrafları sadece sıraya dizmez: klasik fragman yapısını kurar —
/// açılış, dönüm noktası, yükselen tempo, ders, hızlı final kurgu ve film adı.
enum ScriptWriter {
    static let turkish = Locale(identifier: "tr_TR")

    static func makeShots(for project: TrailerProject) -> [Shot] {
        let a = project.answers
        let year = a.year.nilIfBlank ?? "Bu yıl"
        var shots: [Shot] = []

        func title(_ text: String, kicker: String? = nil, style: TitleCard.Style = .statement,
                   duration: Double, hit: Bool = false, riser: Bool = false) {
            shots.append(Shot(content: .title(TitleCard(kicker: kicker, text: text, style: style)),
                              duration: duration, hit: hit, riser: riser))
        }

        func append(_ items: [MediaItem], photo: Double, video: Double, subtitle: String?) {
            for (index, item) in items.enumerated() {
                let url = ProjectPaths.file(item.fileName, in: project.id)
                let sub = index == 0 ? subtitle?.nilIfBlank : nil
                // Altyazılı çekimler okunabilsin diye biraz daha uzun kalır.
                let minimum = sub == nil ? 0 : 2.8
                switch item.kind {
                case .photo:
                    shots.append(Shot(content: .photo(url), duration: max(photo, minimum), subtitle: sub))
                case .video:
                    let clipLength = item.duration ?? video
                    let length = min(max(video, minimum), max(clipLength, 0.5))
                    // Klibin ortasından al: genelde en canlı kısım orasıdır.
                    let start = max(0, (clipLength - length) / 2)
                    shots.append(Shot(content: .video(url, start: start), duration: length, subtitle: sub))
                }
            }
        }

        // 1. Açılış
        shots.append(Shot(content: .black, duration: 0.6))
        title("Her şey değişmeye başladı.", kicker: year, duration: 3.2, hit: true)
        append(pick(project.items(in: .opening), limit: 6), photo: 2.0, video: 3.0, subtitle: a.opening)

        // 2. Dönüm noktası — başlık kartları kurgunun arasına serpiştirilir.
        let city = a.city.nilIfBlank?.uppercased(with: turkish)
        title("Bir şehir.", kicker: city, duration: 2.2)
        let turning = pick(project.items(in: .turningPoint), limit: 6)
        let half = (turning.count + 1) / 2
        append(Array(turning.prefix(half)), photo: 1.9, video: 2.8, subtitle: a.turningPoint)
        title("\(a.cast.phrase).", duration: 2.0)
        append(Array(turning.dropFirst(half)), photo: 1.7, video: 2.5, subtitle: nil)
        title("Ve unutulmayacak bir yıl.", duration: 2.6, hit: true)

        // 3. En mutlu an — tempo artar.
        append(pick(project.items(in: .happiest), limit: 8), photo: 1.5, video: 2.4, subtitle: a.happiest)

        // 4. Ders
        if let lesson = a.lesson.nilIfBlank {
            title("Bu yıl kendimle ilgili öğrendiğim en önemli şey…", duration: 3.2)
            title("“\(lesson)”", duration: 3.6, hit: true)
        }

        // 5. Final — hızlı kurgu
        append(pick(project.items(in: .finale), limit: 10), photo: 0.7, video: 1.2, subtitle: nil)

        // 6. Film adı
        let movieTitle = a.movieTitle.nilIfBlank ?? "Hayatımın Fragmanı"
        title(movieTitle.uppercased(with: turkish), kicker: year, style: .main, duration: 4.4, hit: true, riser: true)
        title("Sadece senin hayatında.", kicker: "YAKINDA", duration: 2.6)
        shots.append(Shot(content: .black, duration: 1.0))

        return shots
    }

    /// Soru ekranındaki canlı önizleme için fragman metinleri.
    static func previewLines(for a: StoryAnswers) -> [String] {
        let year = a.year.nilIfBlank ?? "Bu yıl"
        var lines = ["\(year): Her şey değişmeye başladı."]
        if let city = a.city.nilIfBlank {
            lines.append("\(city). Bir şehir, \(a.cast.phrase.lowercased(with: turkish)) ve unutulmayacak bir yıl.")
        } else {
            lines.append("Bir şehir, \(a.cast.phrase.lowercased(with: turkish)) ve unutulmayacak bir yıl.")
        }
        if let lesson = a.lesson.nilIfBlank {
            lines.append("Bu yıl kendimle ilgili öğrendiğim en önemli şey… “\(lesson)”")
        }
        lines.append((a.movieTitle.nilIfBlank ?? "Hayatımın Fragmanı").uppercased(with: turkish))
        return lines
    }

    static func totalDuration(of shots: [Shot]) -> Double {
        shots.reduce(0) { $0 + $1.duration }
    }

    /// Çok fazla medya varsa eşit aralıklarla seçer.
    static func pick(_ items: [MediaItem], limit: Int) -> [MediaItem] {
        guard items.count > limit, limit > 0 else { return items }
        return (0..<limit).map { items[$0 * items.count / limit] }
    }
}
