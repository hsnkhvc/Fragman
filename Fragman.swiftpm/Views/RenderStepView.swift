import AVKit
import SwiftUI

struct RenderStepView: View {
    @Binding var draft: TrailerProject
    let done: () -> Void

    @Environment(ProjectStore.self) private var store
    @Environment(StoreManager.self) private var shop

    private enum Phase: Equatable {
        case idle
        case rendering
        case finished(URL)
        case failed(String)
    }

    @State private var phase: Phase = .idle
    @State private var progress = 0.0
    @State private var player: AVPlayer?
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 24) {
            switch phase {
            case .idle, .rendering:
                renderingView
            case .finished(let url):
                finishedView(url)
            case .failed(let message):
                failedView(message)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(phase == .rendering)
        .task(id: attempt) {
            await render()
        }
        .onDisappear { player?.pause() }
    }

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
                Text("Uygulamayı açık tut. Bu işlem cihazında, internetsiz yapılır.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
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
                phase = .idle
                attempt += 1
            }
            Spacer()
        }
    }

    @MainActor
    private func render() async {
        guard phase == .idle else { return }
        phase = .rendering
        progress = 0

        // Premium değilse ve kullanılmamış hak varsa, bu fragman için harcanır.
        var removeWatermark = shop.isPremium
        if !removeWatermark, shop.trailerCredits > 0 {
            removeWatermark = true
        }

        let project = draft
        let previousOutput = draft.outputURL
        let renderer = TrailerRenderer()
        do {
            let outputName = try await renderer.render(project: project, watermark: !removeWatermark) { value in
                Task { @MainActor in progress = value }
            }
            if !shop.isPremium && removeWatermark {
                _ = shop.consumeTrailerCredit()
            }
            if let previousOutput { try? FileManager.default.removeItem(at: previousOutput) }
            draft.outputFileName = outputName
            store.save(draft)
            let url = ProjectPaths.file(outputName, in: project.id)
            phase = .finished(url)
        } catch is CancellationError {
            phase = .idle
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
