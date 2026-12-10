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

    /// Ekrana çıkacak metinler: yapay zekâ yazdıysa onunkiler, yoksa yerleşik şablon.
    struct Lines {
        var opening: String
        var place: String
        var cast: String
        var turn: String
        var lessonIntro: String
        var lessonQuote: String?
        var openingSubtitle: String?
        var turningSubtitle: String?
        var happiestSubtitle: String?
        var finalTagline: String
        var movieTitle: String
        var year: String
        var city: String?
    }

    static func lines(for project: TrailerProject) -> Lines {
        let a = project.answers
        let ai = project.aiScript
        func pick(_ aiValue: String?, _ fallback: String) -> String {
            aiValue?.nilIfBlank ?? fallback
        }
        return Lines(
            opening: pick(ai?.openingLine, "Her şey değişmeye başladı."),
            place: pick(ai?.placeLine, "Bir şehir."),
            cast: pick(ai?.castLine, "\(a.cast.phrase)."),
            turn: pick(ai?.turnLine, "Ve unutulmayacak bir yıl."),
            lessonIntro: pick(ai?.lessonIntro, "Bu yıl kendimle ilgili öğrendiğim en önemli şey…"),
            lessonQuote: ai?.lessonQuote.nilIfBlank ?? a.lesson.nilIfBlank,
            openingSubtitle: ai?.openingSubtitle.nilIfBlank ?? a.opening.nilIfBlank,
            turningSubtitle: ai?.turningSubtitle.nilIfBlank ?? a.turningPoint.nilIfBlank,
            happiestSubtitle: ai?.happiestSubtitle.nilIfBlank ?? a.happiest.nilIfBlank,
            finalTagline: pick(ai?.finalTagline, "Sadece senin hayatında."),
            movieTitle: a.movieTitle.nilIfBlank ?? "Hayatımın Fragmanı",
            year: a.year.nilIfBlank ?? "Bu yıl",
            city: a.city.nilIfBlank
        )
    }

    static func makeShots(for project: TrailerProject) -> [Shot] {
        let l = lines(for: project)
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
        title(l.opening, kicker: l.year, duration: 3.2, hit: true)
        append(pick(project.items(in: .opening), limit: 6), photo: 2.0, video: 3.0, subtitle: l.openingSubtitle)

        // 2. Dönüm noktası — başlık kartları kurgunun arasına serpiştirilir.
        title(l.place, kicker: l.city?.uppercased(with: turkish), duration: 2.2)
        let turning = pick(project.items(in: .turningPoint), limit: 6)
        let half = (turning.count + 1) / 2
        append(Array(turning.prefix(half)), photo: 1.9, video: 2.8, subtitle: l.turningSubtitle)
        title(l.cast, duration: 2.0)
        append(Array(turning.dropFirst(half)), photo: 1.7, video: 2.5, subtitle: nil)
        title(l.turn, duration: 2.6, hit: true)

        // 3. En mutlu an — tempo artar.
        append(pick(project.items(in: .happiest), limit: 8), photo: 1.5, video: 2.4, subtitle: l.happiestSubtitle)

        // 4. Ders
        if let lesson = l.lessonQuote {
            title(l.lessonIntro, duration: 3.2)
            title("“\(lesson)”", duration: 3.6, hit: true)
        }

        // 5. Final — hızlı kurgu
        append(pick(project.items(in: .finale), limit: 10), photo: 0.7, video: 1.2, subtitle: nil)

        // 6. Film adı
        title(l.movieTitle.uppercased(with: turkish), kicker: l.year, style: .main, duration: 4.4, hit: true, riser: true)
        title(l.finalTagline, kicker: "YAKINDA", duration: 2.6)
        shots.append(Shot(content: .black, duration: 1.0))

        return shots
    }

    /// Soru ekranındaki canlı önizleme için fragman metinleri.
    static func previewLines(for project: TrailerProject) -> [String] {
        let l = lines(for: project)
        var result = ["\(l.year): \(l.opening)"]
        result.append([l.city.map { "\($0)." }, l.place, l.cast, l.turn].compactMap { $0 }.joined(separator: " "))
        if let lesson = l.lessonQuote {
            result.append("\(l.lessonIntro) “\(lesson)”")
        }
        result.append(l.movieTitle.uppercased(with: turkish))
        result.append("Yakında. \(l.finalTagline)")
        return result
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
