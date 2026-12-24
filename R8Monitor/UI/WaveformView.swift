import UIKit

final class WaveformView: UIView {

    var waveformColumns: [[Float]] = [] {
        didSet { setNeedsDisplay() }
    }

    var maxIRE: Int = 0 {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.05, alpha: 0.92)
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = MonitorPalette.border.cgColor
        clipsToBounds = true
        isOpaque = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let inset = UIEdgeInsets(top: 16, left: 26, bottom: 10, right: 8)
        let plot = rect.inset(by: inset)
        guard plot.width > 10, plot.height > 10 else { return }

        // Title
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: MonitorPalette.monoFont(size: 9, weight: .bold),
            .foregroundColor: MonitorPalette.textMuted
        ]
        ("WAVEFORM  LUMA  MAX \(maxIRE)%" as NSString).draw(at: CGPoint(x: 8, y: 3), withAttributes: titleAttrs)

        // Graticule lines at 0, 25, 50, 75, 100 IRE
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: MonitorPalette.monoFont(size: 8, weight: .medium),
            .foregroundColor: MonitorPalette.textMuted.withAlphaComponent(0.75)
        ]

        ctx.setLineWidth(0.6)
        for level in [0, 25, 50, 75, 100] {
            let y = plot.maxY - (CGFloat(level) / 100.0) * plot.height
            ctx.setStrokeColor(UIColor(white: 1.0, alpha: level == 100 || level == 0 ? 0.24 : 0.10).cgColor)
            ctx.move(to: CGPoint(x: plot.minX, y: y))
            ctx.addLine(to: CGPoint(x: plot.maxX, y: y))
            ctx.strokePath()

            let lbl = "\(level)" as NSString
            lbl.draw(at: CGPoint(x: 4, y: y - 5), withAttributes: labelAttrs)
        }

        // Waveform trace
        guard !waveformColumns.isEmpty else { return }
        let colCount = waveformColumns.count
        let rowCount = waveformColumns[0].count
        let cellW = max(1.5, plot.width / CGFloat(colCount))
        let cellH = max(1.5, plot.height / CGFloat(rowCount))

        for c in 0..<colCount {
            let x = plot.minX + (CGFloat(c) / CGFloat(colCount)) * plot.width
            let column = waveformColumns[c]
            for r in 0..<rowCount {
                let intensity = column[r]
                guard intensity > 0.05 else { continue }
                let y = plot.maxY - (CGFloat(r + 1) / CGFloat(rowCount)) * plot.height
                let alpha = CGFloat(min(0.95, 0.25 + intensity * 0.70))
                if r >= Int(Float(rowCount) * 0.94) {
                    ctx.setFillColor(MonitorPalette.accentRed.withAlphaComponent(alpha).cgColor)
                } else {
                    ctx.setFillColor(MonitorPalette.accentGreen.withAlphaComponent(alpha).cgColor)
                }
                ctx.fill(CGRect(x: x, y: y, width: cellW, height: cellH))
            }
        }
    }
}

final class HistogramView: UIView {

    var bins: [Float] = [] {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.03, green: 0.04, blue: 0.05, alpha: 0.92)
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = MonitorPalette.border.cgColor
        clipsToBounds = true
        isOpaque = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: MonitorPalette.monoFont(size: 9, weight: .bold),
            .foregroundColor: MonitorPalette.textMuted
        ]
        ("HISTOGRAM" as NSString).draw(at: CGPoint(x: 8, y: 3), withAttributes: titleAttrs)

        let plot = rect.inset(by: UIEdgeInsets(top: 18, left: 8, bottom: 8, right: 8))
        guard plot.width > 10, plot.height > 10, !bins.isEmpty else { return }

        let barW = plot.width / CGFloat(bins.count)
        for i in 0..<bins.count {
            let v = CGFloat(max(0, min(1, bins[i])))
            let h = v * plot.height
            let x = plot.minX + CGFloat(i) * barW
            let y = plot.maxY - h
            let isHighlightClip = i >= bins.count - 2
            ctx.setFillColor((isHighlightClip ? MonitorPalette.accentAmber : MonitorPalette.textPrimary.withAlphaComponent(0.75)).cgColor)
            ctx.fill(CGRect(x: x + 0.5, y: y, width: max(1, barW - 1), height: h))
        }
    }
}

final class AspectGuideOverlayView: UIView {

    var guide: AspectGuide = .ratio16x9 {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isOpaque = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard guide != .off, let ctx = UIGraphicsGetCurrentContext() else { return }

        ctx.setStrokeColor(UIColor(white: 1.0, alpha: 0.45).cgColor)
        ctx.setLineWidth(1.0)

        switch guide {
        case .off:
            break
        case .thirds:
            let w = rect.width
            let h = rect.height
            for i in [1, 2] {
                let x = w * CGFloat(i) / 3.0
                let y = h * CGFloat(i) / 3.0
                ctx.move(to: CGPoint(x: x, y: 0))
                ctx.addLine(to: CGPoint(x: x, y: h))
                ctx.move(to: CGPoint(x: 0, y: y))
                ctx.addLine(to: CGPoint(x: w, y: y))
            }
            ctx.strokePath()
        case .ratio16x9, .ratio239:
            let targetRatio: CGFloat = guide == .ratio16x9 ? (16.0 / 9.0) : 2.39
            let currentRatio = rect.width / max(1, rect.height)
            var frameRect = rect
            if currentRatio < targetRatio {
                let h = rect.width / targetRatio
                frameRect = CGRect(x: 0, y: (rect.height - h) / 2.0, width: rect.width, height: h)
            } else {
                let w = rect.height * targetRatio
                frameRect = CGRect(x: (rect.width - w) / 2.0, y: 0, width: w, height: rect.height)
            }
            ctx.setFillColor(UIColor(white: 0.0, alpha: 0.48).cgColor)
            if frameRect.minY > 0 {
                ctx.fill(CGRect(x: 0, y: 0, width: rect.width, height: frameRect.minY))
                ctx.fill(CGRect(x: 0, y: frameRect.maxY, width: rect.width, height: rect.height - frameRect.maxY))
            }
            if frameRect.minX > 0 {
                ctx.fill(CGRect(x: 0, y: 0, width: frameRect.minX, height: rect.height))
                ctx.fill(CGRect(x: frameRect.maxX, y: 0, width: rect.width - frameRect.maxX, height: rect.height))
            }
            ctx.stroke(frameRect.insetBy(dx: 0.5, dy: 0.5))
        }
    }
}
