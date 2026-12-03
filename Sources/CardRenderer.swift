import UIKit

/// Kartani to'g'ridan-to'g'ri Core Graphics bilan chizadi (SwiftUI'ga bog'liq emas),
/// shuning uchun ilova fonda bo'lsa ham ishlaydi.
enum CardRenderer {

    private static func colors(_ v: Double) -> (top: UIColor, bottom: UIColor, text: UIColor) {
        if v >= 80 {
            return (UIColor(red: 1.00, green: 0.36, blue: 0.38, alpha: 1),
                    UIColor(red: 0.93, green: 0.22, blue: 0.27, alpha: 1),
                    UIColor(red: 1.00, green: 0.32, blue: 0.34, alpha: 1))
        } else if v >= 50 {
            return (UIColor(red: 1.00, green: 0.74, blue: 0.25, alpha: 1),
                    UIColor(red: 0.95, green: 0.55, blue: 0.12, alpha: 1),
                    UIColor(red: 1.00, green: 0.70, blue: 0.22, alpha: 1))
        } else {
            return (UIColor(red: 0.30, green: 0.84, blue: 0.45, alpha: 1),
                    UIColor(red: 0.16, green: 0.62, blue: 0.31, alpha: 1),
                    UIColor(red: 0.25, green: 0.86, blue: 0.43, alpha: 1))
        }
    }

    private static func drawCentered(_ text: String, in rect: CGRect, attributes: [NSAttributedString.Key: Any]) {
        let size = (text as NSString).size(withAttributes: attributes)
        let origin = CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2)
        (text as NSString).draw(at: origin, withAttributes: attributes)
    }

    static func image(cores: [Double], average: Double) -> UIImage {
        let size = CGSize(width: 380, height: 170)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let c = ctx.cgContext
            let pad: CGFloat = 12

            // Fon
            let bgColors = [UIColor(red: 0.05, green: 0.10, blue: 0.18, alpha: 1).cgColor,
                            UIColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 1).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1]) {
                c.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }

            // Sarlavha: belgi
            let chip = CGRect(x: pad, y: pad, width: 34, height: 34)
            UIColor(red: 0.10, green: 0.22, blue: 0.40, alpha: 1).setFill()
            UIBezierPath(roundedRect: chip, cornerRadius: 10).fill()
            let cfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            if let symbol = UIImage(systemName: "cpu", withConfiguration: cfg)?
                .withTintColor(UIColor(red: 0.35, green: 0.62, blue: 1.0, alpha: 1), renderingMode: .alwaysOriginal) {
                let s = symbol.size
                symbol.draw(in: CGRect(x: chip.midX - s.width / 2, y: chip.midY - s.height / 2,
                                       width: s.width, height: s.height))
            }

            // Sarlavha: matn
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 15, weight: .semibold),
                .foregroundColor: UIColor.white
            ]
            let title = "Yadro yuklamasi"
            let titleSize = (title as NSString).size(withAttributes: titleAttrs)
            (title as NSString).draw(at: CGPoint(x: chip.maxX + 9, y: chip.midY - titleSize.height / 2),
                                     withAttributes: titleAttrs)

            // O'rtacha tabletkasi
            let avgColors = colors(average)
            let pillText = "O'rtacha \(Int(average.rounded()))%"
            let pillAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .bold),
                .foregroundColor: avgColors.text
            ]
            let pillTextSize = (pillText as NSString).size(withAttributes: pillAttrs)
            let pillW = 11 + 9 + 7 + pillTextSize.width + 11
            let pillH: CGFloat = 30
            let pill = CGRect(x: size.width - pad - pillW, y: chip.midY - pillH / 2, width: pillW, height: pillH)
            avgColors.text.withAlphaComponent(0.16).setFill()
            UIBezierPath(roundedRect: pill, cornerRadius: pillH / 2).fill()
            avgColors.text.setFill()
            UIBezierPath(ovalIn: CGRect(x: pill.minX + 11, y: pill.midY - 4.5, width: 9, height: 9)).fill()
            (pillText as NSString).draw(at: CGPoint(x: pill.minX + 11 + 9 + 7, y: pill.midY - pillTextSize.height / 2),
                                        withAttributes: pillAttrs)

            // Ustunlar
            let n = max(cores.count, 1)
            let gap: CGFloat = 8
            let barW = (size.width - 2 * pad - gap * CGFloat(n - 1)) / CGFloat(n)
            let top = pad + 34 + 10
            let trackY = top + 16 + 6
            let trackH: CGFloat = 60

            for i in 0..<cores.count {
                let v = cores[i]
                let col = colors(v)
                let x = pad + CGFloat(i) * (barW + gap)

                drawCentered("\(Int(v.rounded()))",
                             in: CGRect(x: x, y: top, width: barW, height: 16),
                             attributes: [.font: UIFont.systemFont(ofSize: 14, weight: .bold),
                                          .foregroundColor: col.text])

                let track = CGRect(x: x, y: trackY, width: barW, height: trackH)
                UIColor.white.withAlphaComponent(0.07).setFill()
                UIBezierPath(roundedRect: track, cornerRadius: 10).fill()

                let h = max(6, trackH * CGFloat(v / 100))
                let fill = CGRect(x: x, y: track.maxY - h, width: barW, height: h)
                c.saveGState()
                UIBezierPath(roundedRect: fill, cornerRadius: 10).addClip()
                let gc = [col.top.cgColor, col.bottom.cgColor] as CFArray
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: gc, locations: [0, 1]) {
                    c.drawLinearGradient(g, start: CGPoint(x: x, y: fill.minY),
                                         end: CGPoint(x: x, y: fill.maxY), options: [])
                }
                c.restoreGState()

                drawCentered("C\(i)",
                             in: CGRect(x: x, y: track.maxY + 6, width: barW, height: 14),
                             attributes: [.font: UIFont.systemFont(ofSize: 12, weight: .medium),
                                          .foregroundColor: UIColor.white.withAlphaComponent(0.55)])
            }
        }
    }
}
