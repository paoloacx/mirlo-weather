// Gráfica de 24 horas y catálogo de campos.
import Cocoa

// ----------------------------- gráfica 24 h -----------------------------
// Sparkline dibujada a mano con el historial local que ya escribe el motor de
// avisos (~/.netatmo-free/historial.jsonl). Nunca sale del Mac.
private var cacheGraficaLocal: (campo: String, horas: Double, mtime: Date?, puntos: [(ts: Double, valor: Double)])?

func leerHistorialGrafica(campo: String, horas: Double = 24) -> [(ts: Double, valor: Double)] {
    let mtime = (try? FileManager.default.attributesOfItem(atPath: AVISOS_HIST_PATH.path))?[.modificationDate] as? Date
    if let cache = cacheGraficaLocal,
       cache.campo == campo,
       cache.horas == horas,
       cache.mtime == mtime,
       mtime != nil {
        return cache.puntos
    }
    guard let txt = try? String(contentsOf: AVISOS_HIST_PATH, encoding: .utf8) else { return [] }
    let corte = Date().timeIntervalSince1970 - horas * 3600
    var out: [(ts: Double, valor: Double)] = []
    for linea in txt.split(separator: "\n") {
        guard let data = linea.data(using: .utf8),
              let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let ts = num(d["ts"]), ts >= corte,
              let valor = num(d[campo]) else { continue }
        // Cada refresco evalúa varias veces y escribe muestras casi iguales:
        // basta una por minuto para que la línea no salga engrosada.
        if let ultima = out.last, ts - ultima.ts < 60 { continue }
        out.append((ts: ts, valor: valor))
    }
    cacheGraficaLocal = (campo: campo, horas: horas, mtime: mtime, puntos: out)
    return out
}

struct CampoGrafica {
    let clave: String
    let nombre: String
    // Nombre sin el grupo de estación, para el título de la ventana.
    let nombreCorto: String
    let unidad: String
    let decimales: Int
    // `id` del módulo en Netatmo. Vacío en los campos heredados y en la
    // caldera, que no tienen serie propia en getmeasure.
    let idModulo: String?
    // Consulta antigua `modulo=` para los campos heredados.
    let modulo: String?
    let tipo: String
    // «Mi casa · Exterior». Vacío en los campos heredados.
    let grupo: String
    let campoBase: String
}

// Campos heredados: los que no dependen de un módulo concreto (caldera,
// tendencias y el modo localidad). En modo cuenta se sustituyen por el
// catálogo real de `modulos`, pero siguen siendo el respaldo si aún no hay
// lecturas.
var CAMPOS_GRAFICA: [CampoGrafica] {
    let legacy: [(clave: String, nombre: String, modulo: String?)] = [
        ("exterior.temperatura", L("Temperatura exterior"), "exterior"),
        ("interior.temperatura", L("Temperatura interior"), "interior"),
        ("exterior.humedad", L("Humedad exterior"), "exterior"),
        ("interior.humedad", L("Humedad interior"), "interior"),
        ("interior.co2", L("CO₂ interior"), "interior"),
        ("interior.presion", L("Presión interior"), "interior"),
        ("interior.ruido", L("Ruido interior"), "interior"),
        ("termostato.temperatura", L("Temperatura del termostato"), "termostato"),
        ("caldera.encendida", L("Caldera encendida"), nil),
        ("lluvia.24h", L("Lluvia en 24 h"), "lluvia"),
        ("lluvia.actual", L("Lluvia actual"), nil),
        ("viento.velocidad", L("Viento"), "viento"),
        ("viento.racha", L("Racha de viento"), "viento"),
    ]
    return legacy.map { item in
        let info = campoAviso(item.clave)
        let partes = item.clave.split(separator: ".").map(String.init)
        return CampoGrafica(
            clave: item.clave,
            nombre: item.nombre,
            nombreCorto: item.nombre,
            unidad: info.unidad,
            decimales: info.decimales,
            idModulo: nil,
            modulo: item.modulo,
            tipo: partes.first ?? "otro",
            grupo: "",
            campoBase: partes.last ?? item.clave
        )
    }
}

final class VistaGrafica: NSView {
    var puntos: [(ts: Double, valor: Double)] = []
    var campo: String = "exterior.temperatura"
    // Nombre, unidad y decimales del campo elegido. En la gráfica por módulo
    // no coinciden con las claves heredadas de `campoAviso`.
    var nombreCampo: String = ""
    var unidadCampo: String = ""
    var decimalesCampo: Int = 1
    var origen: String = "local"
    // Aclaración opcional del pie (por ejemplo, cuando Netatmo no publica
    // histórico del campo y solo hay muestras de este Mac).
    var nota: String = ""

