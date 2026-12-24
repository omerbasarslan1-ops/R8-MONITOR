import UIKit

/// Main Ultimate-Camera-Control-style cinema monitor screen.
/// Adapts automatically between iPad 4:3 (iPad mini 2, iOS 12.5.8) and iPhone widescreen/portrait (iPhone 13, iOS 26).
final class MonitorViewController: UIViewController {

    // MARK: - Clients & State
    private let ccapi = CCAPIClient()
    private let usbClient = USBCameraClient()
    private let scopesEngine = VideoScopesEngine()

    private var connectionMode: ConnectionMode = .demo
    private var exposure = CameraExposureState()
    private var showZebra = true
    private var zebraThreshold: Float = 95.0
    private var showPeaking = false
    private var showWaveform = true
    private var showHistogram = true
    private var aspectGuide: AspectGuide = .ratio16x9

    private var demoTimer: Timer?
    private var demoPhase: CGFloat = 0
    private var recTimer: Timer?
    private var recSeconds = 0
    private var isAnalyzingFrame = false

    // MARK: - Views
    private let statusDot = UIView()
    private let statusLabel = UILabel()
    private let modelLabel = UILabel()
    private let tallyBadge = UILabel()
    private let settingsButton = UIButton(type: .system)

    private let previewContainer = UIView()
    private let previewImageView = UIImageView()
    private let zebraImageView = UIImageView()
    private let peakingImageView = UIImageView()
    private let guideOverlay = AspectGuideOverlayView()

    private let waveformView = WaveformView()
    private let histogramView = HistogramView()

    private let isoButton = ControlPillButton(caption: "ISO", value: "800")
    private let shutterButton = ControlPillButton(caption: "SHUTTER", value: "1/50")
    private let apertureButton = ControlPillButton(caption: "IRIS", value: "f/2.8")
    private let wbButton = ControlPillButton(caption: "WB", value: "5600K")

    private let zebraToggle = ControlPillButton(caption: "ZEBRA", value: "95%")
    private let peakingToggle = ControlPillButton(caption: "PEAK", value: "OFF")
    private let guideToggle = ControlPillButton(caption: "GUIDE", value: "16:9")

    private let recordButton = UIButton(type: .custom)
    private let recordInner = UIView()

    private let mainStack = UIStackView()
    private let rightRailStack = UIStackView()
    private let bottomScopesStack = UIStackView()
    private let exposureBar = UIStackView()

    private var isCompactLayout = false
    private var waveformHeightConstraint: NSLayoutConstraint?

