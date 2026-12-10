import SwiftUI
import UniformTypeIdentifiers

struct StyleStepView: View {
    @Binding var draft: TrailerProject
    let next: () -> Void

    @Environment(StoreManager.self) private var shop
    @State private var showPaywall = false
    @State private var pickingMusic = false
    @State private var musicError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                StepHeader(step: 3, total: 5, title: "Tarzını seç",
                           subtitle: "Renk, yazı ve müzik şablona göre değişir.")

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                          spacing: 12) {
                    ForEach(TrailerTemplate.allCases) { template in
                        templateCard(template)
                    }
                }

                section("Format") {
                    HStack(spacing: 12) {
                        ForEach(TrailerFormat.allCases) { format in
                            chip(format.label, systemImage: format.symbol, selected: draft.format == format,
                                 locked: false) {
                                draft.format = format
                            }
                        }
                    }
                }

                section("Çözünürlük") {
                    HStack(spacing: 12) {
                        ForEach(ExportQuality.allCases) { quality in
                            chip(quality.label, systemImage: nil, selected: draft.quality == quality,
                                 locked: quality.isPremium && !shop.canUsePremiumFeatures) {
                                select(requiresPremium: quality.isPremium) { draft.quality = quality }
                            }
                        }
                    }
                }

                section("Müzik") {
                    VStack(alignment: .leading, spacing: 10) {
                        chip("Otomatik sinematik müzik", systemImage: "waveform", selected: draft.musicFileName == nil,
                             locked: false) {
                            removeMusic()
                        }
                        chip(draft.musicFileName == nil ? "Kendi şarkımı seç…" : "Kendi şarkım ✓",
                             systemImage: "music.note", selected: draft.musicFileName != nil, locked: false) {
                            pickingMusic = true
                        }
                        Text("Otomatik müzik her şablon için kurguyla senkron bestelenir ve telif sorunu yoktur. Kendi şarkını paylaşacaksan haklarına dikkat et.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let musicError {
                            Text(musicError).font(.caption).foregroundStyle(.orange)
                        }
                    }
                }

                summary
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Fragmanı Oluştur", systemImage: "sparkles", action: next)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .fileImporter(isPresented: $pickingMusic, allowedContentTypes: [.audio]) { result in
            importMusic(result)
        }
        .onAppear(perform: enforceEntitlements)
        .onChange(of: shop.canUsePremiumFeatures) { _, _ in enforceEntitlements() }
    }

    private var summary: some View {
        let shots = ScriptWriter.makeShots(for: draft)
        let seconds = Int(ScriptWriter.totalDuration(of: shots).rounded())
        let size = draft.format.size(for: draft.quality)
        return VStack(alignment: .leading, spacing: 6) {
            Label("Yaklaşık \(seconds) saniye · \(shots.count) çekim", systemImage: "timer")
            Label("\(Int(size.width))×\(Int(size.height))", systemImage: "aspectratio")
            if !shop.isPremium {
                if shop.trailerCredits > 0 {
                    Label("1 fragman hakkın kullanılacak: filigransız", systemImage: "ticket")
                } else {
                    Label("Ücretsiz sürüm: köşede küçük filigran olur", systemImage: "info.circle")
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    private func templateCard(_ template: TrailerTemplate) -> some View {
        let selected = draft.template == template
        let locked = template.isPremium && !shop.canUsePremiumFeatures
        return Button {
            select(requiresPremium: template.isPremium) { draft.template = template }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: template.symbol)
                        .font(.title2)
                        .foregroundStyle(template.accent)
                    Spacer()
                    if locked { PremiumBadge() }
                }
                Text(template.name)
                    .font(Theme.serif(20))
                Text(template.tagline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(
                LinearGradient(colors: [template.accent.opacity(0.22), .black.opacity(0.3)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(selected ? template.accent : .white.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func chip(_ title: String, systemImage: String?, selected: Bool, locked: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
                if locked { Image(systemName: "lock.fill").font(.caption2) }
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(selected ? Theme.gold : Color.white.opacity(0.08), in: Capsule())
            .foregroundStyle(selected ? .black : .primary)
        }
        .buttonStyle(.plain)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }

    private func select(requiresPremium: Bool, _ apply: () -> Void) {
        if requiresPremium && !shop.canUsePremiumFeatures {
            showPaywall = true
        } else {
            apply()
        }
    }

    /// Premium hakkı yoksa (ör. iade edildi) ücretsiz seçeneklere döner.
    private func enforceEntitlements() {
        guard !shop.canUsePremiumFeatures else { return }
        if draft.template.isPremium { draft.template = .nostalgia }
        if draft.quality.isPremium { draft.quality = .hd720 }
    }

    private func importMusic(_ result: Result<URL, Error>) {
        musicError = nil
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
            let name = "music-\(UUID().uuidString.prefix(8)).\(ext)"
            try ProjectPaths.ensureDirectory(draft.id)
            try FileManager.default.copyItem(at: url, to: ProjectPaths.file(name, in: draft.id))
            removeMusic()
            draft.musicFileName = name
        } catch {
            musicError = "Şarkı eklenemedi: \(error.localizedDescription)"
        }
    }

    private func removeMusic() {
        if let old = draft.musicFileName {
            try? FileManager.default.removeItem(at: ProjectPaths.file(old, in: draft.id))
        }
        draft.musicFileName = nil
    }
}
