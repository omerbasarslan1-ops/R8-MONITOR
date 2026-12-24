import UIKit

protocol CCAPIClientDelegate: AnyObject {
    func ccapiDidUpdateStatus(_ status: String, isConnected: Bool)
    func ccapiDidReceiveFrame(_ image: UIImage)
    func ccapiDidUpdateState(_ state: CameraExposureState)
    func ccapiDidFailWithError(_ message: String)
}

/// Communicates with Canon EOS R8 over Wi-Fi using Canon's Camera Control API (CCAPI).
/// Fully compatible with iOS 12.0+ (uses classic URLSession, no async/await).
final class CCAPIClient {

    weak var delegate: CCAPIClientDelegate?

    var host: String = "192.168.1.2"
    var port: Int = 8080

    private let session: URLSession
    private let networkQueue = DispatchQueue(label: "com.r8monitor.ccapi", qos: .userInitiated)
    private var isStreaming = false
    private var currentState = CameraExposureState()
    private var settingsPollTimer: DispatchSourceTimer?

    private var baseURLString: String {
        return "http://\(host):\(port)"
    }

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 4.0
        config.timeoutIntervalForResource = 6.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    func connect() {
        stop()
        DispatchQueue.main.async {
            self.delegate?.ccapiDidUpdateStatus("Connecting \(self.host)…", isConnected: false)
        }

        fetchDeviceInfo { [weak self] success in
            guard let self = self else { return }
            if success {
                DispatchQueue.main.async {
                    self.delegate?.ccapiDidUpdateStatus("Connected (Wi-Fi)", isConnected: true)
                    self.delegate?.ccapiDidUpdateState(self.currentState)
                }
                self.startLiveView()
                self.startSettingsPolling()
            } else {
                DispatchQueue.main.async {
                    self.delegate?.ccapiDidUpdateStatus("Unreachable", isConnected: false)
                    self.delegate?.ccapiDidFailWithError(
                        "Could not reach CCAPI at \(self.baseURLString). Check EOS R8 Wi-Fi and verify CCAPI is enabled."
                    )
                }
            }
        }
    }

    func stop() {
        isStreaming = false
        settingsPollTimer?.cancel()
        settingsPollTimer = nil
    }

    // MARK: - Device & Settings

    private func fetchDeviceInfo(completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "\(baseURLString)/ccapi/ver100/deviceinformation") else {
            completion(false)
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"

        session.dataTask(with: req) { [weak self] data, response, error in
            guard let self = self,
                  error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(false)
                return
            }

            if let product = json["productname"] as? String {
                self.currentState.modelName = product
            }
            completion(true)
        }.resume()
    }

    private func startSettingsPolling() {
        settingsPollTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: networkQueue)
        timer.schedule(deadline: .now() + 0.5, repeating: 2.0)
        timer.setEventHandler { [weak self] in
            self?.fetchShootingSettings()
        }
        timer.resume()
        settingsPollTimer = timer
    }

    private func fetchShootingSettings() {
        guard let url = URL(string: "\(baseURLString)/ccapi/ver100/shooting/settings") else { return }
        session.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self,
                  error == nil,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return
            }

            if let isoDict = json["iso"] as? [String: Any], let val = isoDict["value"] as? String {
                self.currentState.iso = val
            }
            if let tvDict = json["tv"] as? [String: Any], let val = tvDict["value"] as? String {
                self.currentState.shutterSpeed = val
            }
            if let avDict = json["av"] as? [String: Any], let val = avDict["value"] as? String {
                self.currentState.aperture = val
            }
            if let wbDict = json["wb"] as? [String: Any], let val = wbDict["value"] as? String {
                self.currentState.whiteBalance = val
            }

            DispatchQueue.main.async {
                self.delegate?.ccapiDidUpdateState(self.currentState)
            }
        }.resume()
    }

    // MARK: - Live View (CCAPI Flip JPEG Loop)

    private func startLiveView() {
        guard let url = URL(string: "\(baseURLString)/ccapi/ver100/shooting/liveview") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["liveviewsize": "medium", "cameradisplay": "on"]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        session.dataTask(with: req) { [weak self] _, response, _ in
            guard let self = self else { return }
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                self.isStreaming = true
                self.pullNextFrame()
            } else {
                // Still try polling /flip in case live view was already enabled on body
                self.isStreaming = true
                self.pullNextFrame()
            }
        }.resume()
    }

    private func pullNextFrame() {
        guard isStreaming,
              let url = URL(string: "\(baseURLString)/ccapi/ver100/shooting/liveview/flip") else {
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.cachePolicy = .reloadIgnoringLocalCacheData

        session.dataTask(with: req) { [weak self] data, response, error in
            guard let self = self, self.isStreaming else { return }

            if let data = data,
               error == nil,
               let http = response as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let image = UIImage(data: data) {
                DispatchQueue.main.async {
                    self.delegate?.ccapiDidReceiveFrame(image)
                }
                self.networkQueue.asyncAfter(deadline: .now() + 0.03) {
                    self.pullNextFrame()
                }
            } else {
                // Back off slightly on transient errors so A7 / Wi-Fi isn't hammered
                self.networkQueue.asyncAfter(deadline: .now() + 0.25) {
                    self.pullNextFrame()
                }
            }
        }.resume()
    }

    // MARK: - Controls

    func toggleRecording() {
        let targetStart = !currentState.isRecording
        guard let url = URL(string: "\(baseURLString)/ccapi/ver100/shooting/control/recbutton") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = ["action": targetStart ? "start" : "stop"]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        session.dataTask(with: req) { [weak self] _, response, error in
            guard let self = self else { return }
            if error == nil, let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                self.currentState.isRecording = targetStart
                DispatchQueue.main.async {
                    self.delegate?.ccapiDidUpdateState(self.currentState)
                }
            } else {
                DispatchQueue.main.async {
                    self.delegate?.ccapiDidFailWithError("Record command rejected. Switch EOS R8 to Movie mode.")
                }
            }
        }.resume()
    }

    func setParameter(path: String, value: String) {
        guard let url = URL(string: "\(baseURLString)/ccapi/ver100/shooting/settings/\(path)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["value": value])

        session.dataTask(with: req) { [weak self] _, response, error in
            guard let self = self else { return }
            if error == nil, let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                switch path {
                case "iso": self.currentState.iso = value
                case "tv": self.currentState.shutterSpeed = value
                case "av": self.currentState.aperture = value
                case "wb": self.currentState.whiteBalance = value
                default: break
                }
                DispatchQueue.main.async {
                    self.delegate?.ccapiDidUpdateState(self.currentState)
                }
            }
        }.resume()
    }
}
