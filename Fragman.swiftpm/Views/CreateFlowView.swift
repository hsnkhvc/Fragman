import SwiftUI

enum FlowStep: Hashable {
    case story
    case storyboard
    case style
    case render
}

/// Yeni fragman sihirbazı: Medya → Hikâye → Kurgu → Stil → Oluştur.
struct CreateFlowView: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: TrailerProject
    @State private var path: [FlowStep] = []
    private let isNew: Bool

    init(project: TrailerProject?) {
        _draft = State(initialValue: project ?? TrailerProject())
        isNew = project == nil
    }

    var body: some View {
        NavigationStack(path: $path) {
            MediaStepView(draft: $draft) { path.append(.story) }
                .navigationDestination(for: FlowStep.self) { step in
                    switch step {
                    case .story:
                        QuestionsStepView(draft: $draft) { path.append(.storyboard) }
                    case .storyboard:
                        StoryboardStepView(draft: $draft) { path.append(.style) }
                    case .style:
                        StyleStepView(draft: $draft) { path.append(.render) }
                    case .render:
                        RenderStepView(draft: $draft) { close() }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Kapat") { close() }
                    }
                }
        }
        .background(Theme.background.ignoresSafeArea())
    }

    /// Medya eklenmişse taslak olarak saklar, boş yeni projeyi temizler.
    private func close() {
        if draft.media.isEmpty && isNew && !store.contains(draft.id) {
            try? FileManager.default.removeItem(at: ProjectPaths.directory(draft.id))
        } else {
            store.save(draft)
        }
        dismiss()
    }
}
