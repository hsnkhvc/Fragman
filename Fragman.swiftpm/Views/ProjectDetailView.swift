import AVKit
import SwiftUI

struct ProjectDetailView: View {
    let projectID: UUID

    @Environment(ProjectStore.self) private var store
    @Environment(RenderCoordinator.self) private var renderer
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var player: AVPlayer?

    private var project: TrailerProject? {
        store.projects.first { $0.id == projectID }
    }

    var body: some View {
        Group {
            if let project {
                content(project)
            } else {
                ContentUnavailableView("Fragman bulunamadı", systemImage: "film")
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $editing) {
            if let project {
                CreateFlowView(project: project)
            }
        }
    }

    @ViewBuilder
    private func content(_ project: TrailerProject) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                if let url = project.outputURL {
                    VideoPlayer(player: player)
                        .aspectRatio(project.format == .vertical ? 9 / 16 : 16 / 9, contentMode: .fit)
                        .frame(maxHeight: 560)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onAppear {
                            if player == nil { player = AVPlayer(url: url) }
                        }
                        .onDisappear { player?.pause() }
                } else if let progress = renderer.progress(for: project.id) {
                    VStack(spacing: 12) {
                        ProgressView(value: progress)
                            .tint(Theme.gold)
                        Text("Fragman oluşturuluyor… %\(Int(progress * 100))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(height: 280)
                } else {
                    ContentUnavailableView {
                        Label("Henüz oluşturulmadı", systemImage: "film.stack")
                    } description: {
                        Text("Bu bir taslak. Düzenleyip fragmanını oluşturabilirsin.")
                    }
                    .frame(height: 280)
                }

                VStack(spacing: 6) {
                    Text(project.displayTitle)
                        .font(Theme.serif(28))
                        .multilineTextAlignment(.center)
                    Text("\(project.answers.year) · \(project.template.name) · \(project.format.label)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let url = project.outputURL {
                    ShareLink(item: url, preview: SharePreview(project.displayTitle)) {
                        Label("Paylaş veya Kaydet", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Theme.gold, in: RoundedRectangle(cornerRadius: 16))
                            .foregroundStyle(.black)
                    }
                }

                Button {
                    player?.pause()
                    renderer.clear(project.id)
                    editing = true
                } label: {
                    Label("Düzenle ve Yeniden Oluştur", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                }

                Button("Fragmanı Sil", role: .destructive) {
                    confirmDelete = true
                }
                .padding(.top, 8)
            }
            .padding(20)
        }
        .confirmationDialog("Bu fragman ve tüm medyası silinsin mi?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Sil", role: .destructive) {
                player?.pause()
                store.delete(project)
                dismiss()
            }
        }
        .onChange(of: project.outputFileName) { _, _ in
            // Yeniden oluşturulduysa yeni dosyayı oynat.
            player?.pause()
            player = project.outputURL.map { AVPlayer(url: $0) }
        }
    }
}
