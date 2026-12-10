import Foundation

/// Fragman metnini yapay zekâya yazdırır (server/ klasöründeki servis üzerinden).
///
/// Gizlilik: Yalnızca kullanıcının yazdığı cevaplar ve her bölümdeki kare sayısı gönderilir.
/// Fotoğraf ve videolar asla cihazdan çıkmaz.
enum ScriptAI {
    // MARK: Yapılandırma
    // server/ klasöründeki servisi yayınladıktan sonra (README'ye bakın) bu iki değeri doldurun.

    /// Örn: "https://fragman-script-api.<hesabınız>.workers.dev/v1/script"
    static let endpointString = ""
    /// Sunucuda `wrangler secret put APP_TOKEN` ile verdiğiniz değer.
    static let appToken = ""

    static var endpoint: URL? { URL(string: endpointString) }
    static var isConfigured: Bool { endpoint != nil && !appToken.isEmpty }

    enum Failure: LocalizedError {
        case notConfigured
        case declined
        case rateLimited
        case server(Int)
        case network

        var errorDescription: String? {
            switch self {
            case .notConfigured: "Yapay zekâ servisi henüz ayarlanmadı."
            case .declined: "Yapay zekâ bu cevaplarla metin yazamadı. Cevapları biraz değiştirip tekrar dene."
            case .rateLimited: "Şu an çok yoğunuz. Birkaç dakika sonra tekrar dene."
            case .server(let code): "Sunucu hatası (\(code)). Biraz sonra tekrar dene."
            case .network: "İnternet bağlantısını kontrol et."
            }
        }
    }

    private struct RequestBody: Encodable {
        struct Answers: Encodable {
            let movieTitle, year, city, cast, opening, turningPoint, happiest, lesson: String
        }
        let answers: Answers
        let template: String
        let mediaCounts: [String: Int]
    }

    static func generate(for project: TrailerProject) async throws -> AIScript {
        guard let endpoint, isConfigured else { throw Failure.notConfigured }
        let a = project.answers
        let body = RequestBody(
            answers: .init(movieTitle: clip(a.movieTitle, 80), year: clip(a.year, 12), city: clip(a.city, 60),
                           cast: a.cast.phrase, opening: clip(a.opening, 240),
                           turningPoint: clip(a.turningPoint, 240), happiest: clip(a.happiest, 240),
                           lesson: clip(a.lesson, 240)),
            template: project.template.rawValue,
            mediaCounts: Dictionary(uniqueKeysWithValues: StoryAct.allCases.map {
                ($0.rawValue, project.items(in: $0).count)
            })
        )

        var request = URLRequest(url: endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(appToken, forHTTPHeaderField: "X-App-Token")
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw Failure.network
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200:
            var script = try JSONDecoder().decode(AIScript.self, from: data)
            script.lessonQuote = script.lessonQuote.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))
            return script
        case 422: throw Failure.declined
        case 429: throw Failure.rateLimited
        default: throw Failure.server(status)
        }
    }

    private static func clip(_ text: String, _ max: Int) -> String {
        String(text.trimmed.prefix(max))
    }
}
