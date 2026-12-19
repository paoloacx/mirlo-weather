// Localización (español / inglés). La clave es el texto en español: si no hay
// traducción (por ejemplo en la compilación sin .lproj) se muestra tal cual.
import Foundation

enum IdiomaApp {
    private static let lock = NSLock()
    // "" o "auto" = idioma del sistema, "es" = español, "en" = inglés
    private static var _codigo: String = "auto"
    private static var _bundle: Bundle = Bundle.main
    private static var _locale: Locale = Locale.current

    static var codigo: String {
        lock.lock()
        defer { lock.unlock() }
        return _codigo
    }

    static var bundle: Bundle {
        lock.lock()
        defer { lock.unlock() }
        return _bundle
    }

    static var locale: Locale {
        lock.lock()
        defer { lock.unlock() }
        return _locale
    }

    static func aplicar(_ nuevoCodigo: String, actualizarDefaults: Bool = true) {
        let limpio = ["es", "en"].contains(nuevoCodigo) ? nuevoCodigo : "auto"
        let nuevoBundle: Bundle
        let nuevoLocale: Locale
        if limpio == "es" || limpio == "en",
           let path = Bundle.main.path(forResource: limpio, ofType: "lproj"),
           let b = Bundle(path: path) {
            nuevoBundle = b
        } else {
            nuevoBundle = Bundle.main
        }
        if limpio == "es" {
            nuevoLocale = Locale(identifier: "es_ES")
        } else if limpio == "en" {
            nuevoLocale = Locale(identifier: "en_US")
        } else {
            nuevoLocale = Locale.current
        }

        lock.lock()
        let anterior = _codigo
        _codigo = limpio
        _bundle = nuevoBundle
        _locale = nuevoLocale
        lock.unlock()

        guard actualizarDefaults else { return }
        if limpio == "es" || limpio == "en" {
            UserDefaults.standard.set([limpio], forKey: "AppleLanguages")
        } else if anterior == "es" || anterior == "en" {
            // Solo se limpia la anulación propia si el usuario vuelve a "auto"
            // desde un idioma fijo, para no pisar la preferencia por app de macOS.
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
    }
}

/// Texto localizado. Admite argumentos con formato: L("Hay %d avisos", n).
func L(_ key: String, _ args: CVarArg...) -> String {
    let formato = IdiomaApp.bundle.localizedString(forKey: key, value: key, table: nil)
    return args.isEmpty ? formato : String(format: formato, locale: IdiomaApp.locale, arguments: args)
}
