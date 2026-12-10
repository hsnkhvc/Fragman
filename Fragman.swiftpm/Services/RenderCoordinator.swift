import BackgroundTasks
import Foundation
import Observation
import UIKit

/// Fragman üretimini ekranlardan bağımsız yürütür.
///
/// Kullanıcı ekrandan çıksa, başka bir fragmana baksa ya da uygulamayı arka plana
/// alsa bile iş devam eder; bittiğinde proje kaydedilir.
@Observable
final class RenderCoordinator {
    enum Status: Equatable {
        case rendering(Double)
        case finished(URL)
        case failed(String)
    }

    private(set) var jobs: [UUID: Status] = [:]
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]

    func status(for id: UUID) -> Status? { jobs[id] }

    func progress(for id: UUID) -> Double? {
        if case .rendering(let p)? = jobs[id] { return p }
        return nil
    }

    /// Üretimi başlatır. `onSuccess`, ekran kapanmış olsa bile ana iş parçacığında çağrılır.
    @MainActor
    func start(project: TrailerProject, watermark: Bool, onSuccess: @escaping @MainActor (String) -> Void) {
        guard tasks[project.id] == nil else { return }
        let id = project.id
        jobs[id] = .rendering(0)

        let session = BackgroundRenderSession(title: project.displayTitle)
        session.begin { [weak self] in
            // iOS arka plan süresini bitirdi: işi temizce durdur.
            self?.tasks[id]?.cancel()
        }

        tasks[id] = Task { @MainActor [weak self] in
            let renderer = TrailerRenderer()
            do {
                let name = try await renderer.render(project: project, watermark: watermark) { value in
                    Task { @MainActor in
                        guard let self, case .rendering? = self.jobs[id] else { return }
                        self.jobs[id] = .rendering(value)
                        session.update(progress: value)
                    }
                }
                onSuccess(name)
                self?.jobs[id] = .finished(ProjectPaths.file(name, in: id))
                session.end(success: true)
            } catch {
                let message = session.expired
                    ? "Uygulama uzun süre arka planda kaldığı için iOS üretimi durdurdu. Tekrar dene ve bitene kadar uygulamayı açık tut."
                    : (error is CancellationError ? "Üretim iptal edildi." : error.localizedDescription)
                self?.jobs[id] = .failed(message)
                session.end(success: false)
            }
            self?.tasks[id] = nil
        }
    }

    @MainActor
    func cancel(_ id: UUID) {
        tasks[id]?.cancel()
    }

    /// Bitmiş/başarısız bir işin durumunu temizler (yeniden denemek için).
    @MainActor
    func clear(_ id: UUID) {
        guard tasks[id] == nil else { return }
        jobs[id] = nil
    }
}

// MARK: - Arka plan süresi

/// iOS'tan üretimi bitirmek için süre ister.
///
/// - iOS 26+: `BGContinuedProcessingTask` — sistem, ilerlemeyi kilit ekranında / Dinamik Ada'da
///   gösterir ve kullanıcı uygulamadan çıksa bile işin bitmesine izin verir.
///   Info.plist'te `BGTaskSchedulerPermittedIdentifiers` içinde `<bundle id>.render.*` gerekir.
/// - Daha eski sürümler (veya Info.plist ayarı yoksa): klasik `beginBackgroundTask`,
///   yaklaşık 30 saniyelik ek süre.
final class BackgroundRenderSession {
    private let title: String
    private var legacyID: UIBackgroundTaskIdentifier = .invalid
    private var continuedTask: AnyObject?
    private var lastPercent = -1
    private var ended = false
    private(set) var expired = false

    init(title: String) {
        self.title = title
    }

    @MainActor
    func begin(onExpire: @escaping @MainActor () -> Void) {
        let expire: @MainActor () -> Void = { [weak self] in
            self?.expired = true
            onExpire()
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), submitContinuedProcessing(onExpire: expire) {
            return
        }
        #endif
        legacyID = UIApplication.shared.beginBackgroundTask(withName: "Fragman üretimi") { [weak self] in
            MainActor.assumeIsolated { expire() }
            self?.endLegacy()
        }
    }

    @MainActor
    func update(progress: Double) {
        let percent = Int(progress * 100)
        guard percent != lastPercent else { return }
        lastPercent = percent
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = continuedTask as? BGContinuedProcessingTask {
            task.progress.completedUnitCount = Int64(percent)
            task.updateTitle("Fragman oluşturuluyor", subtitle: "%\(percent) · \(title)")
        }
        #endif
    }

    @MainActor
    func end(success: Bool) {
        guard !ended else { return }
        ended = true
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let task = continuedTask as? BGContinuedProcessingTask {
            task.progress.completedUnitCount = 100
            task.setTaskCompleted(success: success)
        }
        #endif
        endLegacy()
    }

    private func endLegacy() {
        guard legacyID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(legacyID)
        legacyID = .invalid
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    @MainActor
    private func submitContinuedProcessing(onExpire: @escaping @MainActor () -> Void) -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let prefix = "\(bundleID).render."
        // İzin verilmemiş bir kimliği kaydetmek uygulamayı çökertir; önce Info.plist'i kontrol et.
        let permitted = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        guard permitted.contains("\(prefix)*") else { return false }

        let identifier = prefix + UUID().uuidString
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
            guard let task = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            task.progress.totalUnitCount = 100
            task.expirationHandler = {
                Task { @MainActor in onExpire() }
            }
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.ended {
                    task.setTaskCompleted(success: true)
                } else {
                    self.continuedTask = task
                }
            }
        }
        guard registered else { return false }

        let request = BGContinuedProcessingTaskRequest(identifier: identifier,
                                                       title: "Fragman oluşturuluyor",
                                                       subtitle: title)
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
            return true
        } catch {
            return false
        }
    }
    #endif
}

// MARK: - Uygulama ön planda mı?

/// Arka planda GPU kullanılamaz; render motoru bu bayrağa bakarak CPU'ya geçer.
enum AppActivity {
    private static let lock = NSLock()
    private static var background = false

    static var isInBackground: Bool {
        lock.lock()
        defer { lock.unlock() }
        return background
    }

    private static func set(_ value: Bool) {
        lock.lock()
        background = value
        lock.unlock()
    }

    static func startObserving() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            set(true)
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            set(false)
        }
    }
}
