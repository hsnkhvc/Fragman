import SwiftUI

struct HomeView: View {
    @Environment(ProjectStore.self) private var store
    @Environment(StoreManager.self) private var shop

    @State private var creating = false
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    hero
                    if store.projects.isEmpty {
                        examples
                    } else {
                        projectList
                    }
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showPaywall = true
                    } label: {
                        Image(systemName: shop.isPremium ? "crown.fill" : "crown")
                    }
                    .accessibilityLabel("Premium")
                }
            }
            .navigationDestination(for: TrailerProject.ID.self) { id in
                ProjectDetailView(projectID: id)
            }
        }
        .fullScreenCover(isPresented: $creating) {
            CreateFlowView(project: nil)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("SENİN HİKÂYEN · SENİN FİLMİN")
                .font(.caption.weight(.semibold))
                .kerning(3)
                .foregroundStyle(Theme.gold)
            Text("Hayatımın\nFragmanı")
                .font(Theme.serif(44, weight: .heavy))
                .lineSpacing(-4)
            Text("Fotoğraflarını, videolarını ve birkaç cevabını yükle. Senin hikâyeni müzikli, altyazılı, sinematik bir fragmana dönüştürelim.")
                .font(.body)
                .foregroundStyle(.secondary)
            PrimaryButton(title: "Yeni Fragman Oluştur", systemImage: "film.stack") {
                creating = true
            }
            .padding(.top, 6)
        }
        .padding(.top, 20)
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fragmanın şöyle başlayabilir")
                .font(.headline)
            ForEach(["2026: Her şey değişmeye başladı.",
                     "Bir şehir, iki insan ve unutulmayacak bir yıl.",
                     "Bu yıl kendimle ilgili öğrendiğim en önemli şey…"], id: \.self) { line in
                Text(line)
                    .font(Theme.serif(18, weight: .regular))
                    .italic()
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var projectList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fragmanlarım")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                ForEach(store.projects) { project in
                    NavigationLink(value: project.id) {
                        ProjectCard(project: project)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Sil", systemImage: "trash", role: .destructive) {
                            store.delete(project)
                        }
                    }
                }
            }
        }
    }
}

private struct ProjectCard: View {
    let project: TrailerProject
    @Environment(RenderCoordinator.self) private var renderer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ThumbView(url: project.coverThumbURL, cornerRadius: 14)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay(alignment: .topTrailing) {
                    if let progress = renderer.progress(for: project.id) {
                        Text("Oluşturuluyor %\(Int(progress * 100))")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.gold, in: Capsule())
                            .foregroundStyle(.black)
                            .padding(8)
                    } else if project.outputURL != nil {
                        Image(systemName: "play.circle.fill")
                            .font(.title2)
                            .padding(8)
                            .shadow(radius: 4)
                    } else {
                        Text("Taslak")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(8)
                    }
                }
            Text(project.displayTitle)
                .font(Theme.serif(16))
                .lineLimit(1)
            Text("\(project.template.name) · \(project.media.count) kare")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