    private var definicion: CampoAviso {
        let heredado = campoAviso(campo)
        guard !nombreCampo.isEmpty else { return heredado }
        return CampoAviso(
            clave: campo,
            nombre: nombreCampo,
            unidad: unidadCampo,
            decimales: decimalesCampo
        )
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 336, height: 164) }

    // La gráfica es un dibujo, no una jerarquía de controles. Para VoiceOver se
    // expone como una imagen con un resumen hablado del campo y del último
    // valor, y con la aclaración del pie como ayuda.
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .image }

    override func accessibilityLabel() -> String? {
        let info = definicion
        guard let ultimo = puntos.last else {
            return L("Gráfica de %@ sin datos", info.nombre)
        }
        let valor = fmtNum(ultimo.valor, info.decimales) + " " + info.unidad
        return L("Gráfica de %@, último valor %@", info.nombre, valor)
    }

    override func accessibilityHelp() -> String? {
        nota.isEmpty ? origenAccesible : nota
    }

    private var origenAccesible: String {
        origen == "Netatmo"
            ? L("Datos del histórico oficial de Netatmo de las últimas 24 horas.")
            : L("Datos de las lecturas guardadas en este Mac durante las últimas 24 horas.")
    }

    override func draw(_ r: NSRect) {
        // Márgenes: izquierda para los valores del eje Y, abajo para las horas
        // y el pie con el origen de los datos.
        let margenIzq: CGFloat = 42
        let margenDer: CGFloat = 10
        let margenSup: CGFloat = 12
        let altoHoras: CGFloat = 14
        let altoPie: CGFloat = 12
        let area = NSRect(
            x: margenIzq,
            y: altoPie + altoHoras,
            width: max(20, bounds.width - margenIzq - margenDer),
            height: max(20, bounds.height - margenSup - altoPie - altoHoras)
        )
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.secondaryLabelColor,
            .font: NSFont.systemFont(ofSize: bounds.width >= 640 ? 10 : 9),
        ]

        func dibujar(_ texto: String, x: CGFloat, centroY: CGFloat, derecha: Bool) {
            let tam = (texto as NSString).size(withAttributes: attrs)
            let px = derecha ? x - tam.width : x
            (texto as NSString).draw(
                at: NSPoint(x: px, y: centroY - tam.height / 2),
                withAttributes: attrs
            )
        }

        let info = definicion

        guard puntos.count >= 2 else {
            let titulo = origen == "Netatmo"
                ? L("Netatmo no devolvió muestras para «%@».", info.nombre)
                : L("Sin historial todavía para «%@».", info.nombre)
            (titulo as NSString)
                .draw(at: NSPoint(x: margenIzq + 2, y: area.midY + 4), withAttributes: attrs)
            let pie = origen == "Netatmo"
                ? L("Prueba otro campo o espera a la próxima consulta.")
                : L("Se genera con las lecturas de la app.")
            (pie as NSString)
                .draw(at: NSPoint(x: margenIzq, y: altoPie - 4), withAttributes: attrs)
            return
        }

        let vals = puntos.map { $0.valor }
        guard var mn = vals.min(), var mx = vals.max() else { return }
        // Si todos los valores coinciden, se abre un margen mínimo para que la
        // línea no quede pegada al borde y las etiquetas tengan sentido.
        let minimo = info.decimales == 0 ? 1.0 : 0.4
        if mx - mn < minimo {
            let centro = (mx + mn) / 2
            mn = centro - minimo / 2
            mx = centro + minimo / 2
        }
        let rango = mx - mn

        NSColor.separatorColor.withAlphaComponent(0.55).setStroke()
        let filas = area.height >= 220 ? 4 : 2
        let guia = NSBezierPath()
        guia.lineWidth = 1
        for i in 0...filas {
            let y = area.minY + area.height * CGFloat(i) / CGFloat(filas)
            guia.move(to: NSPoint(x: area.minX, y: y))
            guia.line(to: NSPoint(x: area.maxX, y: y))
        }
        guia.stroke()

        // La ventana representa siempre las últimas 24 h, no solo el tramo que
        // ocupan los puntos: así se ve de un vistazo si faltan datos a la
        // izquierda (por ejemplo, si la app lleva poco tiempo abierta).
        let t1 = Date().timeIntervalSince1970
        let t0 = t1 - 24 * 3600
        let span = 24 * 3600.0
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineJoinStyle = .round
        var anterior: Double?
        for p in puntos where p.ts >= t0 {
            let x = area.minX + CGFloat((p.ts - t0) / span) * area.width
            let y = area.minY + CGFloat((p.valor - mn) / rango) * area.height
            // Un hueco de más de 45 min (los datos de Netatmo van cada 30)
            // se deja en blanco en vez de unir los extremos con una recta
            // que no ocurrió.
            if let previo = anterior, p.ts - previo > 45 * 60 {
                path.move(to: NSPoint(x: x, y: y))
            } else if anterior == nil {
                path.move(to: NSPoint(x: x, y: y))
            } else {
                path.line(to: NSPoint(x: x, y: y))
            }
            anterior = p.ts
        }
        NSColor.controlAccentColor.setStroke()
        path.stroke()

        // Etiquetas del eje Y: una por línea de guía.
        for i in 0...filas {
            let valor = mx - rango * Double(i) / Double(filas)
            let y = area.maxY - area.height * CGFloat(i) / CGFloat(filas)
            dibujar(fmtNum(valor, info.decimales),
                    x: area.minX - 5, centroY: y, derecha: true)
        }
        // Etiquetas del eje X: cada 12 h en ventanas pequeñas, cada 6 o 3 h
        // cuando hay ancho suficiente para que no se pisen.
        let pasoHoras = area.width >= 860 ? 3 : (area.width >= 560 ? 6 : 12)
        var hora = -24
        while hora <= 0 {
            let x = area.minX + CGFloat(Double(hora + 24) / 24) * area.width
            let texto = hora == 0 ? L("ahora") : "−\(-hora) h"
            let tam = (texto as NSString).size(withAttributes: attrs)
            let px: CGFloat
            if hora == -24 {
                px = x
            } else if hora == 0 {
                px = x - tam.width
            } else {
                px = x - tam.width / 2
            }
            (texto as NSString).draw(
                at: NSPoint(x: px, y: area.minY - altoHoras / 2 - tam.height / 2),
                withAttributes: attrs
            )
            hora += pasoHoras
        }

        let pie = (origen == "Netatmo" ? "Netatmo" : L("local"))
            + " · " + L("%d muestras", puntos.count)
            + (info.unidad.isEmpty ? "" : " · " + info.unidad)
            + (nota.isEmpty ? "" : " · " + nota)
        (pie as NSString).draw(
            at: NSPoint(x: margenIzq, y: altoPie - 10),
            withAttributes: attrs
        )
    }
}

