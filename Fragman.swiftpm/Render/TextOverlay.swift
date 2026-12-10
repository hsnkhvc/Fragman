import CoreImage
import UIKit

/// Başlık kartlarını, altyazıları ve filigranı şeffaf görüntülere çizer.
enum TextOverlay {

    static func titleCard(_ card: TitleCard, size: CGSize, template: TrailerTemplate) -> CIImage {
        let unit = min(size.width, size.height)
        let text = NSMutableAttributedString()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = unit * 0.012

        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.8)
        shadow.shadowBlurRadius = unit * 0.02
        shadow.shadowOffset = .zero

        if let kicker = card.kicker {
            text.append(NSAttributedString(string: kicker + "\n", attributes: [
                .font: UIFont.systemFont(ofSize: unit * 0.03, weight: .semibold),
                .foregroundColor: template.uiAccent.withAlphaComponent(0.9),
                .kern: unit * 0.012,
                .paragraphStyle: paragraph,
                .shadow: shadow,
            ]))
            // Kicker ile ana metin arasına küçük bir boşluk.
            text.append(NSAttributedString(string: "\n", attributes: [
                .font: UIFont.systemFont(ofSize: unit * 0.012),
                .paragraphStyle: paragraph,
            ]))
        }

        switch card.style {
        case .statement:
            text.append(NSAttributedString(string: card.text, attributes: [
                .font: serif(unit * 0.058, weight: .regular),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
                .shadow: shadow,
            ]))
        case .main:
            text.append(NSAttributedString(string: card.text, attributes: [
                .font: serif(unit * 0.1, weight: .bold),
                .foregroundColor: template.uiAccent,
                .kern: unit * 0.008,
                .paragraphStyle: paragraph,
                .shadow: shadow,
            ]))
        }

        return render(size: size) { _ in
            let maxWidth = size.width * 0.84
            let bounds = text.boundingRect(
                with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let rect = CGRect(
                x: (size.width - maxWidth) / 2,
                y: (size.height - bounds.height) / 2,
                width: maxWidth,
                height: ceil(bounds.height)
            )
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
    }

    /// Ekranın altına, sinema altyazısı gibi.
    static func subtitle(_ string: String, size: CGSize, bottomInset: CGFloat) -> CIImage {
        let unit = min(size.width, size.height)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.9)
        shadow.shadowBlurRadius = unit * 0.012
        shadow.shadowOffset = CGSize(width: 0, height: unit * 0.002)

        let text = NSAttributedString(string: string, attributes: [
            .font: UIFont.italicSystemFont(ofSize: unit * 0.038),
            .foregroundColor: UIColor(white: 1, alpha: 0.95),
            .paragraphStyle: paragraph,
            .shadow: shadow,
        ])

        return render(size: size) { _ in
            let maxWidth = size.width * 0.86
            let bounds = text.boundingRect(
                with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let rect = CGRect(
                x: (size.width - maxWidth) / 2,
                y: size.height - bottomInset - ceil(bounds.height),
                width: maxWidth,
                height: ceil(bounds.height)
            )
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
    }

    /// Ücretsiz sürümde sağ alt köşedeki filigran.
    static func watermark(size: CGSize) -> CIImage {
        let unit = min(size.width, size.height)
        let text = NSAttributedString(string: "Hayatımın Fragmanı", attributes: [
            .font: UIFont.systemFont(ofSize: unit * 0.026, weight: .semibold),
            .foregroundColor: UIColor(white: 1, alpha: 0.55),
            .kern: unit * 0.002,
        ])
        return render(size: size) { _ in
            let s = text.size()
            let margin = unit * 0.04
            text.draw(at: CGPoint(x: size.width - s.width - margin, y: size.height - s.height - margin))
        }
    }

    // MARK: - Yardımcılar

    static func serif(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func render(size: CGSize, draw: (CGContext) -> Void) -> CIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            draw(context.cgContext)
        }
        guard let cg = image.cgImage else { return CIImage.empty() }
        return CIImage(cgImage: cg)
    }
}
