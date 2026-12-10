import PhotosUI
import SwiftUI

struct MediaStepView: View {
    @Binding var draft: TrailerProject
    let next: () -> Void

    @State private var selection: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var imported = 0
    @State private var toImport = 0
    @State private var failed = 0

    private let minimum = 3

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StepHeader(step: 0, total: 5, title: "Anılarını seç",
                           subtitle: "Yılın fotoğraflarını ve kısa videolarını ekle. En az \(minimum), ideal olarak 15–30 kare.")

                PhotosPicker(selection: $selection, maxSelectionCount: 40,
                             matching: .any(of: [.images, .videos]), photoLibrary: .shared()) {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.stack")
                            .font(.system(size: 34))
                        Text(draft.media.isEmpty ? "Fotoğraf ve video seç" : "Daha fazla ekle")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Theme.gold.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    )
                }
                .disabled(importing)

                if importing {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(imported), total: Double(max(toImport, 1)))
                        Text("İçe aktarılıyor… \(imported)/\(toImport)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if failed > 0 {
                    Label("\(failed) öğe içe aktarılamadı (iCloud'dan inmemiş olabilir).",
                          systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if !draft.media.isEmpty {
                    Text("\(draft.media.count) kare seçildi")
                        .font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                        ForEach(draft.media) { item in
                            ThumbView(url: ProjectPaths.file(item.thumbName, in: draft.id),
                                      isVideo: item.kind == .video)
                                .aspectRatio(1, contentMode: .fit)
                                .contextMenu {
                                    Button("Kaldır", systemImage: "trash", role: .destructive) {
                                        remove(item)
                                    }
                                }
                        }
                    }
                    Text("Kaldırmak için bir kareye basılı tut.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Devam", enabled: draft.media.count >= minimum && !importing, action: next)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            Task { await importItems(items) }
        }
    }

    @MainActor
    private func importItems(_ items: [PhotosPickerItem]) async {
        importing = true
        imported = 0
        failed = 0
        toImport = items.count
        for item in items {
            do {
                if let media = try await MediaImporter.importItem(item, projectID: draft.id) {
                    draft.media.append(media)
                } else {
                    failed += 1
                }
            } catch {
                failed += 1
            }
            imported += 1
        }
        draft.autoAssignActs()
        selection = []
        importing = false
    }

    private func remove(_ item: MediaItem) {
        MediaImporter.remove(item, projectID: draft.id)
        draft.media.removeAll { $0.id == item.id }
    }
}
