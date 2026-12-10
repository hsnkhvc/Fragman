import SwiftUI

struct QuestionsStepView: View {
    @Binding var draft: TrailerProject
    let next: () -> Void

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

            Section("Fragman metni önizleme") {
                ForEach(ScriptWriter.previewLines(for: draft.answers), id: \.self) { line in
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
