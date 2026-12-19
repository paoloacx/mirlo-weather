// Configuración persistente y constantes globales de Mirlo Weather.
import Cocoa

// ----------------------------- constantes -----------------------------
#if APPSTORE
let CONFIG_DIR = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".mirlo-weather")
#else
let CONFIG_DIR = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".netatmo-free")
#endif
let CONFIG_PATH = CONFIG_DIR.appendingPathComponent("config.json")
#if APPSTORE
let KEYCHAIN_SERVICE = "com.paoloac.mirloweather"
#else
let KEYCHAIN_SERVICE = "netatmo-free"
#endif
let KEYCHAIN_ACCOUNT = "credential"
let APP_CALLBACK = "netatmofree://oauth/callback"
let POLL_DEFAULT = 300
let STALE_SECONDS: TimeInterval = 1200
let NETATMO_WEB = "https://my.netatmo.com/app/station"

// Servicio gratuito ya desplegado. La primera conexion lo usa por defecto;
// el menu permite cambiarlo.
let DEFAULT_SERVICE_URL = "https://netatmo-free-worker.paolocorreyero.workers.dev"


// ----------------------------- configuracion -----------------------------
// Estación pública de Netatmo elegida para cubrir sensores que no tenemos
// (lluvia y/o viento). Se guarda solo en el Mac: id público, nombre y
// coordenadas de la estación, nada de la cuenta.
struct FavoritoPublico {
    var id: String
    var nombre: String
    var lat: Double
    var lon: Double
    var distanciaKm: Double
    var tieneLluvia: Bool
    var tieneViento: Bool

    var etiqueta: String {
        let distancia = fmtNum(distanciaKm, 1)
        return "\(nombre) (\(distancia) km)"
    }

    var diccionario: [String: Any] {
        [
            "id": id,
            "nombre": nombre,
            "lat": lat,
            "lon": lon,
            "distancia_km": distanciaKm,
            "tiene_lluvia": tieneLluvia,
            "tiene_viento": tieneViento,
        ]
    }

