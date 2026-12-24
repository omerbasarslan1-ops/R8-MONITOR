import UIKit

protocol SettingsViewControllerDelegate: AnyObject {
    func settingsDidApply(
        mode: ConnectionMode,
        host: String,
        port: Int,
        zebraThreshold: Float,
        showWaveform: Bool,
        showHistogram: Bool
    )
}

final class SettingsViewController: UIViewController {

    weak var delegate: SettingsViewControllerDelegate?

    var currentMode: ConnectionMode = .demo
    var currentHost: String = "192.168.1.2"
    var currentPort: Int = 8080
    var zebraThreshold: Float = 95.0
    var showWaveform: Bool = true
    var showHistogram: Bool = true

    private let modeControl = UISegmentedControl(items: ["Demo", "Wi-Fi CCAPI", "USB (iOS 13+)"])
    private let hostField = UITextField()
    private let portField = UITextField()
    private let zebraSlider = UISlider()
    private let zebraValueLabel = UILabel()
    private let waveformSwitch = UISwitch()
    private let histogramSwitch = UISwitch()
    private let noteLabel = UILabel()

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MonitorPalette.background
        setupUI()
    }

    private func setupUI() {
        let header = UILabel()
        header.text = "R8 MONITOR SETTINGS"
        header.font = MonitorPalette.monoFont(size: 16, weight: .bold)
        header.textColor = MonitorPalette.textPrimary

        let closeBtn = UIButton(type: .system)
        closeBtn.setTitle("Apply", for: .normal)
        closeBtn.titleLabel?.font = MonitorPalette.monoFont(size: 15, weight: .bold)
        closeBtn.setTitleColor(MonitorPalette.accentAmber, for: .normal)
        closeBtn.addTarget(self, action: #selector(applyTapped), for: .touchUpInside)

        let topBar = UIStackView(arrangedSubviews: [header, closeBtn])
        topBar.axis = .horizontal
        topBar.distribution = .equalSpacing
        topBar.alignment = .center

        // Mode picker
        modeControl.selectedSegmentIndex = currentMode.rawValue
        modeControl.tintColor = MonitorPalette.accentAmber
        modeControl.addTarget(self, action: #selector(modeChanged), for: .valueChanged)

        // IP / Port inputs
        configureField(hostField, placeholder: "192.168.1.2", text: currentHost)
        configureField(portField, placeholder: "8080", text: "\(currentPort)")
        portField.keyboardType = .numberPad

        let netRow = UIStackView(arrangedSubviews: [
            labeledStack("EOS R8 IP Address", hostField),
            labeledStack("CCAPI Port", portField)
        ])
        netRow.axis = .horizontal
        netRow.spacing = 12
        netRow.distribution = .fillProportionally

        // Zebra threshold
        zebraSlider.minimumValue = 70
        zebraSlider.maximumValue = 100
        zebraSlider.value = zebraThreshold
        zebraSlider.minimumTrackTintColor = MonitorPalette.accentAmber
        zebraSlider.addTarget(self, action: #selector(zebraChanged), for: .valueChanged)
        zebraValueLabel.text = "Zebra Threshold: \(Int(zebraThreshold))% IRE"
        zebraValueLabel.font = MonitorPalette.monoFont(size: 12, weight: .medium)
        zebraValueLabel.textColor = MonitorPalette.textPrimary

        // Scopes switches
        waveformSwitch.isOn = showWaveform
        waveformSwitch.onTintColor = MonitorPalette.accentGreen
        histogramSwitch.isOn = showHistogram
        histogramSwitch.onTintColor = MonitorPalette.accentAmber

        let waveRow = switchRow("Show Luma Waveform", waveformSwitch)
        let histRow = switchRow("Show Histogram", histogramSwitch)

        // Guidance box
        noteLabel.numberOfLines = 0
        noteLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        noteLabel.textColor = MonitorPalette.textMuted
        updateNoteText()

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView(arrangedSubviews: [
            topBar,
            labeledStack("Connection Transport", modeControl),
            netRow,
            zebraValueLabel,
            zebraSlider,
            waveRow,
            histRow,
            noteLabel
        ])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: safe.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: safe.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor, constant: -24),
            stack.widthAnchor.constraint(equalTo: scroll.widthAnchor, constant: -40)
        ])
    }

    private func configureField(_ field: UITextField, placeholder: String, text: String) {
        field.placeholder = placeholder
        field.text = text
        field.textColor = MonitorPalette.textPrimary
        field.backgroundColor = MonitorPalette.surfaceElevated
        field.font = MonitorPalette.monoFont(size: 14, weight: .medium)
        field.layer.cornerRadius = 8
        field.layer.borderWidth = 1
        field.layer.borderColor = MonitorPalette.border.cgColor
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(equalToConstant: 42).isActive = true
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
    }

    private func labeledStack(_ title: String, _ control: UIView) -> UIStackView {
        let lbl = UILabel()
        lbl.text = title.uppercased()
        lbl.font = MonitorPalette.monoFont(size: 10, weight: .bold)
        lbl.textColor = MonitorPalette.textMuted
        let st = UIStackView(arrangedSubviews: [lbl, control])
        st.axis = .vertical
        st.spacing = 6
        return st
    }

    private func switchRow(_ title: String, _ toggle: UISwitch) -> UIStackView {
        let lbl = UILabel()
        lbl.text = title
        lbl.font = MonitorPalette.monoFont(size: 13, weight: .medium)
        lbl.textColor = MonitorPalette.textPrimary
        let row = UIStackView(arrangedSubviews: [lbl, toggle])
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing
        return row
    }

    @objc private func modeChanged() {
        updateNoteText()
    }

    @objc private func zebraChanged() {
        zebraValueLabel.text = "Zebra Threshold: \(Int(round(zebraSlider.value)))% IRE"
    }

    private func updateNoteText() {
        let mode = ConnectionMode(rawValue: modeControl.selectedSegmentIndex) ?? .demo
        switch mode {
        case .demo:
            noteLabel.text = "Demo Feed renders a moving high-contrast cinema test chart so you can verify Zebras, Focus Peaking, Waveform, Histogram, and 4:3/iPhone layouts before pairing the Canon EOS R8."
        case .wifiCCAPI:
            noteLabel.text = "Canon EOS R8 Wi-Fi (CCAPI): Recommended for iPad mini 2 (iOS 12.5.8) and iPhone 13. Connect both devices to the same Wi-Fi (or R8 access point), enable CCAPI on the R8, and enter the camera's IP (default 192.168.1.2:8080)."
        case .usbPTP:
            if USBCameraClient.isSupportedOnDevice {
                noteLabel.text = "USB PTP (iOS 13+): Supported on this device. Connect your EOS R8 via a Lightning-to-USB-3 Camera Adapter + USB-C data cable. Set EOS R8 menu 'Choose USB connection app' to 'Photo Import/Remote Control'."
            } else {
                noteLabel.text = "USB PTP is NOT available on iOS 12.5.8 (Apple introduced ImageCaptureCore USB APIs in iOS 13.0). Switch to Wi-Fi CCAPI on iPad mini 2."
            }
        }
    }

    @objc private func applyTapped() {
        let mode = ConnectionMode(rawValue: modeControl.selectedSegmentIndex) ?? .demo
        let host = (hostField.text?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "192.168.1.2"
        let port = Int(portField.text ?? "8080") ?? 8080
        delegate?.settingsDidApply(
            mode: mode,
            host: host,
            port: port,
            zebraThreshold: zebraSlider.value,
            showWaveform: waveformSwitch.isOn,
            showHistogram: histogramSwitch.isOn
        )
        dismiss(animated: true)
    }
}
