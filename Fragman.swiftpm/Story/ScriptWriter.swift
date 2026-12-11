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
    /// Bu çekim boyunca müzik tamamen susar (film adından önceki nefes).
    var silence = false
    /// Videonun kendi sesi tam duyulur, müzik kısılır (kahkaha, konuşma).
    var soundMoment = false
    /// Kadrajın ortalanacağı nokta (0…1, sol-alt köşe 0,0). nil ise ortadan kırpılır.
    var focus: CGPoint? = nil
    /// Videolarda klibin izin verdiği en uzun süre (vuruşa hizalarken aşılmaz).
    var maxDuration: Double? = nil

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

    /// - Parameter analysis: Fotoğraf/video analizi (kalite puanı, yüz odağı, videonun en canlı anı).
    ///   Boşsa eski davranış: eşit aralıklı seçim, ortadan kırpma, klibin ortası.
    static func makeShots(for project: TrailerProject,
                          analysis: [UUID: MediaAnalysis] = [:]) -> [Shot] {
        let l = lines(for: project)
        var shots: [Shot] = []

        func title(_ text: String, kicker: String? = nil, style: TitleCard.Style = .statement,
                   duration: Double, hit: Bool = false, riser: Bool = false) {
            shots.append(Shot(content: .title(TitleCard(kicker: kicker, text: text, style: style)),
                              duration: duration, hit: hit, riser: riser))
        }

        /// - Parameter accelerateTo: Son çekimin süresi ilkinin bu katına iner (final kurgusu hızlanır).
        func append(_ items: [MediaItem], photo: Double, video: Double, subtitle: String?,
                    accelerateTo: Double = 1, soundMoment: UUID? = nil) {
            for (index, item) in items.enumerated() {
                let url = ProjectPaths.file(item.fileName, in: project.id)
                let info = analysis[item.id]
                let sub = index == 0 ? subtitle?.nilIfBlank : nil
                // Altyazılı çekimler okunabilsin diye biraz daha uzun kalır (saniyede ~3 kelime).
                let minimum = sub.map(readingTime) ?? 0
                let f = items.count > 1 ? Double(index) / Double(items.count - 1) : 0
                let pace = 1 + (accelerateTo - 1) * f
                switch item.kind {
                case .photo:
                    shots.append(Shot(content: .photo(url), duration: max(photo * pace, minimum),
                                      subtitle: sub, focus: info?.focus))
                case .video:
                    let clipLength = item.duration ?? video
                    let isSoundMoment = item.id == soundMoment
                    // Ses anı biraz daha uzun kalsın ki kahkaha/cümle duyulsun.
                    let wanted = isSoundMoment ? max(video * pace, 3.6) : video * pace
                    let length = min(max(wanted, minimum), max(clipLength, 0.5))
                    // Analiz varsa videonun en canlı anının çevresini, yoksa ortasını al.
                    let center = info?.bestTime ?? clipLength / 2
                    let start = min(max(0, center - length / 2), max(0, clipLength - length))
                    shots.append(Shot(content: .video(url, start: start), duration: length, subtitle: sub,
                                      soundMoment: isSoundMoment, focus: info?.focus,
                                      maxDuration: max(clipLength - start, 0.5)))
                }
            }
        }

        // 1. Açılış
        shots.append(Shot(content: .black, duration: 0.6))
        title(l.opening, kicker: l.year, duration: 3.2, hit: true)
        append(pick(project.items(in: .opening), limit: 6, analysis: analysis),
               photo: 2.0, video: 3.0, subtitle: l.openingSubtitle)

        // 2. Dönüm noktası — başlık kartları kurgunun arasına serpiştirilir.
        title(l.place, kicker: l.city?.uppercased(with: turkish), duration: 2.2)
        let turning = pick(project.items(in: .turningPoint), limit: 6, analysis: analysis)
        let half = (turning.count + 1) / 2
        append(Array(turning.prefix(half)), photo: 1.9, video: 2.8, subtitle: l.turningSubtitle)
        title(l.cast, duration: 2.0)
        append(Array(turning.dropFirst(half)), photo: 1.7, video: 2.5, subtitle: nil)
        title(l.turn, duration: 2.6, hit: true)

        // 3. En mutlu an — tempo artar. En iyi videonun kendi sesi duyulur.
        let happiest = pick(project.items(in: .happiest), limit: 8, analysis: analysis)
        append(happiest, photo: 1.5, video: 2.4, subtitle: l.happiestSubtitle,
               soundMoment: soundMomentCandidate(in: happiest, analysis: analysis))

        // 4. Ders
        if let lesson = l.lessonQuote {
            title(l.lessonIntro, duration: 3.2)
            title("“\(lesson)”", duration: 3.6, hit: true)
        }

        // 5. Final — giderek hızlanan kurgu
        append(pick(project.items(in: .finale), limit: 10, analysis: analysis),
               photo: 1.0, video: 1.4, subtitle: nil, accelerateTo: 0.38)

        // 6. Nefes: gerilim sesi biter, bir an tam sessizlik ve karanlık...
        shots.append(Shot(content: .black, duration: 0.55, riser: true, silence: true))

        // 7. ...ve vuruşla film adı.
        title(l.movieTitle.uppercased(with: turkish), kicker: l.year, style: .main, duration: 4.4, hit: true)
        title(l.finalTagline, kicker: "YAKINDA", duration: 2.6)
        shots.append(Shot(content: .black, duration: 1.0))

        // Otomatik müzikte kesimler müziğin vuruşuna oturur.
        // (Kullanıcının kendi şarkısının temposu bilinmediği için orada süreler aynen kalır.)
        if project.musicFileName == nil {
            alignToBeats(&shots, beat: ScoreSynth.beatLength(for: project.template))
        }
        return shots
    }

    /// Bir altyazının rahat okunması için gereken süre.
    static func readingTime(_ text: String) -> Double {
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        return max(2.8, Double(words) / 3 + 0.8)
    }

    /// Kendi sesi duyulacak video: en yüksek puanlı, en az 2 saniyelik klip.
    static func soundMomentCandidate(in items: [MediaItem], analysis: [UUID: MediaAnalysis]) -> UUID? {
        items
            .filter { $0.kind == .video && ($0.duration ?? 0) >= 2 }
            .max { (analysis[$0.id]?.score ?? 0.5) < (analysis[$1.id]?.score ?? 0.5) }?.id
    }

    /// Çekim bitişlerini vuruş ızgarasına yuvarlar.
    ///
    /// Biriken bitiş zamanı yuvarlandığı için kayma birikmez. Vuruşlu bir başlıktan veya
    /// sessizlikten hemen önceki çekim tam vuruşta biter, diğerleri yarım vuruşta.
    static func alignToBeats(_ shots: inout [Shot], beat: Double) {
        guard beat > 0 else { return }
        let half = beat / 2
        var t = 0.0
        for i in shots.indices {
            let next = i + 1 < shots.count ? shots[i + 1] : nil
            let grid = (next?.hit == true || next?.silence == true) ? beat : half
            var end = ((t + shots[i].duration) / grid).rounded() * grid
            if end - t < half * 0.99 {
                end = ((t + half) / grid).rounded(.up) * grid
            }
            if let limit = shots[i].maxDuration, end - t > limit {
                let down = ((t + limit) / grid).rounded(.down) * grid
                end = down - t >= 0.3 ? down : t + limit
            }
            shots[i].duration = end - t
            t = end
        }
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

    /// Çok fazla medya varsa listeyi eşit parçalara böler ve her parçadan en iyi kareyi seçer.
    ///
    /// Böylece yıl boyunca dağılım korunur, ama her parçada bulanık/karanlık kare yerine
    /// en iyisi gelir; seri çekimlerin kopyaları da aynı parçaya düştüğü için elenir.
    /// Puanlar eşitse (analiz yoksa) her parçanın ilk karesi seçilir — eski davranış.
    static func pick(_ items: [MediaItem], limit: Int,
                     analysis: [UUID: MediaAnalysis] = [:]) -> [MediaItem] {
        guard items.count > limit, limit > 0 else { return items }
        return (0..<limit).map { bucket in
            let lo = bucket * items.count / limit
            let hi = max(lo + 1, (bucket + 1) * items.count / limit)
            let slice = items[lo..<hi]
            return slice.max { (analysis[$0.id]?.score ?? 0.5) < (analysis[$1.id]?.score ?? 0.5) } ?? items[lo]
        }
    }
}
