// Gestión de notificaciones del sistema y sus acciones.
import Cocoa
import UserNotifications

// ------------------------- notificaciones -------------------------
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()
    static let categoriaAviso = "MIRLO_AVISO"
    static let accionSilenciar = "MIRLO_SILENCIAR_1H"
    static let accionAbrir = "MIRLO_ABRIR"
    var onOpenSettings: (() -> Void)?
    // Silenciar una regla concreta desde la propia notificación.
    var onSilenciar: ((String) -> Void)?
    // Abrir el menú de la barra desde la notificación.
    var onAbrir: (() -> Void)?
    private(set) var permiso: UNAuthorizationStatus = .notDetermined
    private var prepared = false

    func prepare() {
        guard !prepared else { return }
        prepared = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let silenciar = UNNotificationAction(
            identifier: Self.accionSilenciar,
            title: L("Silenciar 1 h")
        )
        let abrir = UNNotificationAction(
            identifier: Self.accionAbrir,
            title: L("Abrir Mirlo")
        )
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.categoriaAviso,
                actions: [silenciar, abrir],
                intentIdentifiers: [],
                options: []
            )
        ])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in
            self.refrescarPermiso(nil)
        }
    }

    // Permiso de notificaciones para los avisos configurables.
    func refrescarPermiso(_ completion: ((UNAuthorizationStatus) -> Void)? = nil) {
        UNUserNotificationCenter.current().getNotificationSettings { ajustes in
            DispatchQueue.main.async {
                self.permiso = ajustes.authorizationStatus
                completion?(ajustes.authorizationStatus)
            }
        }
    }

    func pedirPermiso(_ completion: ((Bool) -> Void)? = nil) {
        prepare()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            self.refrescarPermiso { _ in completion?(ok) }
        }
    }

    // Devuelve false si el sistema no permite notificaciones: el motor de
    // avisos usa entonces sonido + aviso visible en el menú.
    @discardableResult
    func enviar(titulo: String, cuerpo: String, reglaId: String? = nil) -> Bool {
        guard permiso == .authorized || permiso == .provisional else { return false }
        let content = UNMutableNotificationContent()
        content.title = titulo
        content.body = cuerpo
        content.sound = .default
        if let reglaId = reglaId {
            content.categoryIdentifier = Self.categoriaAviso
            content.userInfo = ["regla": reglaId]
        }
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
        return true
    }

    func reconnectNeeded() {
        prepare()
        let content = UNMutableNotificationContent()
        content.title = "Mirlo Weather"
        content.body = L("Vuelve a conectar tu cuenta de Netatmo para seguir viendo las lecturas.")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "mirlo-reconnect",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    #if !APPSTORE
    func updateAvailable(version: String) {
        prepare()
        let content = UNMutableNotificationContent()
        content.title = "Mirlo Weather \(version)"
        content.body = L("Hay una versión nueva disponible. Abre Ajustes para instalarla.")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "mirlo-update-\(version)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
    #endif

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if response.notification.request.identifier.hasPrefix("mirlo-update") {
            DispatchQueue.main.async { self.onOpenSettings?() }
        } else if response.actionIdentifier == Self.accionSilenciar,
                  let id = info["regla"] as? String {
            DispatchQueue.main.async { self.onSilenciar?(id) }
        } else if response.actionIdentifier == Self.accionAbrir
                    || response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            DispatchQueue.main.async { self.onAbrir?() }
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

