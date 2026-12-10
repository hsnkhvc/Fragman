import SwiftUI

struct QuestionsStepView: View {
    @Binding var draft: TrailerProject
    let next: () -> Void

    @State private var generating = false
    @State private var aiError: String?

    var body: some View {
        Form {
            Section {
                StepHeader(step: 1, total: 5, title: "Hikâyeni anlat",
                           subtitle: "Kısa cevaplar en iyisi. Bunlar fragmandaki başlık kartlarına ve altyazılara dönüşecek.")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            Section("Filmin") {
                TextField("Filmin adı (örn. Bir Yaz Masalı)", text: $draft.answers.movieTitle)
                    .font(Theme.serif(18, weight: .semibold))
                TextField("Yıl", text: $draft.answers.year)
                    .keyboardType(.numberPad)
                TextField("Şehir (örn. İstanbul)", text: $draft.answers.city)
                Picker("Kahramanlar", selection: $draft.answers.cast) {
                    ForEach(Cast.allCases) { cast in
                        Text(cast.label).tag(cast)
                    }
                }
            }

            question("Yılın başında hayatın nasıldı?",
                     placeholder: "Her şey aynıydı, her sabah aynı yol…",
                     text: $draft.answers.opening)
            question("Her şeyi değiştiren an neydi?",
                     placeholder: "O gün o kapıdan girdim…",
                     text: $draft.answers.turningPoint)
            question("En mutlu anın hangisiydi?",
                     placeholder: "Deniz kenarında gün batımı…",
                     text: $draft.answers.happiest)
            question("Bu yıl kendinle ilgili öğrendiğin en önemli şey?",
                     placeholder: "Cesaret, korkmamak değilmiş.",
                     text: $draft.answers.lesson)

            aiSection

            Section("Fragman metni önizleme") {
                ForEach(ScriptWriter.previewLines(for: draft), id: \.self) { line in
                    Text(line)
                        .font(Theme.serif(16, weight: .regular))
                        .italic()
                        .foregroundStyle(Theme.gold)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Devam", enabled: draft.answers.movieTitle.nilIfBlank != nil, action: next)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
    }

    // MARK: - Yapay zekâ

    @ViewBuilder
    private var aiSection: some View {
        Section {
            Button {
                Task { await generate() }
            } label: {
                HStack {
                    Label(draft.aiScript == nil ? "Yapay zekâ ile yaz" : "Yeniden yaz",
                          systemImage: "sparkles")
                        .font(.headline)
                    Spacer()
                    if generating { ProgressView() }
                }
            }
            .disabled(generating || !ScriptAI.isConfigured)

            if !ScriptAI.isConfigured {
                Text("Yapay zekâ servisi ayarlanmadı (ScriptAI.swift). Yerleşik metinler kullanılacak.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let aiError {
                Text(aiError).font(.caption).foregroundStyle(.orange)
            }

            if let script = draft.aiScript {
                if !script.titleSuggestions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(script.titleSuggestions, id: \.self) { suggestion in
                                Button(suggestion) { draft.answers.movieTitle = suggestion }
                                    .buttonStyle(.bordered)
                                    .font(Theme.serif(14, weight: .semibold))
                            }
                        }
                    }
                }
                aiField("Açılış", \.openingLine)
                aiField("Şehir kartı", \.placeLine)
                aiField("Kahramanlar kartı", \.castLine)
                aiField("Kapanış kartı", \.turnLine)
                aiField("Ders girişi", \.lessonIntro)
                aiField("Ders", \.lessonQuote)
                aiField("Altyazı · yılın başı", \.openingSubtitle)
                aiField("Altyazı · dönüm noktası", \.turningSubtitle)
                aiField("Altyazı · en mutlu an", \.happiestSubtitle)
                aiField("Son cümle", \.finalTagline)
                Button("Yerleşik metne dön", role: .destructive) {
                    draft.aiScript = nil
                }
            }
        } header: {
            Text("Yapay zekâ senaryosu")
        } footer: {
            Text("Yalnızca yazdığın cevaplar gönderilir; fotoğrafların ve videoların telefonundan çıkmaz. Yazılan her satırı düzenleyebilirsin.")
        }
    }

    private func aiField(_ label: String, _ keyPath: WritableKeyPath<AIScript, String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(label, text: Binding(
                get: { draft.aiScript?[keyPath: keyPath] ?? "" },
                set: { draft.aiScript?[keyPath: keyPath] = $0 }
            ), axis: .vertical)
            .font(Theme.serif(16, weight: .regular))
        }
    }

    @MainActor
    private func generate() async {
        generating = true
        aiError = nil
        defer { generating = false }
        do {
            draft.aiScript = try await ScriptAI.generate(for: draft)
        } catch is CancellationError {
        } catch {
            aiError = error.localizedDescription
        }
    }

    private func question(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        Section {
            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(2...4)
            if text.wrappedValue.count > 80 {
                Text("Altyazı için biraz uzun; 80 karakterin altı daha etkili.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text(title)
        }
    }
}
