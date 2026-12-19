// Ventana de conexión OAuth con Netatmo.
import Cocoa

final class ConnectWindow {
    let window: NSWindow
    var onConnect: (() -> Void)?

    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let spinner = NSProgressIndicator()
    private let connectButton = NSButton()
    private let closeButton = NSButton()
    private var idleTitle = L("Conectar con Netatmo")
    private var statusHeight: NSLayoutConstraint!
    private var spinnerHeight: NSLayoutConstraint!

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Mirlo Weather"
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.center()
        build()
    }

    var isVisible: Bool { window.isVisible }

    private func build() {
        guard let content = window.contentView else { return }

        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        let symbol = NSImage.SymbolConfiguration(pointSize: 46, weight: .regular)
        icon.image = NSImage(
            systemSymbolName: "thermometer.sun.fill",
            accessibilityDescription: nil
        )?.withSymbolConfiguration(symbol)
        icon.contentTintColor = .controlAccentColor
        icon.imageScaling = .scaleProportionallyUpOrDown

        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        bodyLabel.font = .systemFont(ofSize: 13)
        bodyLabel.textColor = .secondaryLabelColor
        bodyLabel.alignment = .center
        bodyLabel.maximumNumberOfLines = 3
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.alignment = .center
        statusLabel.maximumNumberOfLines = 2
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.stringValue = ""

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.isHidden = true

        connectButton.title = idleTitle
        connectButton.bezelStyle = .rounded
        connectButton.controlSize = .large
        connectButton.keyEquivalent = "\r"
        connectButton.target = self
        connectButton.action = #selector(connectPressed)
        connectButton.translatesAutoresizingMaskIntoConstraints = false

        closeButton.title = L("Ahora no")
        closeButton.bezelStyle = .rounded
        closeButton.target = self
        closeButton.action = #selector(closePressed)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(icon)
        content.addSubview(titleLabel)
        content.addSubview(bodyLabel)
        content.addSubview(spinner)
        content.addSubview(statusLabel)
        content.addSubview(connectButton)
        content.addSubview(closeButton)

        statusHeight = statusLabel.heightAnchor.constraint(equalToConstant: 0)
        spinnerHeight = spinner.heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            icon.topAnchor.constraint(equalTo: content.topAnchor, constant: 30),
            icon.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            icon.widthAnchor.constraint(equalToConstant: 56),
            icon.heightAnchor.constraint(equalToConstant: 56),

            titleLabel.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 32),
            titleLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -32),

            bodyLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            bodyLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 36),
            bodyLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -36),
            bodyLabel.heightAnchor.constraint(equalToConstant: 38),

            spinner.topAnchor.constraint(equalTo: bodyLabel.bottomAnchor, constant: 10),
            spinner.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            spinner.widthAnchor.constraint(equalToConstant: 16),
            spinnerHeight,

            statusLabel.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 32),
            statusLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -32),
            statusHeight,

            connectButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 12),
            connectButton.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            connectButton.widthAnchor.constraint(equalToConstant: 230),
            connectButton.heightAnchor.constraint(equalToConstant: 34),

            closeButton.topAnchor.constraint(equalTo: connectButton.bottomAnchor, constant: 8),
            closeButton.centerXAnchor.constraint(equalTo: content.centerXAnchor),
        ])
    }

    func configure(reconnect: Bool) {
        idleTitle = reconnect ? L("Reconectar con Netatmo") : L("Conectar con Netatmo")
        titleLabel.stringValue = reconnect
            ? L("Vuelve a conectar tu cuenta")
            : L("Conecta tu cuenta de Netatmo")
        bodyLabel.stringValue = reconnect
            ? L("Autoriza de nuevo el acceso de solo lectura. No se cambiará nada de tu casa ni de tu cuenta.")
            : L("Mirlo Weather leerá tu estación y tu termostato. Solo lectura: nunca cambia la calefacción ni la caldera.")
        statusLabel.stringValue = ""
        statusLabel.textColor = .secondaryLabelColor
        statusHeight.constant = 0
        spinnerHeight.constant = 0
        window.setContentSize(NSSize(width: 440, height: 300))
        connectButton.title = idleTitle
        connectButton.isEnabled = true
        closeButton.isEnabled = true
        spinner.stopAnimation(nil)
        spinner.isHidden = true
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    func setWaiting(_ message: String) {
        connectButton.isEnabled = false
        closeButton.isEnabled = false
        connectButton.title = L("Conectando…")
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.stringValue = message
        statusHeight.constant = 30
        spinnerHeight.constant = 16
        window.setContentSize(NSSize(width: 440, height: 340))
        spinner.isHidden = false
        spinner.startAnimation(nil)
    }

    func setError(_ message: String) {
        connectButton.isEnabled = true
        closeButton.isEnabled = true
        connectButton.title = L("Reintentar")
        statusLabel.textColor = .systemRed
        statusLabel.stringValue = message
        statusHeight.constant = 30
        spinnerHeight.constant = 0
        window.setContentSize(NSSize(width: 440, height: 340))
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        show()
    }

    func setSuccess() {
        connectButton.isEnabled = false
        closeButton.isEnabled = false
        connectButton.title = L("Conectado")
        statusLabel.textColor = .systemGreen
        statusLabel.stringValue = L("Cuenta conectada. Cargando lecturas…")
        statusHeight.constant = 30
        spinnerHeight.constant = 0
        window.setContentSize(NSSize(width: 440, height: 340))
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.window.close()
        }
    }

    @objc private func connectPressed() {
        onConnect?()
    }

    func close() {
        window.close()
    }

    @objc private func closePressed() {
        window.close()
    }
}

