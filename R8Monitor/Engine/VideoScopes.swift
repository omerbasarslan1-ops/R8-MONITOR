import UIKit
import CoreGraphics

struct ScopeAnalysisResult {
    let waveformColumns: [[Float]]   // normalized 0...1 luminance hits per column bucket
    let histogramBins: [Float]       // 32 normalized bins
    let zebraOverlayImage: UIImage?
    let peakingOverlayImage: UIImage?
    let maxLumaIRE: Int
}

/// Lightweight, A7/iOS-12-friendly video scopes engine.
/// Downsamples frames into a compact RGBA buffer for real-time Zebra, Peaking, Waveform, and Histogram.
final class VideoScopesEngine {

    private let processingQueue = DispatchQueue(label: "com.r8monitor.scopes", qos: .userInteractive)
    private let sampleWidth = 160
    private let sampleHeight = 90
    private let waveformColumnsCount = 64
    private let waveformRowsCount = 32
    private let histogramBinCount = 32

    func analyze(
        image: UIImage,
        showZebra: Bool,
        zebraThresholdIRE: Float,
        showPeaking: Bool,
        completion: @escaping (ScopeAnalysisResult) -> Void
    ) {
        guard let cgImage = image.cgImage else { return }

        processingQueue.async { [weak self] in
            guard let self = self else { return }

            let w = self.sampleWidth
            let h = self.sampleHeight
            let bytesPerPixel = 4
            let bytesPerRow = w * bytesPerPixel
            var pixels = [UInt8](repeating: 0, count: h * bytesPerRow)

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &pixels,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }

            ctx.interpolationQuality = .low
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

            // Initialize waveform grid & histogram
            var waveGrid = [[Float]](
                repeating: [Float](repeating: 0, count: self.waveformRowsCount),
                count: self.waveformColumnsCount
            )
            var hist = [Float](repeating: 0, count: self.histogramBinCount)
            var maxLuma: Float = 0

            var zebraPixels = showZebra ? [UInt8](repeating: 0, count: h * bytesPerRow) : []
            var peakingPixels = showPeaking ? [UInt8](repeating: 0, count: h * bytesPerRow) : []
            let threshold = max(0.5, min(1.0, zebraThresholdIRE / 100.0))

            var lumaBuffer = [Float](repeating: 0, count: w * h)

            for y in 0..<h {
                let rowOffset = y * bytesPerRow
                for x in 0..<w {
                    let i = rowOffset + x * 4
                    let r = Float(pixels[i]) / 255.0
                    let g = Float(pixels[i + 1]) / 255.0
                    let b = Float(pixels[i + 2]) / 255.0

                    // Rec. 709 luma
                    let yVal = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    lumaBuffer[y * w + x] = yVal
                    if yVal > maxLuma { maxLuma = yVal }

                    // Waveform bucket
                    let col = min(self.waveformColumnsCount - 1, (x * self.waveformColumnsCount) / w)
                    let row = min(self.waveformRowsCount - 1, Int(yVal * Float(self.waveformRowsCount - 1)))
                    waveGrid[col][row] += 1.0

                    // Histogram bin
                    let bin = min(self.histogramBinCount - 1, Int(yVal * Float(self.histogramBinCount - 1)))
                    hist[bin] += 1.0

                    // Zebra diagonal stripes
                    if showZebra && yVal >= threshold {
                        if ((x + y) % 6) < 2 {
                            zebraPixels[i] = 255
                            zebraPixels[i + 1] = 210
                            zebraPixels[i + 2] = 40
                            zebraPixels[i + 3] = 195
                        }
                    }
                }
            }

            // Simple Sobel-like focus peaking edge highlight
            if showPeaking {
                for y in 1..<(h - 1) {
                    let rowOffset = y * bytesPerRow
                    for x in 1..<(w - 1) {
                        let c = lumaBuffer[y * w + x]
                        let gx = abs(lumaBuffer[y * w + (x + 1)] - lumaBuffer[y * w + (x - 1)])
                        let gy = abs(lumaBuffer[(y + 1) * w + x] - lumaBuffer[(y - 1) * w + x])
                        let edge = gx + gy
                        if edge > 0.22 && c > 0.08 {
                            let i = rowOffset + x * 4
                            peakingPixels[i] = 56
                            peakingPixels[i + 1] = 235
                            peakingPixels[i + 2] = 128
                            peakingPixels[i + 3] = 225
                        }
                    }
                }
            }

            // Normalize waveform per column
            var maxWave: Float = 1.0
            for c in 0..<self.waveformColumnsCount {
                for r in 0..<self.waveformRowsCount {
                    if waveGrid[c][r] > maxWave { maxWave = waveGrid[c][r] }
                }
            }
            for c in 0..<self.waveformColumnsCount {
                for r in 0..<self.waveformRowsCount {
                    waveGrid[c][r] = min(1.0, (waveGrid[c][r] / maxWave) * 2.4)
                }
            }

            // Normalize histogram
            let maxHist = max(1.0, hist.max() ?? 1.0)
            for b in 0..<self.histogramBinCount {
                hist[b] = hist[b] / maxHist
            }

            let zebraImage = showZebra ? self.makeImage(from: &zebraPixels, width: w, height: h) : nil
            let peakingImage = showPeaking ? self.makeImage(from: &peakingPixels, width: w, height: h) : nil

            let result = ScopeAnalysisResult(
                waveformColumns: waveGrid,
                histogramBins: hist,
                zebraOverlayImage: zebraImage,
                peakingOverlayImage: peakingImage,
                maxLumaIRE: Int(round(maxLuma * 100.0))
            )

            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    private func makeImage(from buffer: inout [UInt8], width: Int, height: Int) -> UIImage? {
        let bytesPerRow = width * 4
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let outCG = ctx.makeImage() else {
            return nil
        }
        return UIImage(cgImage: outCG)
    }

    /// Generates a synthetic cinema test frame for Demo Mode (no camera required).
    static func makeDemoFrame(phase: CGFloat) -> UIImage {
        let size = CGSize(width: 640, height: 360)
        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else {
            UIGraphicsEndImageContext()
            return UIImage()
        }

        // Sky-to-shadow cinema gradient
        let colors = [
            UIColor(red: 0.08, green: 0.14, blue: 0.24, alpha: 1.0).cgColor,
            UIColor(red: 0.18, green: 0.28, blue: 0.38, alpha: 1.0).cgColor,
            UIColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1.0).cgColor
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }

        // Moving bright highlight orb to trigger zebras + waveform movement
        let orbX = size.width * (0.28 + 0.44 * (0.5 + 0.5 * sin(phase)))
        let orbY = size.height * 0.32
        let orbRect = CGRect(x: orbX - 75, y: orbY - 75, width: 150, height: 150)
        let orbColors = [
            UIColor(white: 1.0, alpha: 0.99).cgColor,
            UIColor(red: 1.0, green: 0.88, blue: 0.65, alpha: 0.85).cgColor,
            UIColor(red: 1.0, green: 0.72, blue: 0.35, alpha: 0.0).cgColor
        ] as CFArray
        if let orbGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: orbColors, locations: [0, 0.45, 1]) {
            ctx.drawRadialGradient(
                orbGrad,
                startCenter: CGPoint(x: orbX, y: orbY),
                startRadius: 5,
                endCenter: CGPoint(x: orbX, y: orbY),
                endRadius: 85,
                options: []
            )
        }

        // Foreground silhouette subject + sharp edges for focus peaking
        ctx.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.07, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: 0, y: size.height * 0.68, width: size.width, height: size.height * 0.32))

        // Crisp focus chart bars
        let chartX: CGFloat = 110
        let chartY: CGFloat = 175
        for i in 0..<8 {
            let shade = CGFloat(i) / 7.0
            ctx.setFillColor(UIColor(white: shade, alpha: 1.0).cgColor)
            ctx.fill(CGRect(x: chartX + CGFloat(i) * 52, y: chartY, width: 46, height: 68))
        }

        let img = UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
        UIGraphicsEndImageContext()
        return img
    }
}
