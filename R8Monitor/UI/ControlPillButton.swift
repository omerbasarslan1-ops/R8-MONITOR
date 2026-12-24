import UIKit

final class ControlPillButton: UIButton {

    private let titleCaption = UILabel()
    private let valueLabel = UILabel()

    var isActiveTool: Bool = false {
        didSet { updateAppearance() }
    }

    init(caption: String, value: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = 8
        layer.borderWidth = 1

        titleCaption.text = caption.uppercased()
        titleCaption.font = MonitorPalette.monoFont(size: 9, weight: .bold)
        titleCaption.textColor = MonitorPalette.textMuted
        titleCaption.textAlignment = .center
        titleCaption.isUserInteractionEnabled = false

        valueLabel.text = value
        valueLabel.font = MonitorPalette.monoFont(size: 13, weight: .bold)
        valueLabel.textColor = MonitorPalette.textPrimary
        valueLabel.textAlignment = .center
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.7
        valueLabel.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [titleCaption, valueLabel])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 1
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setValue(_ value: String) {
        valueLabel.text = value
    }

    private func updateAppearance() {
        if isActiveTool {
            backgroundColor = MonitorPalette.accentAmber.withAlphaComponent(0.18)
            layer.borderColor = MonitorPalette.accentAmber.cgColor
            valueLabel.textColor = MonitorPalette.accentAmber
        } else {
            backgroundColor = MonitorPalette.surfaceElevated
            layer.borderColor = MonitorPalette.border.cgColor
            valueLabel.textColor = MonitorPalette.textPrimary
        }
    }
}
