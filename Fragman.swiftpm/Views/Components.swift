import SwiftUI
import UIKit

/// Proje klasöründeki küçük resmi gösterir.
struct ThumbView: View {
    let url: URL?
    var isVideo = false
    var cornerRadius: CGFloat = 10

    var body: some View {
        Color.white.opacity(0.06)
            .overlay {
                if let url, let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if isVideo {
                    Image(systemName: "video.fill")
                        .font(.caption2)
                        .padding(5)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Ekranın altındaki büyük ana buton.
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                LinearGradient(colors: [Theme.gold, Theme.ember], startPoint: .leading, endPoint: .trailing)
                    .opacity(enabled ? 1 : 0.3),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .foregroundStyle(.black)
        }
        .disabled(!enabled)
    }
}

/// Adım göstergesi: ● ● ○ ○ ○
struct StepHeader: View {
    let step: Int
    let total: Int
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(0..<total, id: \.self) { i in
                    Capsule()
                        .fill(i <= step ? Theme.gold : Color.white.opacity(0.15))
                        .frame(height: 4)
                }
            }
            Text("ADIM \(step + 1) / \(total)")
                .font(.caption.weight(.semibold))
                .kerning(2)
                .foregroundStyle(Theme.gold)
                .padding(.top, 8)
            Text(title)
                .font(Theme.serif(28))
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Premium kilidi rozeti.
struct PremiumBadge: View {
    var body: some View {
        Label("Premium", systemImage: "crown.fill")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.gold, in: Capsule())
            .foregroundStyle(.black)
    }
}
