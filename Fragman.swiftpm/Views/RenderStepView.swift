import AVKit
import SwiftUI

struct RenderStepView: View {
    @Binding var draft: TrailerProject
    let done: () -> Void

    @Environment(ProjectStore.self) private var store
    @Environment(StoreManager.self) private var shop
    @Environment(RenderCoordinator.self) private var renderer

    @State private var player: AVPlayer?

    private var status: RenderCoordinator.Status? { renderer.status(for: draft.id) }

    var body: some View {
        VStack(spacing: 24) {
            switch status {
            case nil, .rendering?:
                renderingView
            case .finished(let url)?:
                finishedView(url)
            case .failed(let message)?:
                failedView(message)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            if status == nil { start() }
        }
        .onDisappear { player?.pause() }
    }

    private var progress: Double { renderer.progress(for: draft.id) ?? 0 }

    private var renderingView: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.gold, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.3), value: progress)
                Text("\(Int(progress * 100))%")
                    .font(Theme.serif(34))
                    .monospacedDigit()
            }
            .frame(width: 170, height: 170)

            VStack(spacing: 8) {
                Text(stageText)
                    .font(Theme.serif(22, weight: .semibold))
                Text("Fragman telefonunda, internetsiz üretiliyor. Ekrandan çıkabilirsin; iş arka planda devam eder ve bitince Fragmanlarım'da görünür.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            Button("Arka planda devam etsin") {
                done()
            }
            .font(.headline)
        }
    }

    private var stageText: String {
        switch progress {
        case ..<0.05: "Senaryo yazılıyor…"
        case ..<0.35: "Sahneler kurgulanıyor…"
        case ..<0.65: "Renkler ayarlanıyor…"
        case ..<0.86: "Başlıklar yerleştiriliyor…"
        case ..<0.92: "Müzik besteleniyor…"
        default: "Son dokunuşlar…"
        }
    }

    private func finishedView(_ url: URL) -> some View {
        VStack(spacing: 18) {
            Text("Fragmanın hazır 🎬")
                .font(Theme.serif(26))
            VideoPlayer(player: player)
                .aspectRatio(draft.format == .vertical ? 9 / 16 : 16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .frame(maxHeight: .infinity)
                .onAppear {
                    if player == nil { player = AVPlayer(url: url) }
                    player?.play()
                }
            ShareLink(item: url, preview: SharePreview(draft.displayTitle)) {
                Label("Paylaş veya Fotoğraflara Kaydet", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.gold, in: RoundedRectangle(cornerRadius: 16))
                    .foregroundStyle(.black)
            }
            Button("Bitti") {
                player?.pause()
                renderer.clear(draft.id)
                done()
            }
            .font(.headline)
        }
    }

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 44))
                .foregroundStyle(.orange)
            Text("Bir şeyler ters gitti")
                .font(Theme.serif(24))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            PrimaryButton(title: "Tekrar Dene", systemImage: "arrow.clockwise") {
                renderer.clear(draft.id)
                start()
            }
            Spacer()
        }
    }

    @MainActor
    private func start() {
        // Premium değilse ve kullanılmamış hak varsa, bu fragman için harcanır.
        let premium = shop.isPremium
        let useCredit = !premium && shop.trailerCredits > 0
        let project = draft
        let store = store
        let shop = shop
        let draftBinding = $draft

        renderer.start(project: project, watermark: !(premium || useCredit)) { outputName in
            if useCredit { _ = shop.consumeTrailerCredit() }
            // Ekran kapanmış olabilir: en güncel kaydı mağazadan al.
            var saved = store.projects.first { $0.id == project.id } ?? project
            if let old = saved.outputURL, old.lastPathComponent != outputName {
                try? FileManager.default.removeItem(at: old)
            }
            saved.outputFileName = outputName
            store.save(saved)
            draftBinding.wrappedValue.outputFileName = outputName
        }
    }
}