    override var prefersStatusBarHidden: Bool { return true }
    override var prefersHomeIndicatorAutoHidden: Bool { return true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MonitorPalette.background
        ccapi.delegate = self
        usbClient.delegate = self

        buildHierarchy()
        wireActions()
        applyLayoutMode(for: view.bounds.size)
        startCurrentMode()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.applyLayoutMode(for: size)
        })
    }

    deinit {
        demoTimer?.invalidate()
        recTimer?.invalidate()
        ccapi.stop()
        usbClient.stop()
    }

    // MARK: - UI Setup

    private func buildHierarchy() {
        // Top Status Bar
        let topBar = UIView()
        topBar.backgroundColor = MonitorPalette.surface
        topBar.layer.borderColor = MonitorPalette.border.cgColor
        topBar.layer.borderWidth = 1
        topBar.layer.cornerRadius = 8
        topBar.translatesAutoresizingMaskIntoConstraints = false

        statusDot.backgroundColor = MonitorPalette.accentAmber
        statusDot.layer.cornerRadius = 5
        statusDot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            statusDot.widthAnchor.constraint(equalToConstant: 10),
            statusDot.heightAnchor.constraint(equalToConstant: 10)
        ])

        statusLabel.text = "DEMO FEED"
        statusLabel.font = MonitorPalette.monoFont(size: 11, weight: .bold)
        statusLabel.textColor = MonitorPalette.textPrimary

        modelLabel.text = "EOS R8  •  \(exposure.frameRate)"
        modelLabel.font = MonitorPalette.monoFont(size: 11, weight: .medium)
        modelLabel.textColor = MonitorPalette.textMuted

        tallyBadge.text = "STBY  00:00:00"
        tallyBadge.font = MonitorPalette.monoFont(size: 12, weight: .bold)
        tallyBadge.textColor = MonitorPalette.textPrimary
        tallyBadge.textAlignment = .center
        tallyBadge.backgroundColor = MonitorPalette.surfaceElevated
        tallyBadge.layer.cornerRadius = 6
        tallyBadge.clipsToBounds = true
        tallyBadge.translatesAutoresizingMaskIntoConstraints = false
        tallyBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 118).isActive = true
        tallyBadge.heightAnchor.constraint(equalToConstant: 26).isActive = true

        settingsButton.setTitle("CONFIG", for: .normal)
        settingsButton.titleLabel?.font = MonitorPalette.monoFont(size: 11, weight: .bold)
        settingsButton.setTitleColor(MonitorPalette.accentAmber, for: .normal)
        settingsButton.backgroundColor = MonitorPalette.accentAmber.withAlphaComponent(0.14)
        settingsButton.layer.cornerRadius = 6
        settingsButton.layer.borderColor = MonitorPalette.accentAmber.withAlphaComponent(0.5).cgColor
        settingsButton.layer.borderWidth = 1
        settingsButton.contentEdgeInsets = UIEdgeInsets(top: 5, left: 10, bottom: 5, right: 10)

        let leftStatus = UIStackView(arrangedSubviews: [statusDot, statusLabel, modelLabel])
        leftStatus.axis = .horizontal
        leftStatus.alignment = .center
        leftStatus.spacing = 8

        let topContent = UIStackView(arrangedSubviews: [leftStatus, tallyBadge, settingsButton])
        topContent.axis = .horizontal
        topContent.alignment = .center
        topContent.distribution = .equalSpacing
        topContent.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(topContent)

        NSLayoutConstraint.activate([
            topBar.heightAnchor.constraint(equalToConstant: 42),
            topContent.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 12),
            topContent.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -12),
            topContent.centerYAnchor.constraint(equalTo: topBar.centerYAnchor)
        ])

        // Preview Canvas
        previewContainer.backgroundColor = .black
        previewContainer.layer.cornerRadius = 10
        previewContainer.layer.borderWidth = 2
        previewContainer.layer.borderColor = MonitorPalette.border.cgColor
        previewContainer.clipsToBounds = true
        previewContainer.translatesAutoresizingMaskIntoConstraints = false

        for iv in [previewImageView, zebraImageView, peakingImageView] {
            iv.contentMode = .scaleAspectFit
            iv.translatesAutoresizingMaskIntoConstraints = false
            previewContainer.addSubview(iv)
            NSLayoutConstraint.activate([
                iv.topAnchor.constraint(equalTo: previewContainer.topAnchor),
                iv.leadingAnchor.constraint(equalTo: previewContainer.leadingAnchor),
                iv.trailingAnchor.constraint(equalTo: previewContainer.trailingAnchor),
                iv.bottomAnchor.constraint(equalTo: previewContainer.bottomAnchor)
            ])
        }

        guideOverlay.translatesAutoresizingMaskIntoConstraints = false
        previewContainer.addSubview(guideOverlay)
        NSLayoutConstraint.activate([
            guideOverlay.topAnchor.constraint(equalTo: previewContainer.topAnchor),
            guideOverlay.leadingAnchor.constraint(equalTo: previewContainer.leadingAnchor),
            guideOverlay.trailingAnchor.constraint(equalTo: previewContainer.trailingAnchor),
            guideOverlay.bottomAnchor.constraint(equalTo: previewContainer.bottomAnchor)
        ])

        // Record Button
        recordButton.backgroundColor = UIColor(white: 0.14, alpha: 1.0)
        recordButton.layer.cornerRadius = 34
        recordButton.layer.borderWidth = 3
        recordButton.layer.borderColor = MonitorPalette.textPrimary.cgColor
        recordButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            recordButton.widthAnchor.constraint(equalToConstant: 68),
            recordButton.heightAnchor.constraint(equalToConstant: 68)
        ])

        recordInner.backgroundColor = MonitorPalette.accentRed
        recordInner.layer.cornerRadius = 22
        recordInner.isUserInteractionEnabled = false
        recordInner.translatesAutoresizingMaskIntoConstraints = false
        recordButton.addSubview(recordInner)
        NSLayoutConstraint.activate([
            recordInner.centerXAnchor.constraint(equalTo: recordButton.centerXAnchor),
            recordInner.centerYAnchor.constraint(equalTo: recordButton.centerYAnchor),
            recordInner.widthAnchor.constraint(equalToConstant: 44),
            recordInner.heightAnchor.constraint(equalToConstant: 44)
        ])

        // Tool toggles & exposure pills
        zebraToggle.isActiveTool = showZebra
        peakingToggle.isActiveTool = showPeaking
        guideToggle.isActiveTool = aspectGuide != .off

        exposureBar.axis = .horizontal
        exposureBar.spacing = 8
        exposureBar.distribution = .fillEqually
        [isoButton, shutterButton, apertureButton, wbButton].forEach { exposureBar.addArrangedSubview($0) }

        let toolsBar = UIStackView(arrangedSubviews: [zebraToggle, peakingToggle, guideToggle])
        toolsBar.axis = .horizontal
        toolsBar.spacing = 8
        toolsBar.distribution = .fillEqually

        // Bottom Scopes Dock
        bottomScopesStack.axis = .horizontal
        bottomScopesStack.spacing = 8
        bottomScopesStack.distribution = .fillEqually
        bottomScopesStack.translatesAutoresizingMaskIntoConstraints = false
        waveformView.translatesAutoresizingMaskIntoConstraints = false
        histogramView.translatesAutoresizingMaskIntoConstraints = false
        bottomScopesStack.addArrangedSubview(waveformView)
        bottomScopesStack.addArrangedSubview(histogramView)
        waveformHeightConstraint = bottomScopesStack.heightAnchor.constraint(equalToConstant: 112)
        waveformHeightConstraint?.isActive = true

        // Right Thumb Rail
        let recContainer = UIView()
        recContainer.translatesAutoresizingMaskIntoConstraints = false
        recContainer.addSubview(recordButton)
        NSLayoutConstraint.activate([
            recordButton.centerXAnchor.constraint(equalTo: recContainer.centerXAnchor),
            recordButton.centerYAnchor.constraint(equalTo: recContainer.centerYAnchor),
            recContainer.heightAnchor.constraint(greaterThanOrEqualToConstant: 78)
        ])

        rightRailStack.axis = .vertical
        rightRailStack.spacing = 8
        rightRailStack.distribution = .fill
        rightRailStack.translatesAutoresizingMaskIntoConstraints = false
        rightRailStack.addArrangedSubview(recContainer)
        rightRailStack.addArrangedSubview(toolsBar)
        rightRailStack.widthAnchor.constraint(greaterThanOrEqualToConstant: 168).isActive = true

        // Center Content Row (Preview + Rail)
        let centerColumn = UIStackView(arrangedSubviews: [previewContainer, exposureBar, bottomScopesStack])
        centerColumn.axis = .vertical
        centerColumn.spacing = 8

        mainStack.axis = .horizontal
        mainStack.spacing = 10
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(centerColumn)
        mainStack.addArrangedSubview(rightRailStack)

        let rootStack = UIStackView(arrangedSubviews: [topBar, mainStack])
        rootStack.axis = .vertical
        rootStack.spacing = 8
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(rootStack)

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            rootStack.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 10),
            rootStack.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -10),
            rootStack.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8)
        ])
    }

    private func applyLayoutMode(for size: CGSize) {
        let isPortrait = size.height > size.width
        let aspect = max(size.width, size.height) / max(1, min(size.width, size.height))
        let isIPadFourThree = UIDevice.current.userInterfaceIdiom == .pad || aspect < 1.55
        isCompactLayout = !isIPadFourThree

        if isPortrait {
            mainStack.axis = .vertical
            rightRailStack.axis = .horizontal
            waveformHeightConstraint?.constant = 96
        } else {
            mainStack.axis = .horizontal
            rightRailStack.axis = .vertical
            waveformHeightConstraint?.constant = isIPadFourThree ? 128 : 88
        }

        bottomScopesStack.isHidden = (!showWaveform && !showHistogram)
        waveformView.isHidden = !showWaveform
        histogramView.isHidden = !showHistogram
    }

    private func wireActions() {
        settingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        recordButton.addTarget(self, action: #selector(recordTapped), for: .touchUpInside)
        zebraToggle.addTarget(self, action: #selector(zebraTapped), for: .touchUpInside)
        peakingToggle.addTarget(self, action: #selector(peakingTapped), for: .touchUpInside)
        guideToggle.addTarget(self, action: #selector(guideTapped), for: .touchUpInside)

        isoButton.addTarget(self, action: #selector(pickISO), for: .touchUpInside)
        shutterButton.addTarget(self, action: #selector(pickShutter), for: .touchUpInside)
        apertureButton.addTarget(self, action: #selector(pickAperture), for: .touchUpInside)
        wbButton.addTarget(self, action: #selector(pickWB), for: .touchUpInside)
    }

    // MARK: - Transport Switching

    private func startCurrentMode() {
        demoTimer?.invalidate()
        demoTimer = nil
        ccapi.stop()
        usbClient.stop()

        switch connectionMode {
        case .demo:
            updateStatus("DEMO FEED", color: MonitorPalette.accentAmber)
            demoTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.demoPhase += 0.08
                let frame = VideoScopesEngine.makeDemoFrame(phase: self.demoPhase)
                self.ingestFrame(frame)
            }
        case .wifiCCAPI:
            updateStatus("CONNECTING…", color: MonitorPalette.accentCyan)
            ccapi.connect()
        case .usbPTP:
            updateStatus("USB SCAN", color: MonitorPalette.accentCyan)
            usbClient.startScanning()
        }
    }

    private func updateStatus(_ text: String, color: UIColor) {
        statusLabel.text = text.uppercased()
        statusDot.backgroundColor = color
    }

    private func ingestFrame(_ image: UIImage) {
        previewImageView.image = image
        guard !isAnalyzingFrame else { return }
        isAnalyzingFrame = true

        scopesEngine.analyze(
            image: image,
            showZebra: showZebra,
            zebraThresholdIRE: zebraThreshold,
            showPeaking: showPeaking
        ) { [weak self] result in
            guard let self = self else { return }
            self.isAnalyzingFrame = false
            self.zebraImageView.image = self.showZebra ? result.zebraOverlayImage : nil
            self.peakingImageView.image = self.showPeaking ? result.peakingOverlayImage : nil
            if self.showWaveform {
                self.waveformView.maxIRE = result.maxLumaIRE
                self.waveformView.waveformColumns = result.waveformColumns
            }
            if self.showHistogram {
                self.histogramView.bins = result.histogramBins
            }
        }
    }

    // MARK: - Actions

    @objc private func openSettings() {
        let vc = SettingsViewController()
        vc.delegate = self
        vc.currentMode = connectionMode
        vc.currentHost = ccapi.host
        vc.currentPort = ccapi.port
        vc.zebraThreshold = zebraThreshold
        vc.showWaveform = showWaveform
        vc.showHistogram = showHistogram
        vc.modalPresentationStyle = .formSheet
        present(vc, animated: true)
    }

    @objc private func recordTapped() {
        if connectionMode == .wifiCCAPI {
            ccapi.toggleRecording()
        } else {
            // Toggle tally locally in Demo / preview mode
            exposure.isRecording.toggle()
            updateRecordingUI()
        }
    }

    private func updateRecordingUI() {
        let rec = exposure.isRecording
        UIView.animate(withDuration: 0.18) {
            self.recordInner.layer.cornerRadius = rec ? 6 : 22
            self.recordInner.transform = rec ? CGAffineTransform(scaleX: 0.72, y: 0.72) : .identity
            self.previewContainer.layer.borderColor = rec ? MonitorPalette.accentRed.cgColor : MonitorPalette.border.cgColor
        }

        if rec {
            recSeconds = 0
            tallyBadge.backgroundColor = MonitorPalette.accentRed
            tallyBadge.textColor = .white
            updateTallyClock()
            recTimer?.invalidate()
            recTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.recSeconds += 1
                self.updateTallyClock()
            }
        } else {
            recTimer?.invalidate()
            recTimer = nil
            tallyBadge.backgroundColor = MonitorPalette.surfaceElevated
            tallyBadge.textColor = MonitorPalette.textPrimary
            tallyBadge.text = "STBY  00:00:00"
        }
    }

    private func updateTallyClock() {
        let h = recSeconds / 3600
        let m = (recSeconds % 3600) / 60
        let s = recSeconds % 60
        tallyBadge.text = String(format: "REC  %02d:%02d:%02d", h, m, s)
    }

    @objc private func zebraTapped() {
        showZebra.toggle()
        zebraToggle.isActiveTool = showZebra
        zebraToggle.setValue(showZebra ? "\(Int(round(zebraThreshold)))%" : "OFF")
        if !showZebra { zebraImageView.image = nil }
    }

    @objc private func peakingTapped() {
        showPeaking.toggle()
        peakingToggle.isActiveTool = showPeaking
        peakingToggle.setValue(showPeaking ? "ON" : "OFF")
        if !showPeaking { peakingImageView.image = nil }
    }

    @objc private func guideTapped() {
        aspectGuide = aspectGuide.next()
        guideOverlay.guide = aspectGuide
        guideToggle.isActiveTool = aspectGuide != .off
        guideToggle.setValue(aspectGuide.label)
    }

    private func presentParameterPicker(title: String, options: [String], path: String, sourceView: UIView) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for opt in options {
            alert.addAction(UIAlertAction(title: opt, style: .default) { [weak self] _ in
                guard let self = self else { return }
                if self.connectionMode == .wifiCCAPI {
                    self.ccapi.setParameter(path: path, value: opt)
                } else {
                    switch path {
                    case "iso": self.exposure.iso = opt
                    case "tv": self.exposure.shutterSpeed = opt
                    case "av": self.exposure.aperture = opt
                    case "wb": self.exposure.whiteBalance = opt
                    default: break
                    }
                    self.refreshExposureLabels()
                }
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let pop = alert.popoverPresentationController {
            pop.sourceView = sourceView
            pop.sourceRect = sourceView.bounds
        }
        present(alert, animated: true)
    }

    @objc private func pickISO() {
        presentParameterPicker(title: "ISO", options: exposure.availableISO, path: "iso", sourceView: isoButton)
    }

    @objc private func pickShutter() {
        presentParameterPicker(title: "Shutter Speed", options: exposure.availableShutter, path: "tv", sourceView: shutterButton)
    }

    @objc private func pickAperture() {
        presentParameterPicker(title: "Aperture", options: exposure.availableAperture, path: "av", sourceView: apertureButton)
    }

    @objc private func pickWB() {
        presentParameterPicker(title: "White Balance", options: exposure.availableWB, path: "wb", sourceView: wbButton)
    }

    private func refreshExposureLabels() {
        isoButton.setValue(exposure.iso)
        shutterButton.setValue(exposure.shutterSpeed)
        apertureButton.setValue(exposure.aperture)
        wbButton.setValue(exposure.whiteBalance)
        modelLabel.text = "\(exposure.modelName)  •  \(exposure.frameRate)"
    }

    private func showBannerAlert(_ message: String) {
        let alert = UIAlertController(title: "Camera Connection", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Delegates

extension MonitorViewController: CCAPIClientDelegate {
    func ccapiDidUpdateStatus(_ status: String, isConnected: Bool) {
        updateStatus(status, color: isConnected ? MonitorPalette.accentGreen : MonitorPalette.accentAmber)
    }

    func ccapiDidReceiveFrame(_ image: UIImage) {
        ingestFrame(image)
    }

    func ccapiDidUpdateState(_ state: CameraExposureState) {
        let recChanged = state.isRecording != exposure.isRecording
        exposure = state
        refreshExposureLabels()
        if recChanged { updateRecordingUI() }
    }

    func ccapiDidFailWithError(_ message: String) {
        showBannerAlert(message)
    }
}

extension MonitorViewController: USBCameraClientDelegate {
    func usbDidUpdateStatus(_ status: String, isConnected: Bool) {
        updateStatus(status, color: isConnected ? MonitorPalette.accentGreen : MonitorPalette.accentAmber)
    }

    func usbDidFailWithError(_ message: String) {
        showBannerAlert(message)
    }
}

extension MonitorViewController: SettingsViewControllerDelegate {
    func settingsDidApply(
        mode: ConnectionMode,
        host: String,
        port: Int,
        zebraThreshold: Float,
        showWaveform: Bool,
        showHistogram: Bool
    ) {
        self.connectionMode = mode
        self.ccapi.host = host
        self.ccapi.port = port
        self.zebraThreshold = zebraThreshold
        self.showWaveform = showWaveform
        self.showHistogram = showHistogram
        zebraToggle.setValue(showZebra ? "\(Int(round(zebraThreshold)))%" : "OFF")
        applyLayoutMode(for: view.bounds.size)
        startCurrentMode()
    }
}
