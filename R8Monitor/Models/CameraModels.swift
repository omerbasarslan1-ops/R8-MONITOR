import UIKit

enum ConnectionMode: Int {
    case demo = 0
    case wifiCCAPI = 1
    case usbPTP = 2

    var title: String {
        switch self {
        case .demo: return "Demo Feed"
        case .wifiCCAPI: return "Wi-Fi (CCAPI)"
        case .usbPTP: return "USB (iOS 13+)"
        }
    }
}

enum AspectGuide: Int {
    case off = 0
    case ratio16x9 = 1
    case ratio239 = 2
    case thirds = 3

    var label: String {
        switch self {
        case .off: return "OFF"
        case .ratio16x9: return "16:9"
        case .ratio239: return "2.39:1"
        case .thirds: return "3x3"
        }
    }

    func next() -> AspectGuide {
        return AspectGuide(rawValue: (self.rawValue + 1) % 4) ?? .off
    }
}

enum MonitorPalette {
    static let background = UIColor(red: 0.043, green: 0.047, blue: 0.055, alpha: 1.0)
    static let surface = UIColor(red: 0.082, green: 0.090, blue: 0.106, alpha: 1.0)
    static let surfaceElevated = UIColor(red: 0.125, green: 0.137, blue: 0.161, alpha: 1.0)
    static let border = UIColor(red: 0.200, green: 0.216, blue: 0.247, alpha: 1.0)
    static let textPrimary = UIColor(red: 0.945, green: 0.953, blue: 0.965, alpha: 1.0)
    static let textMuted = UIColor(red: 0.565, green: 0.600, blue: 0.659, alpha: 1.0)
    static let accentAmber = UIColor(red: 0.980, green: 0.720, blue: 0.200, alpha: 1.0)
    static let accentGreen = UIColor(red: 0.220, green: 0.878, blue: 0.486, alpha: 1.0)
    static let accentRed = UIColor(red: 0.937, green: 0.267, blue: 0.267, alpha: 1.0)
    static let accentCyan = UIColor(red: 0.240, green: 0.780, blue: 0.960, alpha: 1.0)

    static func monoFont(size: CGFloat, weight: UIFont.Weight = .semibold) -> UIFont {
        if #available(iOS 13.0, *) {
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        } else {
            return UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        }
    }
}

struct CameraExposureState {
    var modelName: String = "Canon EOS R8"
    var iso: String = "800"
    var shutterSpeed: String = "1/50"
    var aperture: String = "f/2.8"
    var whiteBalance: String = "5600K"
    var batteryText: String = "84%"
    var frameRate: String = "24p"
    var isRecording: Bool = false

    var availableISO: [String] = ["100", "200", "400", "800", "1600", "3200", "6400", "12800"]
    var availableShutter: [String] = ["1/25", "1/50", "1/60", "1/100", "1/125", "1/250", "1/500", "1/1000"]
    var availableAperture: [String] = ["f/1.8", "f/2.0", "f/2.8", "f/4.0", "f/5.6", "f/8.0", "f/11", "f/16"]
    var availableWB: [String] = ["auto", "daylight", "shade", "cloudy", "tungsten", "whitefluorescent", "colortemp"]
}
