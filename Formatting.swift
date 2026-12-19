// Formateo de valores meteorológicos, fechas, colores y símbolos.
import Cocoa

// ----------------------------- errores -----------------------------
struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// ----------------------------- formato -----------------------------
func num(_ v: Any?) -> Double? {
    if let d = v as? Double { return d.isFinite ? d : nil }
    if let n = v as? NSNumber {
        let d = n.doubleValue
        return d.isFinite ? d : nil
    }
    if let s = v as? String,
       let d = Double(s.replacingOccurrences(of: ",", with: ".")),
       d.isFinite {
        return d
    }
    return nil
}

func entero(_ v: Any?) -> Int? {
    if let i = v as? Int { return i }
    if let n = v as? NSNumber { return n.intValue }
    return num(v).map { Int($0) }
}

func fmtNum(_ v: Double?, _ dec: Int = 1) -> String {
    guard let v = v else { return "--" }
    let texto = String(format: "%.\(dec)f", v)
    let sep = IdiomaApp.locale.decimalSeparator ?? ","
    return sep == "." ? texto : texto.replacingOccurrences(of: ".", with: sep)
}

func fmtTemp(_ v: Any?) -> String { fmtNum(num(v)) + "°" }

func rumbo(_ grados: Double?) -> String {
    guard let valor = grados else { return "" }
    let puntos = ["N", "NE", "E", "SE", "S", L("SO"), L("O"), L("NO")]
    let normalizado = ((valor.truncatingRemainder(dividingBy: 360)) + 360)
        .truncatingRemainder(dividingBy: 360)
    let indice = Int((normalizado / 45).rounded()) % 8
    return puntos[indice]
}

// Flecha hacia donde sopla el viento. Netatmo informa del ángulo de
// procedencia (convención meteorológica: 225° = del SO), así que se gira 180°
// para que la punta indique el destino.
func flechaViento(_ grados: Double?) -> String {
    guard let valor = grados else { return "" }
    let normalizado = ((valor + 180).truncatingRemainder(dividingBy: 360) + 360)
        .truncatingRemainder(dividingBy: 360)
    let flechas = ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
    let indice = Int((normalizado / 45).rounded()) % 8
    return flechas[indice]
}
func fmtPct(_ v: Any?) -> String { fmtNum(num(v), 0) + " %" }


// La hora que declara el servicio ("yyyy-MM-dd HH:mm:ss" en la zona que
// enviamos en X-Time-Zone). Se usa para detectar que Netatmo dejo de
// actualizar aunque el Worker siga respondiendo.
private let formatoFechaServicio: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    f.timeZone = .autoupdatingCurrent
    return f
}()

func fechaDelServicio(_ texto: String?) -> Date? {
    guard let texto = texto, !texto.isEmpty else { return nil }
    return formatoFechaServicio.date(from: texto)
}

// Icono monocromo de barra: SF Symbols en modo plantilla. Si un simbolo no
// existe en esa version de macOS se prueba el de reserva.
func simbolo(_ nombre: String, _ reserva: String) -> NSImage? {
    if let img = NSImage(systemSymbolName: nombre, accessibilityDescription: nil) {
        img.isTemplate = true
        return img
    }
    if let img = NSImage(systemSymbolName: reserva, accessibilityDescription: nil) {
        img.isTemplate = true
        return img
    }
    return nil
}

/// Trae una ventana al primer plano desde una app de barra de menús (`LSUIElement`).
/// Se ejecuta en el siguiente ciclo para que el cierre del `NSMenu` no robe el foco.
func activarYMostrarVentana(_ ventana: NSWindow, centrar: Bool = false) {
    DispatchQueue.main.async {
        if centrar { ventana.center() }
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        ventana.makeKeyAndOrderFront(nil)
        ventana.orderFrontRegardless()
    }
}

// ----------------------------- caldera -----------------------------
// Histórico oficial de Netatmo (getmeasure). No se estima por muestreo:
// Netatmo devuelve `sum_boiler_on` por día, en segundos.
struct CalderaRemota {
    var hoyMin: Int
    var ayerMin: Int
    var mesMin: Int
    var actualizado: String?
}

func fmtMinutos(_ minutos: Int) -> String {
    let total = max(0, minutos)
    if total < 1 { return "0 min" }
    let h = total / 60, m = total % 60
    if h == 0 { return "\(m) min" }
    if m == 0 { return "\(h) h" }
    return "\(h) h \(m) min"
}


// ----------------------------- color -----------------------------
// El color de destacado se guarda como #RRGGBB para que config.json sea
// legible y no dependa del espacio de color del Mac.
extension NSColor {
    static func desdeHex(_ texto: String) -> NSColor? {
        var limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        if limpio.hasPrefix("#") { limpio.removeFirst() }
        guard limpio.count == 6, let valor = UInt32(limpio, radix: 16) else {
            return nil
        }
        return NSColor(
            srgbRed: CGFloat((valor >> 16) & 0xFF) / 255,
            green: CGFloat((valor >> 8) & 0xFF) / 255,
            blue: CGFloat(valor & 0xFF) / 255,
            alpha: 1
        )
    }

    var hexRGB: String {
        guard let c = usingColorSpace(.sRGB) else { return "#FF9F0A" }
        return String(
            format: "#%02X%02X%02X",
            Int((c.redComponent * 255).rounded()),
            Int((c.greenComponent * 255).rounded()),
            Int((c.blueComponent * 255).rounded())
        )
    }

    // Texto legible sobre el color de resalte. Se comparan las relaciones de
    // contraste WCAG con blanco y con el tono oscuro, y se elige la mejor.
    // macOS adapta los grises (incluido el negro puro) al color de texto del
    // menú y en modo oscuro los pinta casi blancos: sobre un fondo claro
    // desaparecerían. Un azul muy oscuro conserva el contraste y se lee
    // prácticamente como negro.
    static let textoOscuroResaltado = NSColor(
        srgbRed: 0.03, green: 0.12, blue: 0.21, alpha: 1
    )

    var textoContraste: NSColor {
        guard let c = usingColorSpace(.sRGB) else { return NSColor.textoOscuroResaltado }
        func lineal(_ valor: CGFloat) -> CGFloat {
            let v = max(0, min(1, valor))
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let luminancia = 0.2126 * lineal(c.redComponent)
            + 0.7152 * lineal(c.greenComponent)
            + 0.0722 * lineal(c.blueComponent)
        let contrasteBlanco = 1.05 / (luminancia + 0.05)
        let contrasteOscuro = (luminancia + 0.05) / 0.05
        return contrasteOscuro >= contrasteBlanco
            ? NSColor.textoOscuroResaltado
            : .white
    }
}

