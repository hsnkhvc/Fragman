import Foundation
import SwiftUI
import UIKit

// MARK: - Medya

enum MediaKind: String, Codable {
    case photo
    case video
}

/// Hikâyenin dört perdesi. Fragman bu sırayla kurgulanır.
enum StoryAct: String, Codable, CaseIterable, Identifiable {
    case opening
    case turningPoint
    case happiest
    case finale

    var id: String { rawValue }

    var title: String {
        switch self {
        case .opening: "Yılın Başı"
        case .turningPoint: "Dönüm Noktası"
        case .happiest: "En Mutlu An"
        case .finale: "Final"
        }
    }

    var hint: String {
        switch self {
        case .opening: "Her şeyin başladığı yer. Sakin, tanıtıcı kareler."
        case .turningPoint: "Hayatının yön değiştirdiği anlar."
        case .happiest: "Gülüşler, kutlamalar, en sevdiğin kareler."
        case .finale: "Hızlı kurgu için en güçlü kareler."
        }
    }

    var symbol: String {
        switch self {
        case .opening: "sunrise"
        case .turningPoint: "arrow.triangle.turn.up.right.diamond"
        case .happiest: "heart"
        case .finale: "sparkles"
        }
    }
}

struct MediaItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var kind: MediaKind
    var fileName: String
    var thumbName: String
    var captureDate: Date?
    var duration: Double?
    var act: StoryAct = .opening
}

// MARK: - Hikâye cevapları

enum Cast: String, Codable, CaseIterable, Identifiable {
    case solo
    case couple
    case family
    case friends

    var id: String { rawValue }

    var label: String {
        switch self {
        case .solo: "Sadece ben"
        case .couple: "İki kişi"
        case .family: "Ailem"
        case .friends: "Arkadaşlar"
        }
    }

    /// Fragmandaki başlık kartında kullanılan ifade.
    var phrase: String {
        switch self {
        case .solo: "Tek bir insan"
        case .couple: "İki insan"
        case .family: "Bir aile"
        case .friends: "Bir avuç dost"
        }
    }
}

struct StoryAnswers: Codable, Hashable {
    var movieTitle = ""
    var year = String(Calendar.current.component(.year, from: .now))
    var city = ""
    var cast: Cast = .couple
    var opening = ""
    var turningPoint = ""
    var happiest = ""
    var lesson = ""
}

// MARK: - Yapay zekâ senaryosu

/// server/ klasöründeki servisin döndürdüğü JSON ile birebir aynı alanlar.
struct AIScript: Codable, Hashable {
    var openingLine: String
    var placeLine: String
    var castLine: String
    var turnLine: String
    var lessonIntro: String
    var lessonQuote: String
    var openingSubtitle: String
    var turningSubtitle: String
    var happiestSubtitle: String
    var finalTagline: String
    var titleSuggestions: [String]
}

// MARK: - Görsel stil

enum TrailerTemplate: String, Codable, CaseIterable, Identifiable {
    case nostalgia
    case romance
    case epic
    case noir

    var id: String { rawValue }

    var name: String {
        switch self {
        case .nostalgia: "Nostalji"
        case .romance: "Romantik"
        case .epic: "Epik"
        case .noir: "Kara Film"
        }
    }

    var tagline: String {
        switch self {
        case .nostalgia: "Sıcak tonlar, film greni, eski bir yaz akşamı."
        case .romance: "Yumuşak ışık, pastel renkler, hafif bir piyano."
        case .epic: "Altın başlıklar, yüksek kontrast, gümbürdeyen davullar."
        case .noir: "Siyah-beyaz, sert gölgeler, gizemli bir hikâye."
        }
    }

    var symbol: String {
        switch self {
        case .nostalgia: "camera.filters"
        case .romance: "heart.circle"
        case .epic: "flame"
        case .noir: "moon.stars"
        }
    }

    var isPremium: Bool {
        switch self {
        case .nostalgia, .romance: false
        case .epic, .noir: true
        }
    }

