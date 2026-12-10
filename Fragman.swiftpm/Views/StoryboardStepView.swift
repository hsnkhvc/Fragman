import SwiftUI

/// Kareleri dört perdeye dağıtma ve sıralama ekranı.
struct StoryboardStepView: View {
    @Binding var draft: TrailerProject
    let next: () -> Void

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateStyle = .medium
        return f
    }()

    var body: some View {
        List {
            Section {
                StepHeader(step: 2, total: 5, title: "Kurguyu düzenle",
                           subtitle: "Kareleri tarihe göre dört perdeye dağıttık. Sürükleyerek sırala, ⇄ ile başka perdeye taşı.")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                Button {
                    withAnimation { draft.autoAssignActs() }
                } label: {
                    Label("Tarihe göre yeniden dağıt", systemImage: "wand.and.stars")
                }
            }

            ForEach(StoryAct.allCases) { act in
                Section {
                    let items = draft.items(in: act)
                    if items.isEmpty {
                        Text("Bu perdede kare yok — bu bölüm atlanacak.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(items) { item in
                        row(item)
                    }
                    .onMove { from, to in
                        move(in: act, from: from, to: to)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(act.title, systemImage: act.symbol)
                            .font(.headline)
                            .foregroundStyle(Theme.gold)
                        Text(act.hint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Devam", action: next)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
    }

    private func row(_ item: MediaItem) -> some View {
        HStack(spacing: 12) {
            ThumbView(url: ProjectPaths.file(item.thumbName, in: draft.id), isVideo: item.kind == .video,
                      cornerRadius: 8)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.kind == .video ? "Video" : "Fotoğraf")
                    .font(.subheadline.weight(.medium))
                if let date = item.captureDate {
                    Text(Self.dateFormat.string(from: date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Menu {
                ForEach(StoryAct.allCases.filter { $0 != item.act }) { act in
                    Button(act.title, systemImage: act.symbol) {
                        withAnimation { setAct(act, for: item) }
                    }
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .padding(8)
            }
        }
    }

    private func setAct(_ act: StoryAct, for item: MediaItem) {
        guard let index = draft.media.firstIndex(where: { $0.id == item.id }) else { return }
        var moved = draft.media.remove(at: index)
        moved.act = act
        draft.media.append(moved)
    }

    /// Yalnızca bir perde içindeki sırayı değiştirir; diğer perdelerin sırası korunur.
    private func move(in act: StoryAct, from: IndexSet, to: Int) {
        var subset = draft.items(in: act)
        subset.move(fromOffsets: from, toOffset: to)
        draft.media = StoryAct.allCases.flatMap { a in a == act ? subset : draft.items(in: a) }
    }
}
