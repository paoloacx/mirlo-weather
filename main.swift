// Mirlo Weather - app nativa de barra de menus para macOS (solo lectura).
//
// Cada persona conecta su propia cuenta de Netatmo con OAuth + PKCE contra un
// servicio propio en Cloudflare Workers. La app no guarda claves de Netatmo:
// solo recibe una credencial de instalación y la guarda en el Llavero.
//
// Configuracion: ~/.netatmo-free/config.json
// Credencial: Llavero, servicio "netatmo-free", cuenta "credential".
// Callback: netatmofree://oauth/callback
import Cocoa
import CryptoKit
import Security
import UniformTypeIdentifiers
import UserNotifications


final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let formatoRegistroAviso: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd/MM HH:mm"
        return f
    }()

    var cfg = Config.load()
    var credential: String?
    var datos: [String: Any]?
    // Respuesta tal cual del servicio. Se guarda para poder cambiar de
    // estación principal sin esperar a otra consulta.
    var datosBrutos: [String: Any]?
    // Cambia al cambiar de localidad para descartar respuestas antiguas.
    var generacionLocalidad = 0
    var lastSuccess: Date?
    var lastAttempt: Date?
    var lastError: String?
    var caldera: CalderaRemota?
    var calderaCargada: Date?
    var calderaError: String?
    var sinCaldera = false
    var cargandoCaldera = false
    var needsReconnect = false
    var refreshing = false
    var connecting = false
    var pending: PendingOAuth?
    var pollTimer: Timer?
    var arranqueTimer: Timer?
    var arranqueIntentos = 0
    var pauseGeneration = 0
    var connectWindow: ConnectWindow?
    var statusCaldera: NSStatusItem?
    var alertTimer: Timer?
    var avisoPendiente: String?
    var avisoPendienteTimer: Timer?
    var avisoBarraHasta: Date?
    var avisoBarraTimer: Timer?

    lazy var motorAvisos: MotorAvisos = {
        let motor = MotorAvisos(config: cfg.avisos)
        motor.onConfigChanged = { [weak self, weak motor] in
            guard let self = self, let motor = motor else { return }
            self.cfg.avisos = motor.snapshot()
            self.cfg.save()
            self.reconstruirSubmenuAvisos()
        }
        motor.onAvisoVisible = { [weak self] texto in
            self?.mostrarAvisoPendiente(texto)
        }
        return motor
    }()

    var statusItem: NSStatusItem!
    var itCuenta: NSMenuItem!
    var itConectar: NSMenuItem!
    var itCambiarLocalidad: NSMenuItem!
    var itUsarLocalidad: NSMenuItem!
    var itConectarCuenta: NSMenuItem!
    var itAvisoPendiente: NSMenuItem!
    var itExterior: NSMenuItem!
    var itExtHumedad: NSMenuItem!
    var itExtMinMax: NSMenuItem!
    var itInterior: NSMenuItem!
    var itIntExtra: NSMenuItem!
    var itTermo: NSMenuItem!
    var itCaldera: NSMenuItem!
    var itCalderaHoy: NSMenuItem!
    var itEstacionCercana: NSMenuItem!
    var itFuenteLocalidad: NSMenuItem!
    var itFavViento: NSMenuItem!
    var itFavLluvia: NSMenuItem!
    var itActualizar: NSMenuItem!
    var itAvisos: NSMenuItem!
    var itGrafica: NSMenuItem!
    var vistaGrafica = VistaGrafica(frame: NSRect(x: 0, y: 0, width: 336, height: 164))
    var ventanaGrafica: NSWindow?
    var popupGrafica: NSPopUpButton?
    // true si el sistema recordó tamaño y posición de la gráfica; entonces no
    // se recoloca debajo del icono de la barra al abrirla.
    var graficaRestaurada = false
    var camposGraficaClaves: [String] = []
    // Histórico oficial de Netatmo (getmeasure) por campo. Si aún no hay
    // respuesta para un campo, la gráfica usa el historial local.
    var historialNetatmo: [String: (puntos: [(ts: Double, valor: Double)], cargado: Date)] = [:]
    var cargandoHistorial: Set<String> = []
    var intentoHistorial: [String: Date] = [:]
    var moduloSinHistorial: Set<String> = []
    #if !APPSTORE
    var itNuevaVersion: NSMenuItem!
    #endif
    var itAjustes: NSMenuItem!
    var itAvanzado: NSMenuItem!
    var itCambiarServicio: NSMenuItem!
    var itRestablecer: NSMenuItem!
    var rotacionTimer: Timer?
    var rotacionIndice: Int = 0
    var valorBarraRotado: String?
    var itemsModulosExt: [NSMenuItem] = []
    var itemsModulosInt: [NSMenuItem] = []
    var itemsModulosOtras: [NSMenuItem] = []
    var sepExteriorInterior: NSMenuItem!
    var sepInteriorCaldera: NSMenuItem!
    var sepEstaciones: NSMenuItem!
    var settingsWindow: SettingsWindow?
    var ventanaEstacion: BuscarEstacionWindow?
    var favoritoDatos: [String: Any]?
    var favoritoActualizado: Date?
    var favoritoError: String?
    var cargandoFavorito = false
    // Modo «solo localidad»: estaciones públicas alrededor del punto elegido.
    var onboardingWindow: OnboardingWindow?
    var selectorEstaciones: SelectorEstacionesWindow?
    var estacionesLocalidad: [[String: Any]] = []
    var composicionLocalidad: ComposicionLocalidad?
    var avisoLocalidad: String?
    #if !APPSTORE
    var availableRelease: AppRelease?
    var updateTimer: Timer?
    var checkingUpdate = false
    var updateStatus = L("Comprobación automática activada.")
    #endif

    struct PendingOAuth {
        let appState: String
        let verifier: String
        let serviceUrl: String
        let credential: String?
    }

    // ------------------------- ciclo de vida -------------------------
    func applicationDidFinishLaunching(_ notification: Notification) {
        credential = keychainRead()
        _ = motorAvisos
        buildStatusItem()
        buildMenu()
        instalarAtajosLocales()
        updateMenu()
        programarRotacionBarra()

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(despertar(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            NotificationPresenter.shared.prepare()
        }
        NotificationPresenter.shared.onOpenSettings = { [weak self] in
            self?.mostrarAjustes(nil)
        }
        NotificationPresenter.shared.onSilenciar = { [weak self] id in
            guard let self = self else { return }
            self.motorAvisos.silenciarRegla(
                id, hasta: Date().timeIntervalSince1970 + 3600)
            self.settingsWindow?.refrescarAvisos()
        }
        NotificationPresenter.shared.onAbrir = { [weak self] in
            self?.statusItem.button?.performClick(nil)
        }
        #if !APPSTORE
        scheduleUpdateChecks()
        #endif
        alertTimer = Timer.scheduledTimer(
            withTimeInterval: 60,
            repeats: true
        ) { [weak self] _ in
            self?.comprobarAvisosPeriodicos()
        }

        if modoLocalidad {
            refresh()
            reintentarArranque()
        } else if isConnected {
            refresh()
            reintentarArranque()
        } else if tieneConfiguracion {
            // Tras un reinicio el Llavero puede tardar en estar disponible o
            // la red aún no está lista: reintentamos sin esperar al polling.
            reintentarArranque()
        } else if cfg.modo == "localidad" && cfg.localidad == nil {
            // Configuración de localidad incompleta: volvemos a preguntar.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.mostrarOnboarding(localidad: true)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.mostrarOnboarding(localidad: false)
            }
        }
        startPolling()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if credential == nil {
            credential = keychainRead()
        }
        guard activo else { return }
        if datos == nil || lastError != nil {
            refresh()
        } else if let ultimo = lastSuccess,
                  Date().timeIntervalSince(ultimo) > 120 {
            refresh()
        }
    }

    // La app arranca con el Mac. El primer intento puede fallar porque el
    // Llavero esté bloqueado o la red todavía no exista; se reintenta durante
    // un par de minutos y se para en cuanto llega el primer dato.
    var tieneConfiguracion: Bool {
        !cfg.serviceUrl.isEmpty && !cfg.endpoint.isEmpty
    }

    func reintentarArranque() {
        arranqueTimer?.invalidate()
        arranqueIntentos = 0
        arranqueTimer = Timer.scheduledTimer(
            withTimeInterval: 10,
            repeats: true
        ) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }
            self.arranqueIntentos += 1
            if self.credential == nil {
                self.credential = keychainRead()
            }
            if self.modoLocalidad || self.isConnected {
                self.refresh()
            }
            if self.datos != nil || self.arranqueIntentos >= 12 {
                timer.invalidate()
                self.arranqueTimer = nil
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme?.lowercased() == "netatmofree" {
            handleCallback(url)
        }
    }

}

// ----------------------------- entrada -----------------------------
if CommandLine.arguments.contains("--version") {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "desconocida"
    print("Mirlo Weather \(version)")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