    var uiAccent: UIColor {
        switch self {
        case .nostalgia: UIColor(red: 0.97, green: 0.84, blue: 0.62, alpha: 1)
        case .romance: UIColor(red: 1.00, green: 0.80, blue: 0.82, alpha: 1)
        case .epic: UIColor(red: 0.96, green: 0.77, blue: 0.36, alpha: 1)
        case .noir: UIColor(white: 0.93, alpha: 1)
        }
    }

    var accent: Color { Color(uiColor: uiAccent) }
}

enum TrailerFormat: String, Codable, CaseIterable, Identifiable {
    case vertical
    case widescreen

    var id: String { rawValue }

    var label: String {
        switch self {
        case .vertical: "Dikey 9:16"
        case .widescreen: "Sinema 16:9"
        }
    }

    var symbol: String {
        switch self {
        case .vertical: "rectangle.portrait"
        case .widescreen: "rectangle"
        }
    }

    func size(for quality: ExportQuality) -> CGSize {
        let short = CGFloat(quality.shortSide)
        let long = (short * 16 / 9).rounded()
        switch self {
        case .vertical: return CGSize(width: short, height: long)
        case .widescreen: return CGSize(width: long, height: short)
        }
    }
}

enum ExportQuality: String, Codable, CaseIterable, Identifiable {
    case hd720
    case hd1080
    case uhd4K

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hd720: "720p"
        case .hd1080: "1080p"
        case .uhd4K: "4K"
        }
    }

    var shortSide: Int {
        switch self {
        case .hd720: 720
        case .hd1080: 1080
        case .uhd4K: 2160
        }
    }

    var isPremium: Bool { self != .hd720 }
}

// MARK: - Proje

struct TrailerProject: Identifiable, Codable, Hashable {
    var id = UUID()
    var createdAt = Date()
    var answers = StoryAnswers()
    var media: [MediaItem] = []
    var template: TrailerTemplate = .nostalgia
    var format: TrailerFormat = .vertical
    var quality: ExportQuality = .hd720
    /// Kullanıcının kendi seçtiği müzik dosyası (proje klasöründe). nil ise müzik otomatik bestelenir.
    var musicFileName: String?
    var outputFileName: String?
    /// Yapay zekânın yazdığı (ve kullanıcının düzenleyebildiği) fragman metni. nil ise yerleşik metin kullanılır.
    var aiScript: AIScript?

    var displayTitle: String {
        let t = answers.movieTitle.trimmed
        return t.isEmpty ? "İsimsiz Fragman" : t
    }

    var outputURL: URL? {
        guard let name = outputFileName else { return nil }
        let url = ProjectPaths.file(name, in: id)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var coverThumbURL: URL? {
        guard let first = media.first else { return nil }
        return ProjectPaths.file(first.thumbName, in: id)
    }

    func items(in act: StoryAct) -> [MediaItem] {
        media.filter { $0.act == act }
    }

    /// Medyayı çekim tarihine göre sıralar ve dört perdeye dağıtır.
    mutating func autoAssignActs() {
        let sorted = media.enumerated().sorted { lhs, rhs in
            switch (lhs.element.captureDate, rhs.element.captureDate) {
            case let (l?, r?): return l == r ? lhs.offset < rhs.offset : l < r
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none): return lhs.offset < rhs.offset
            }
        }.map(\.element)

        let n = sorted.count
        media = sorted.enumerated().map { index, item in
            var item = item
            let f = Double(index) / Double(max(n, 1))
            switch f {
            case ..<0.25: item.act = .opening
            case ..<0.5: item.act = .turningPoint
            case ..<0.8: item.act = .happiest
            default: item.act = .finale
            }
            return item
        }
    }
}

// MARK: - Dosya yolları

enum ProjectPaths {
    static var root: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Projects", isDirectory: true)
    }

    static func directory(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func file(_ name: String, in id: UUID) -> URL {
        directory(id).appendingPathComponent(name)
    }

    static func ensureDirectory(_ id: UUID) throws {
        try FileManager.default.createDirectory(at: directory(id), withIntermediateDirectories: true)
    }
}

// MARK: - Yardımcılar

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nilIfBlank: String? { trimmed.isEmpty ? nil : trimmed }
}