    static func desde(_ raw: Any?) -> FavoritoPublico? {
        guard let d = raw as? [String: Any],
              let id = d["id"] as? String, !id.isEmpty,
              let lat = num(d["lat"]), let lon = num(d["lon"]) else { return nil }
        let nombre = (d["nombre"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return FavoritoPublico(
            id: id,
            nombre: nombre.isEmpty ? L("Estación cercana") : nombre,
            lat: lat,
            lon: lon,
            distanciaKm: num(d["distancia_km"]) ?? 0,
            tieneLluvia: (d["tiene_lluvia"] as? Bool) ?? false,
            tieneViento: (d["tiene_viento"] as? Bool) ?? false
        )
    }
}

struct Config {
    var serviceUrl: String = ""
    var endpoint: String = ""
    var installationId: String = ""
    var pollSeconds: Int = POLL_DEFAULT
    var barValue: String = "exterior"
    var rotarBarra: Bool = false
    var rotarBarraMinutos: Int = 2
    var polling: Bool = true
    var favorito: FavoritoPublico?
    // "cuenta" (OAuth de Netatmo) o "localidad" (estaciones públicas sin
    // cuenta). Vacío solo en el primer arranque, cuando se muestra la
    // ventana de bienvenida con las dos vías.
    var modo: String = ""
    var localidad: LocalidadConfig?
    // Localidades guardadas (hasta 5). `localidad` es la activa; esta lista
    // permite cambiar sin repetir la búsqueda de bienvenida.
    var localidades: [LocalidadConfig] = []
    // Estación principal en cuentas con varias. Vacío = la que elija Netatmo.
    var estacionPrincipal: String = ""
    #if !APPSTORE
    var autoUpdate: Bool = true
    var notifiedUpdate: String = ""
    #endif
    var highlight: Bool = false
    var highlightColor: String = "#FF9F0A"
    // "auto", "blanco" o "negro". El usuario puede forzar el color del texto
    // del resaltado si el automático no le convence con su color elegido.
    var highlightTextColor: String = "auto"
    var highlightItems: [String] = ["exterior", "interior", "caldera"]
    var graphField: String = "exterior.temperatura"
    // Sección elegida en la ventana única de Ajustes (general, barra,
    // estaciones, avisos o avanzado). Se restaura al volver a abrirla.
    var ajustesSection: String = "general"
    // La ventana de la gráfica se mantiene por encima del resto solo si el
    // usuario lo pide con el botón de la barra de herramientas.
    var graficaFlotante: Bool = false
    // "auto", "es" o "en".
    var idioma: String = "auto"
    // Verdadero cuando ya se ha retirado el inicio automático que registraban
    // las compilaciones anteriores sin preguntar. Solo se guarda una vez.
    var loginItemMigrado: Bool = false
    var avisos = ConfigAvisos()

    static func load() -> Config {
        var c = Config()
        var dirty = false
        if let data = try? Data(contentsOf: CONFIG_PATH),
           let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            let lang = d["idioma"] as? String ?? "auto"
            c.idioma = ["auto", "es", "en"].contains(lang) ? lang : "auto"
            IdiomaApp.aplicar(c.idioma, actualizarDefaults: false)
            c.loginItemMigrado = (d["login_item_migrado"] as? Bool) ?? false
            c.serviceUrl = d["service_url"] as? String ?? ""
            c.endpoint = d["endpoint"] as? String ?? ""
            c.installationId = d["installation_id"] as? String ?? ""
            c.pollSeconds = max(60, entero(d["poll_seconds"]) ?? POLL_DEFAULT)
            c.barValue = d["valor_barra"] as? String ?? "exterior"
            c.rotarBarra = (d["rotar_barra"] as? Bool) ?? false
            c.rotarBarraMinutos = max(1, min(60, entero(d["rotar_barra_minutos"]) ?? 2))
            // La pausa de consultas se ha retirado: una configuración antigua
            // con consultas pausadas no debe dejar la app sin datos.
            c.polling = true
            c.favorito = FavoritoPublico.desde(d["favorito_publico"])
            c.modo = d["modo"] as? String ?? ""
            c.localidad = LocalidadConfig.desde(d["localidad"])
            if let lista = d["localidades"] as? [[String: Any]] {
                c.localidades = lista.compactMap { LocalidadConfig.desde($0) }
            }
            c.estacionPrincipal = (d["estacion_principal"] as? String) ?? ""
            if c.modo != "cuenta" && c.modo != "localidad" {
                // Configuraciones anteriores no tienen «modo»: si ya había
                // una cuenta conectada, se mantiene el modo de siempre.
                if !c.endpoint.isEmpty {
                    c.modo = "cuenta"
                } else if c.localidad != nil {
                    c.modo = "localidad"
                } else {
                    c.modo = ""
                }
            }
            if c.modo == "localidad" {
                if c.localidad == nil {
                    c.modo = ""
                } else if c.serviceUrl.isEmpty {
                    c.serviceUrl = DEFAULT_SERVICE_URL
                }
            }
            #if !APPSTORE
            c.autoUpdate = (d["auto_update"] as? Bool) ?? true
            c.notifiedUpdate = d["notified_update"] as? String ?? ""
            #endif
            c.highlight = (d["destacar_datos"] as? Bool) ?? false
            c.highlightColor = d["color_destacado"] as? String ?? "#FF9F0A"
            let texto = d["texto_destacado"] as? String ?? "auto"
            c.highlightTextColor = ["auto", "blanco", "negro"].contains(texto)
                ? texto
                : "auto"
            if let items = d["destacar_items"] as? [String] {
                c.highlightItems = items
            } else if c.highlight {
                // Configuraciones anteriores resaltaban todo: empezamos con
                // los bloques principales para que el usuario elija el resto.
                c.highlightItems = ["exterior", "interior", "caldera"]
            } else {
                c.highlightItems = []
            }
            c.graphField = d["grafica_campo"] as? String ?? "exterior.temperatura"
            c.ajustesSection = d["ajustes_seccion"] as? String ?? "general"
            c.graficaFlotante = (d["grafica_flotante"] as? Bool) ?? false
            if let a = d["avisos"] as? [String: Any] {
                c.avisos = ConfigAvisos.desde(a)
            }
        } else {
            IdiomaApp.aplicar("auto", actualizarDefaults: false)
            c.avisos = ConfigAvisos()
            dirty = true
        }
        if c.installationId.isEmpty {
            c.installationId = UUID().uuidString.lowercased()
            dirty = true
        }
        // Migración: la localidad activa siempre forma parte de la lista.
        if migrarLocalidades(activa: c.localidad, lista: &c.localidades) {
            dirty = true
        }
        // Las compilaciones anteriores registraban el inicio automático en el
        // primer arranque sin consentimiento (App Store, 2.4.5(iii)). Al
        // actualizar se retira una sola vez; a partir de aquí solo se activa
        // si el usuario lo pide en Ajustes → General.
        if !c.loginItemMigrado {
            c.loginItemMigrado = true
            dirty = true
            if LoginItem.isEnabled {
                try? LoginItem.setEnabled(false)
            }
        }
        if dirty { c.save() }
        return c
    }

    // Guarda (o reemplaza por nombre) una localidad y la deja como activa.
    mutating func guardarLocalidad(_ nueva: LocalidadConfig) {
        if let indice = localidades.firstIndex(where: { $0.nombre == nueva.nombre }) {
            localidades[indice] = nueva
        } else {
            localidades.insert(nueva, at: 0)
        }
        if localidades.count > 5 {
            localidades = Array(localidades.prefix(5))
        }
        localidad = nueva
    }

    func save() {
        var d: [String: Any] = [
            "service_url": serviceUrl,
            "endpoint": endpoint,
            "installation_id": installationId,
            "poll_seconds": pollSeconds,
            "valor_barra": barValue,
            "rotar_barra": rotarBarra,
            "rotar_barra_minutos": rotarBarraMinutos,
            "consultas_iniciadas": polling,
            "destacar_datos": highlight,
            "color_destacado": highlightColor,
            "texto_destacado": highlightTextColor,
            "destacar_items": highlightItems,
            "grafica_campo": graphField,
            "grafica_flotante": graficaFlotante,
            "ajustes_seccion": ajustesSection,
            "idioma": idioma,
            "login_item_migrado": loginItemMigrado,
            "avisos": avisos.diccionario,
            "modo": modo,
        ]
        #if !APPSTORE
        d["auto_update"] = autoUpdate
        d["notified_update"] = notifiedUpdate
        #endif
        if let localidad = localidad {
            d["localidad"] = localidad.diccionario
        }
        d["localidades"] = localidades.map { $0.diccionario }
        d["estacion_principal"] = estacionPrincipal
        if let favorito = favorito {
            d["favorito_publico"] = favorito.diccionario
        }
        guard let data = try? JSONSerialization.data(
            withJSONObject: d,
            options: [.prettyPrinted, .sortedKeys]
        ) else { return }
        try? FileManager.default.createDirectory(
            at: CONFIG_DIR,
            withIntermediateDirectories: true
        )
        try? data.write(to: CONFIG_PATH, options: .atomic)
    }
}


// ----------------------------- app -----------------------------
let CLAVES_BARRA_LOCALIDAD: Set<String> = [
    "exterior", "humedad_ext", "presion", "viento", "lluvia", "ninguno",
]

var VALORES_BARRA: [(String, String)] {
    [
        ("exterior", L("Temperatura exterior")),
        ("interior", L("Temperatura interior")),
        ("interior_tendencia", L("Temperatura interior con tendencia")),
        ("minmax", L("Min/Max de hoy (exterior)")),
        ("humedad_ext", L("Humedad exterior")),
        ("humedad_int", L("Humedad interior")),
        ("presion", L("Presión")),
        ("co2", L("CO₂ interior")),
        ("ruido", L("Ruido interior")),
        ("termostato", L("Termostato y consigna")),
        ("viento", L("Viento")),
        ("lluvia", L("Lluvia")),
        ("ninguno", L("Solo el icono")),
    ]
}

