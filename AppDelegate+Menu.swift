// Barra de menús, resaltado y renderizado de lecturas.
import Cocoa

// ----------------------------- fila resaltada -----------------------------
// Vista propia para las filas destacadas del menú. Un NSMenuItem normal solo
// permite pintar el fondo del texto (attributedTitle), que deja márgenes
// arriba, abajo y a la derecha. Con item.view el color ocupa toda la fila,
// igual que el resaltado azul del ratón, y el texto se dibuja encima.
final class FilaResaltada: NSView {
    var texto: String = ""
    var colorFondo: NSColor = .white
    var colorTexto: NSColor = .black
    var seleccionado: Bool = false
    var onClick: (() -> Void)?

    // Alinea el texto y el tic con la columna nativa de NSMenu en macOS
    // (margen exterior + columna de estado/check ≈ 28 pt).
    private let margenTexto: CGFloat = 28
    private let margenCheck: CGFloat = 12

    override func mouseUp(with event: NSEvent) {
        if let onClick = onClick {
            enclosingMenuItem?.menu?.cancelTracking()
            onClick()
        } else {
            super.mouseUp(with: event)
        }
    }

    override func draw(_ dirty: NSRect) {
        colorFondo.setFill()
        let fondo = bounds.insetBy(dx: 5, dy: 0.5)
        NSBezierPath(roundedRect: fondo, xRadius: 5, yRadius: 5).fill()

        guard !texto.isEmpty else { return }
        let fuente = NSFont.menuFont(ofSize: 0)
        if seleccionado {
            let tic = "✓" as NSString
            let tamTic = tic.size(withAttributes: [.font: fuente])
            let rectTic = NSRect(
                x: margenCheck,
                y: (bounds.height - tamTic.height) / 2,
                width: tamTic.width,
                height: tamTic.height
            )
            tic.draw(in: rectTic, withAttributes: [
                .font: fuente,
                .foregroundColor: colorTexto,
            ])
        }

        let parrafo = NSMutableParagraphStyle()
        parrafo.lineBreakMode = .byTruncatingTail
        let atributos: [NSAttributedString.Key: Any] = [
            .font: fuente,
            .foregroundColor: colorTexto,
            .paragraphStyle: parrafo,
        ]
        let alto = (texto as NSString).size(withAttributes: [.font: fuente]).height
        let rect = NSRect(
            x: margenTexto,
            y: (bounds.height - alto) / 2,
            width: max(0, bounds.width - margenTexto - 12),
            height: alto + 1
        )
        (texto as NSString).draw(in: rect, withAttributes: atributos)
    }
}


extension AppDelegate {
    // ------------------------- barra y menu -------------------------
    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        statusItem.button?.title = "--"
        updateStatusIcon()
    }

    func infoItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(noop(_:)), keyEquivalent: "")
        item.target = self
        return item
    }

    func datoItem(_ title: String, claveBarra: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(elegirBarra(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = claveBarra
        return item
    }

    func buildMenu() {
        itemsModulosExt.removeAll()
        itemsModulosInt.removeAll()
        itemsModulosOtras.removeAll()

        let menu = NSMenu()
        menu.delegate = self

        itCuenta = NSMenuItem(
            title: L("Cuenta: no conectada"),
            action: #selector(noop(_:)),
            keyEquivalent: ""
        )
        itCuenta.target = self
        itConectar = NSMenuItem(
            title: L("Conectar cuenta Netatmo…"),
            action: #selector(conectar(_:)),
            keyEquivalent: ""
        )
        itConectar.target = self
        itCambiarLocalidad = NSMenuItem(
            title: L("Cambiar localidad…"),
            action: #selector(cambiarLocalidad(_:)),
            keyEquivalent: ""
        )
        itCambiarLocalidad.target = self
        itCambiarLocalidad.isHidden = true
        itUsarLocalidad = NSMenuItem(
            title: L("Usar el tiempo de mi localidad…"),
            action: #selector(usarLocalidad(_:)),
            keyEquivalent: ""
        )
        itUsarLocalidad.target = self
        itConectarCuenta = NSMenuItem(
            title: L("Conectar mi estación de Netatmo…"),
            action: #selector(conectarCuenta(_:)),
            keyEquivalent: ""
        )
        itConectarCuenta.target = self
        itAvisoPendiente = infoItem("")
        itAvisoPendiente.isHidden = true

        itExterior = datoItem(L("Exterior: --"), claveBarra: "exterior")
        itExtHumedad = datoItem(L("Humedad: --"), claveBarra: "humedad_ext")
        itExtMinMax = datoItem(L("Min/Max hoy: --"), claveBarra: "minmax")
        itInterior = datoItem(L("Interior: --"), claveBarra: "interior")
        itIntExtra = datoItem(L("CO₂: --"), claveBarra: "co2")
        itTermo = datoItem(L("Termostato: --"), claveBarra: "termostato")
        itCaldera = infoItem(L("Caldera: --"))
        itCalderaHoy = infoItem(L("Caldera hoy: --"))

        itActualizar = NSMenuItem(
            title: L("Actualizar ahora"),
            action: #selector(actualizarAhora(_:)),
            keyEquivalent: "r"
        )
        itActualizar.target = self
        itAvisos = NSMenuItem(title: L("Avisos"), action: nil, keyEquivalent: "")

        itGrafica = NSMenuItem(
            title: L("Gráfica 24 h…"),
            action: #selector(abrirGrafica(_:)),
            keyEquivalent: ""
        )
        itGrafica.target = self
        #if !APPSTORE
        itNuevaVersion = NSMenuItem(
            title: L("Actualizar…"),
            action: #selector(instalarDisponible(_:)),
            keyEquivalent: ""
        )
        itNuevaVersion.target = self
        itNuevaVersion.isHidden = true
        #endif
        itCambiarServicio = NSMenuItem(
            title: L("Cambiar servicio…"),
            action: #selector(cambiarServicio(_:)),
            keyEquivalent: ""
        )
        itCambiarServicio.target = self
        itRestablecer = NSMenuItem(
            title: L("Restablecer conexión…"),
            action: #selector(restablecer(_:)),
            keyEquivalent: ""
        )
        itRestablecer.target = self

        let itWeb = NSMenuItem(
            title: L("Abrir Netatmo web"),
            action: #selector(abrirWeb(_:)),
            keyEquivalent: ""
        )
        itWeb.target = self
        let itSalir = NSMenuItem(
            title: L("Salir"),
            action: #selector(salir(_:)),
            keyEquivalent: "q"
        )
        itSalir.target = self

        menu.addItem(itCuenta)
        menu.addItem(itConectar)
        menu.addItem(itCambiarLocalidad)
        menu.addItem(itConectarCuenta)
        menu.addItem(itAvisoPendiente)
        menu.addItem(.separator())
        // Exterior: lecturas propias de exterior, viento y lluvia.
        menu.addItem(itExterior)
        menu.addItem(itExtHumedad)
        menu.addItem(itExtMinMax)
        for _ in 0..<4 {
            let item = infoItem("")
            item.isHidden = true
            itemsModulosExt.append(item)
            menu.addItem(item)
        }
        sepExteriorInterior = .separator()
        menu.addItem(sepExteriorInterior)
        // Interior: estación principal y módulos interiores adicionales.
        menu.addItem(itInterior)
        menu.addItem(itIntExtra)
        for _ in 0..<4 {
            let item = infoItem("")
            item.isHidden = true
            itemsModulosInt.append(item)
            menu.addItem(item)
        }
        sepInteriorCaldera = .separator()
        menu.addItem(sepInteriorCaldera)
        // Termostato y caldera.
        menu.addItem(itTermo)
        menu.addItem(itCaldera)
        menu.addItem(itCalderaHoy)
        sepEstaciones = .separator()
        menu.addItem(sepEstaciones)
        // Estaciones que no son la principal: pública favorita u otras
        // estaciones de la misma cuenta. Siempre marcadas como externas.
        itEstacionCercana = NSMenuItem(
            title: L("Buscar estación cercana…"),
            action: #selector(mostrarEstacionCercana(_:)),
            keyEquivalent: ""
        )
        itEstacionCercana.target = self
        itEstacionCercana.isHidden = true
        menu.addItem(itEstacionCercana)
        itFuenteLocalidad = infoItem(L("Estación: --"))
        itFuenteLocalidad.isHidden = true
        menu.addItem(itFuenteLocalidad)
        itFavViento = datoItem(L("Viento (estación cercana): --"), claveBarra: "viento")
        itFavViento.isHidden = true
        itFavLluvia = datoItem(L("Lluvia (estación cercana): --"), claveBarra: "lluvia")
        itFavLluvia.isHidden = true
        menu.addItem(itFavViento)
        menu.addItem(itFavLluvia)
        for _ in 0..<4 {
            let item = infoItem("")
            item.isHidden = true
            itemsModulosOtras.append(item)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(itAvisos)
        menu.addItem(itGrafica)
        menu.addItem(itActualizar)
        #if !APPSTORE
        menu.addItem(itNuevaVersion)
        #endif

        itAvanzado = NSMenuItem(title: L("Avanzado"), action: nil, keyEquivalent: "")
        let subAvanzado = NSMenu()
        subAvanzado.addItem(itUsarLocalidad)
        subAvanzado.addItem(itCambiarServicio)
        subAvanzado.addItem(itRestablecer)
        let itDiagnostico = NSMenuItem(
            title: L("Copiar diagnóstico…"),
            action: #selector(copiarDiagnosticoObjc(_:)),
            keyEquivalent: ""
        )
        itDiagnostico.target = self
        subAvanzado.addItem(.separator())
        subAvanzado.addItem(itDiagnostico)
        itAvanzado.submenu = subAvanzado
        itAvanzado.isHidden = true
        menu.addItem(itAvanzado)

        itAjustes = NSMenuItem(
            title: L("Ajustes…"),
            action: #selector(mostrarAjustes(_:)),
            keyEquivalent: ","
        )
        itAjustes.target = self

        menu.addItem(.separator())
        menu.addItem(itWeb)
        menu.addItem(itAjustes)
        menu.addItem(itSalir)

        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        itAvanzado.isHidden = !NSEvent.modifierFlags.contains(.option)
        reconstruirSubmenuAvisos()
        updateMenu()
    }

    var isConnected: Bool {
        !cfg.serviceUrl.isEmpty && !cfg.endpoint.isEmpty && credential != nil
    }

    // Modo sin cuenta: hay una localidad elegida y no se usa OAuth.
    var modoLocalidad: Bool {
        cfg.modo == "localidad" && cfg.localidad != nil
    }

    var activo: Bool { modoLocalidad || isConnected }

    var servicioBase: String {
        cfg.serviceUrl.isEmpty ? DEFAULT_SERVICE_URL : cfg.serviceUrl
    }

    func updateMenu() {
        // El sistema puede entregar un callback antes de que exista el menú.
        guard statusItem != nil else { return }
        if modoLocalidad {
            actualizarMenuLocalidad()
        } else {
            actualizarMenuCuenta()
        }
        finalizarMenu()
    }

    // ------------------------- menú: cuenta Netatmo -------------------------
    func actualizarMenuCuenta() {
        itCambiarLocalidad.isHidden = true
        if itCambiarLocalidad.submenu != nil {
            itCambiarLocalidad.submenu = nil
            itCambiarLocalidad.action = #selector(cambiarLocalidad(_:))
            itCambiarLocalidad.title = L("Cambiar localidad…")
        }
        itUsarLocalidad.isHidden = false
        itConectarCuenta.isHidden = true
        itFuenteLocalidad.isHidden = true
        sepExteriorInterior.isHidden = false
        sepInteriorCaldera.isHidden = false
        sepEstaciones.isHidden = false
        itEstacionCercana.isHidden = false

        let connected = isConnected
        let edad = ultimoDatoTexto()
        if pending != nil {
            itCuenta.title = connecting
                ? L("Conectando con el servicio…")
                : L("Esperando autorización en el navegador…")
            itCuenta.action = #selector(noop(_:))
            itCuenta.toolTip = nil
        } else if connected && needsReconnect {
            var titulo = L("⚠︎ Cuenta: reconectar…")
            if let edad = edad { titulo += L(" · Último dato %@", edad.texto) }
            itCuenta.title = titulo
            itCuenta.action = #selector(reconectar(_:))
            itCuenta.toolTip = tooltipUltimoDato()
        } else if connected {
            var titulo = L("Cuenta: conectada")
            if let edad = edad {
                if edad.viejo { titulo = "⚠︎ " + titulo }
                titulo += L(" · Último dato %@", edad.texto)
            } else {
                titulo += L(" · sin datos todavía")
            }
            itCuenta.title = titulo
            itCuenta.action = #selector(noop(_:))
            itCuenta.toolTip = tooltipUltimoDato()
        } else {
            if cfg.modo.isEmpty && !tieneConfiguracion {
                itCuenta.title = L("Configurar Mirlo Weather…")
                itCuenta.action = #selector(configurar(_:))
            } else {
                itCuenta.title = L("Cuenta: no conectada")
                itCuenta.action = #selector(noop(_:))
            }
            itCuenta.toolTip = nil
        }

        itConectar.isHidden = connected
        itRestablecer.isHidden = cfg.serviceUrl.isEmpty && credential == nil
        itActualizar.isEnabled = connected && !refreshing
        itActualizar.title = refreshing ? L("Actualizando…") : L("Actualizar ahora")
        #if !APPSTORE
        itNuevaVersion.isHidden = availableRelease == nil
        if let release = availableRelease {
            itNuevaVersion.title = L("Actualizar a la versión %@…", release.version)
        }
        #endif

        if let datos = datos {
            let ext = datos["exterior"] as? [String: Any]
            let inte = datos["interior"] as? [String: Any]
            let termo = datos["termostato"] as? [String: Any]

            let extTemp = fmtTemp(ext?["temperatura"])
            let extHum = fmtPct(ext?["humedad"])
            itExterior.title = L("Exterior: %@", extTemp)
                + tendenciaBarra("exterior.temperatura", actual: num(ext?["temperatura"]))
            itExtHumedad.title = L("Humedad: %@", extHum)
            itExtHumedad.isHidden = false
            itExtMinMax.representedObject = "minmax"
            if let min = num(ext?["min"]), let max = num(ext?["max"]) {
                let horas = [ext?["min_hora"], ext?["max_hora"]]
                    .compactMap { $0 as? String }
                    .joined(separator: " / ")
                let sufijo = horas.isEmpty ? "" : " (\(horas))"
                itExtMinMax.title = L("Min/Max hoy: %@ / %@%@", fmtTemp(min), fmtTemp(max), sufijo)
            } else {
                itExtMinMax.title = L("Min/Max hoy: --")
            }

            itInterior.title = L("Interior: %@ · %@", fmtTemp(inte?["temperatura"]), fmtPct(inte?["humedad"]))
                + tendenciaMenu("interior.temperatura", actual: num(inte?["temperatura"]))
            var extras: [String] = []
            if let co2 = num(inte?["co2"]) { extras.append("CO₂ \(fmtNum(co2, 0)) ppm") }
            if let ruido = num(inte?["ruido"]) { extras.append(L("Ruido %@ dB", fmtNum(ruido, 0))) }
            if let presion = num(inte?["presion"]) { extras.append(L("Presión %@ mbar", fmtNum(presion, 0))) }
            itIntExtra.title = extras.isEmpty ? L("CO₂: --") : extras.joined(separator: " · ")

            renderModulos(
                datos["modulos"] as? [[String: Any]] ?? [],
                tieneExteriorHeredado: datos["exterior"] != nil
            )
            actualizarEstacionCercana(datos)

            if let temp = termo?["temperatura"], let consigna = termo?["consigna"] {
                let modo = termo?["modo"] as? String ?? "--"
                itTermo.title = L("Termostato: %@ · consigna %@ · %@", fmtTemp(temp), fmtTemp(consigna), modo)
            } else {
                itTermo.title = L("Termostato: --")
            }
            if let calderaOn = termo?["caldera"] as? Bool {
                itCaldera.title = calderaOn ? L("Caldera: encendida") : L("Caldera: apagada")
            } else {
                itCaldera.title = L("Caldera: --")
            }
            itCaldera.isHidden = sinCaldera
            itCalderaHoy.isHidden = sinCaldera
            if let remota = caldera {
                itCalderaHoy.title = L("Caldera hoy: %@ · ayer: %@ · este mes: %@", fmtMinutos(remota.hoyMin), fmtMinutos(remota.ayerMin), fmtMinutos(remota.mesMin))
                itCalderaHoy.toolTip = remota.actualizado.map {
                    L("Histórico oficial de Netatmo · actualizado %@", $0)
                }
            } else {
                itCalderaHoy.title = L("Caldera hoy: --")
                itCalderaHoy.toolTip = calderaError
            }
        } else {
            itExterior.title = L("Exterior: --")
            itExtHumedad.title = L("Humedad: --")
            itExtHumedad.isHidden = false
            itExtMinMax.representedObject = "minmax"
            itExtMinMax.title = L("Min/Max hoy: --")
            itInterior.title = L("Interior: --")
            itIntExtra.title = L("CO₂: --")
            renderModulos([], tieneExteriorHeredado: false)
            actualizarEstacionCercana(nil)
            itTermo.title = L("Termostato: --")
            itCaldera.title = L("Caldera: --")
            itCalderaHoy.title = L("Caldera hoy: --")
        }
    }

    // ------------------------- menú: solo localidad -------------------------
    func actualizarMenuLocalidad() {
        let localidad = cfg.localidad
        let edad = ultimoDatoTexto()
        var titulo = L("Localidad: %@", localidad?.nombre ?? L("sin elegir"))
        if let edad = edad {
            if edad.viejo { titulo = "⚠︎ " + titulo }
            titulo += L(" · Último dato %@", edad.texto)
        } else if refreshing {
            titulo += L(" · actualizando…")
        } else {
            titulo += L(" · sin datos todavía")
        }
        itCuenta.title = titulo
        itCuenta.action = #selector(cambiarLocalidad(_:))
        itCuenta.toolTip = localidad.map {
            L("Estaciones públicas de Netatmo en %d km a la redonda", $0.radioKm)
        }

        itConectar.isHidden = true
        itCambiarLocalidad.isHidden = false
        itUsarLocalidad.isHidden = true
        itConectarCuenta.isHidden = false
        itRestablecer.isHidden = true
        itActualizar.isEnabled = !refreshing
        itActualizar.title = refreshing ? L("Actualizando…") : L("Actualizar ahora")
        #if !APPSTORE
        itNuevaVersion.isHidden = availableRelease == nil
        if let release = availableRelease {
            itNuevaVersion.title = L("Actualizar a la versión %@…", release.version)
        }
        #endif

        // El modo localidad no tiene interior, termostato ni caldera.
        itInterior.isHidden = true
        itIntExtra.isHidden = true
        itTermo.isHidden = true
        itCaldera.isHidden = true
        itCalderaHoy.isHidden = true
        sepExteriorInterior.isHidden = true
        sepInteriorCaldera.isHidden = true
        sepEstaciones.isHidden = false
        itEstacionCercana.isHidden = true
        for item in itemsModulosExt { item.isHidden = true }
        for item in itemsModulosInt { item.isHidden = true }
        for item in itemsModulosOtras { item.isHidden = true }

        let comp = composicionLocalidad
        itExtMinMax.representedObject = "presion"
        if let datos = datos {
            let ext = datos["exterior"] as? [String: Any]
            itExterior.title = L("Exterior: %@", fmtTemp(ext?["temperatura"]))
                + tendenciaBarra("exterior.temperatura", actual: num(ext?["temperatura"]))
            itExtHumedad.title = L("Humedad: %@", fmtPct(ext?["humedad"]))
            itExtHumedad.isHidden = false
            if let presion = num(ext?["presion"]) {
                itExtMinMax.title = L("Presión: %@ mbar", fmtNum(presion, 0))
            } else {
                itExtMinMax.title = L("Presión: --")
            }
        } else {
            itExterior.title = L("Exterior: --")
            itExtHumedad.title = L("Humedad: --")
            itExtHumedad.isHidden = false
            itExtMinMax.title = L("Presión: --")
        }

        if let viento = comp?.viento, let datosViento = viento["viento"] as? [String: Any] {
            let direccion = flechaViento(num(datosViento["direccion"]))
            var texto = fmtNum(num(datosViento["velocidad"]), 0)
                + (direccion.isEmpty ? "" : " \(direccion)")
            if let racha = num(datosViento["racha"]) {
                texto += L(" · racha %@", fmtNum(racha, 0))
            }
            itFavViento.title = L("Viento: %@", texto)
            let origen = rumbo(num(datosViento["direccion"]))
            let nota = origen.isEmpty
                ? ""
                : L(" · viento del %@; la flecha indica hacia donde sopla", origen)
            itFavViento.toolTip = L("Estación %@", nombreEstacion(viento)) + nota
            itFavViento.isHidden = false
        } else {
            itFavViento.title = L("Viento: --")
            itFavViento.toolTip = L("Ninguna estación cercana publica viento.")
            itFavViento.isHidden = false
        }

        if let lluvia = comp?.lluvia, let datosLluvia = lluvia["lluvia"] as? [String: Any] {
            let actual = num(datosLluvia["actual"]) ?? num(datosLluvia["hace_1h"])
            let decimales = num(datosLluvia["actual"]) != nil ? 2 : 1
            var texto = fmtNum(actual, decimales) + " mm"
            if let dia = num(datosLluvia["hace_24h"]) {
                texto += " · " + fmtNum(dia, 1) + " mm 24 h"
            }
            itFavLluvia.title = L("Lluvia: %@", texto)
            itFavLluvia.toolTip = L("Estación %@", nombreEstacion(lluvia))
            itFavLluvia.isHidden = false
        } else {
            itFavLluvia.title = L("Lluvia: --")
            itFavLluvia.toolTip = L("Ninguna estación cercana publica lluvia.")
            itFavLluvia.isHidden = false
        }

        if let principal = comp?.principal {
            let distancia = distanciaEstacion(principal).map {
                fmtNum($0, 1) + " km"
            }
            itFuenteLocalidad.title = L("Estación: %@", nombreEstacion(principal))
                + (distancia.map { " · \($0)" } ?? "")
            itFuenteLocalidad.toolTip = L(
                "Datos públicos de Netatmo. Esta estación aporta temperatura, humedad y presión; el viento y la lluvia pueden venir de otras cercanas."
            )
            itFuenteLocalidad.isHidden = false
        } else {
            itFuenteLocalidad.title = avisoLocalidad ?? L("Estación: sin datos")
            itFuenteLocalidad.toolTip = avisoLocalidad
            itFuenteLocalidad.isHidden = false
        }

        reconstruirSubmenuLocalidades()
    }

    func finalizarMenu() {
        // En modo localidad no existen interior, termostato ni min/max diario.
        if modoLocalidad && !CLAVES_BARRA_LOCALIDAD.contains(cfg.barValue) {
            cfg.barValue = "exterior"
            cfg.save()
        }

        // Marcar con tic el dato fijado en la barra (ninguno si está rotando).
        let fijado = cfg.rotarBarra ? nil : cfg.barValue
        let itemsDato: [NSMenuItem] = [
            itExterior, itExtHumedad, itExtMinMax, itInterior, itIntExtra, itTermo,
            itFavViento, itFavLluvia,
        ] + itemsModulosExt + itemsModulosInt
        for item in itemsDato {
            guard item.action == #selector(elegirBarra(_:)),
                  let clave = item.representedObject as? String else {
                item.state = .off
                continue
            }
            item.state = (clave == fijado) ? .on : .off
        }

        aplicarColorDestacado()
        // La ventana de la gráfica se actualiza sola mientras está abierta.
        if ventanaGrafica?.isVisible == true { actualizarGrafica() }
        // La sección Estaciones se mantiene al día si Ajustes está abierto.
        if settingsWindow?.isVisible == true {
            settingsWindow?.actualizarEstaciones(resumenEstacionesAjustes())
        }
        updateBarTitle()
    }


    // Edad del último dato según la hora que declara el servicio.
    func ultimoDatoTexto() -> (texto: String, viejo: Bool)? {
        var referencia = datos.flatMap {
            fechaDelServicio($0["actualizado"] as? String)
        }
        if referencia == nil { referencia = lastSuccess }
        guard let referencia = referencia else { return nil }
        let segundos = max(
            0,
            Int(Date().timeIntervalSince1970 - referencia.timeIntervalSince1970)
        )
        let minutos = segundos / 60
        let texto: String
        if minutos < 1 {
            texto = L("hace menos de 1 min")
        } else if minutos == 1 {
            texto = L("hace 1 min")
        } else {
            texto = L("hace %d min", minutos)
        }
        return (texto, Double(segundos) > STALE_SECONDS)
    }

    func tooltipUltimoDato() -> String? {
        guard let actualizado = datos?["actualizado"] as? String else {
            return nil
        }
        let origen = modoLocalidad ? L("la estación pública") : L("el servicio")
        return L("Último dato según %@: %@", origen, actualizado)
    }

    // Resalta con un bloque de color solo los grupos marcados en Ajustes.
    // El texto cambia a blanco o negro según el brillo del fondo.
    func aplicarColorDestacado() {
        // Quitar el resaltado anterior: las filas vuelven a ser ítems
        // normales del menú y se descarta el estilo del texto.
        for item in (statusItem.menu?.items ?? []) {
            if item.view is FilaResaltada { item.view = nil }
            item.attributedTitle = nil
        }

        guard cfg.highlight,
              let color = NSColor.desdeHex(cfg.highlightColor) else { return }

        var pares: [(NSMenuItem, String)] = []
        pares.append((itExterior, "exterior"))
        pares.append((itExtHumedad, "exterior"))
        pares.append((itExtMinMax, "exterior"))
        pares.append((itInterior, "interior"))
        pares.append((itIntExtra, "interior"))
        pares.append((itTermo, "termostato"))
        pares.append((itCaldera, "caldera"))
        pares.append((itCalderaHoy, "caldera"))
        pares.append((itFavViento, "estacion"))
        pares.append((itFavLluvia, "estacion"))
        pares.append((itFuenteLocalidad, "estacion"))
        for item in itemsModulosExt {
            pares.append((item, item.representedObject as? String ?? "exterior"))
        }
        for item in itemsModulosInt {
            pares.append((item, "interior"))
        }
        for item in itemsModulosOtras {
            pares.append((item, "otras"))
        }

        let seleccion = Set(cfg.highlightItems)
        // Color del texto: automático (el que más contraste tenga) o el que
        // haya elegido el usuario en Ajustes.
        let textoColor: NSColor
        switch cfg.highlightTextColor {
        case "blanco": textoColor = .white
        case "negro": textoColor = NSColor.textoOscuroResaltado
        default: textoColor = color.textoContraste
        }

        // Ancho real del menú según AppKit con los títulos ya actualizados.
        // La vista ocupa la fila entera, de borde a borde. El alto coincide con
        // la fila estándar del menú (24 pt), el mismo del resaltado del ratón.
        let altoFila: CGFloat = 24
        let ancho = max(120, statusItem.menu?.size.width ?? 240)

        for (item, clave) in pares {
            guard seleccion.contains(clave),
                  !item.isHidden, !item.title.isEmpty else { continue }
            let fila = FilaResaltada(
                frame: NSRect(x: 0, y: 0, width: ancho, height: altoFila)
            )
            fila.texto = item.title
            fila.colorFondo = color
            fila.colorTexto = textoColor
            fila.seleccionado = item.state == .on
            if item.action == #selector(elegirBarra(_:)) {
                fila.onClick = { [weak self, weak item] in
                    guard let item = item else { return }
                    self?.elegirBarra(item)
                }
            }
            item.view = fila
        }
    }

    func updateStatusIcon() {
        statusItem.button?.imagePosition = .imageLeading
        if avisoBarraHasta != nil {
            statusItem.button?.image = simbolo("bell.badge", "bell")
            return
        }
        if needsReconnect {
            statusItem.button?.image = simbolo("exclamationmark.triangle", "thermometer.medium")
        } else if !cfg.polling && datos == nil {
            statusItem.button?.image = simbolo("pause.circle", "thermometer.medium")
        } else {
            statusItem.button?.image = iconoBarra()
        }
        statusItem.button?.toolTip = cfg.polling ? nil : L("Consultas pausadas")
    }

    // Métricas con dato real disponibles ahora para rotar en la barra.
    func metricasRotables() -> [String] {
        guard activo, let datos = datos else { return ["exterior"] }
        let ext = datos["exterior"] as? [String: Any]
        let inte = datos["interior"] as? [String: Any]
        let termo = datos["termostato"] as? [String: Any]
        var lista: [String] = []
        if num(ext?["temperatura"]) != nil { lista.append("exterior") }
        if modoLocalidad {
            if num(ext?["humedad"]) != nil { lista.append("humedad_ext") }
            if num(ext?["presion"]) != nil { lista.append("presion") }
        } else {
            if num(inte?["temperatura"]) != nil { lista.append("interior") }
            if num(inte?["co2"]) != nil { lista.append("co2") }
            if num(inte?["presion"]) != nil { lista.append("presion") }
            if num(termo?["temperatura"]) != nil && num(termo?["consigna"]) != nil {
                lista.append("termostato")
            }
        }
        if primerModulo("viento", en: datos) != nil || vientoPublico() != nil {
            lista.append("viento")
        }
        if primerModulo("lluvia", en: datos) != nil || lluviaPublica() != nil {
            lista.append("lluvia")
        }
        return lista.isEmpty ? [cfg.barValue] : lista
    }

    var valorBarraEfectivo: String {
        if cfg.rotarBarra {
            let disponibles = metricasRotables()
            if let actual = valorBarraRotado, disponibles.contains(actual) {
                return actual
            }
            return disponibles.first ?? cfg.barValue
        }
        return cfg.barValue
    }

    func programarRotacionBarra() {
        rotacionTimer?.invalidate()
        rotacionTimer = nil
        guard cfg.rotarBarra else {
            valorBarraRotado = nil
            return
        }
        let disponibles = metricasRotables()
        if valorBarraRotado == nil || !disponibles.contains(valorBarraRotado!) {
            rotacionIndice = 0
            valorBarraRotado = disponibles.first
        }
        let intervalo = TimeInterval(max(1, cfg.rotarBarraMinutos) * 60)
        rotacionTimer = Timer.scheduledTimer(withTimeInterval: intervalo, repeats: true) { [weak self] _ in
            guard let self = self, self.cfg.rotarBarra else { return }
            let lista = self.metricasRotables()
            guard !lista.isEmpty else { return }
            self.rotacionIndice = (self.rotacionIndice + 1) % lista.count
            self.valorBarraRotado = lista[self.rotacionIndice]
            self.updateBarTitle()
        }
    }

    // Icono segun lo que se muestra en la barra (SF Symbols, modo plantilla).
    func iconoBarra() -> NSImage? {
        switch valorBarraEfectivo {
        case "exterior", "minmax":
            let ext = datos?["exterior"] as? [String: Any]
            switch ext?["es_de_dia"] as? Bool {
            case true: return simbolo("sun.max", "thermometer.medium")
            case false: return simbolo("moon.stars", "moon")
            case nil: return simbolo("thermometer.medium", "thermometer")
            }
        case "interior":
            return simbolo("house", "thermometer.medium")
        case "humedad_ext", "humedad_int":
            return simbolo("humidity", "drop")
        case "presion":
            return simbolo("barometer", "gauge.medium")
        case "co2":
            return simbolo("aqi.medium", "wind")
        case "ruido":
            return simbolo("waveform", "speaker.wave.2")
        case "termostato":
            return simbolo("thermometer.medium", "thermometer")
        case "viento":
            return simbolo("wind", "thermometer")
        case "lluvia":
            return simbolo("cloud.rain", "cloud")
        default:
            return simbolo("thermometer.medium", "thermometer")
        }
    }

    // Tendencia de temperatura de los últimos 30 min. Sin historial suficiente
    // (o con un cambio menor de 0,1°) devuelve una cadena vacía: nunca se
    // inventa una flecha.
    func tendenciaMenu(_ campo: String, actual: Double?) -> String {
        guard let actual = actual,
              let cambio = motorAvisos.tendencia(campo, actual: actual, ventanaMin: 30),
              abs(cambio) >= 0.1 else { return "" }
        let flecha = cambio > 0 ? "↑" : "↓"
        return " \(flecha)\(fmtNum(abs(cambio), 1))° \(L("en 30 min"))"
    }

    func tendenciaBarra(_ campo: String, actual: Double?) -> String {
        guard let actual = actual,
              let cambio = motorAvisos.tendencia(campo, actual: actual, ventanaMin: 30),
              abs(cambio) >= 0.1 else { return "" }
        let flecha = cambio > 0 ? "↑" : "↓"
        return " \(flecha)\(fmtNum(abs(cambio), 1))°"
    }

    func updateBarTitle() {
        updateStatusIcon()
        if avisoBarraHasta != nil {
            statusItem.button?.title = L("Aviso")
            statusItem.button?.toolTip = avisoPendiente
            return
        }
        actualizarIconoCaldera()
        statusItem.button?.toolTip = nil
        guard activo, let datos = datos else {
            statusItem.button?.title = "--"
            return
        }
        let ext = datos["exterior"] as? [String: Any]
        let inte = datos["interior"] as? [String: Any]
        let termo = datos["termostato"] as? [String: Any]
        switch valorBarraEfectivo {
        case "interior":
            statusItem.button?.title = fmtTemp(inte?["temperatura"])
        case "interior_tendencia":
            statusItem.button?.title = fmtTemp(inte?["temperatura"])
                + tendenciaBarra("interior.temperatura",
                                 actual: num(inte?["temperatura"]))
            statusItem.button?.toolTip = L("Tendencia de los últimos 30 minutos.")
        case "minmax":
            if let min = num(ext?["min"]), let max = num(ext?["max"]) {
                statusItem.button?.title = "\(fmtTemp(min))/\(fmtTemp(max))"
            } else {
                statusItem.button?.title = "--"
            }
        case "humedad_ext":
            statusItem.button?.title = num(ext?["humedad"]) != nil
                ? fmtPct(ext?["humedad"]) : "--"
        case "humedad_int":
            statusItem.button?.title = num(inte?["humedad"]) != nil
                ? fmtPct(inte?["humedad"]) : "--"
        case "presion":
            if let presion = num(ext?["presion"]) ?? num(inte?["presion"]) {
                statusItem.button?.title = fmtNum(presion, 0) + " mbar"
            } else {
                statusItem.button?.title = "--"
            }
        case "co2":
            if let co2 = num(inte?["co2"]) {
                statusItem.button?.title = fmtNum(co2, 0) + " ppm"
            } else {
                statusItem.button?.title = "--"
            }
        case "ruido":
            if let ruido = num(inte?["ruido"]) {
                statusItem.button?.title = fmtNum(ruido, 0) + " dB"
            } else {
                statusItem.button?.title = "--"
            }
        case "termostato":
            if let temp = num(termo?["temperatura"]), let consigna = num(termo?["consigna"]) {
                statusItem.button?.title = "\(fmtTemp(temp)) → \(fmtTemp(consigna))"
            } else {
                statusItem.button?.title = "--"
            }
        case "viento":
            if let modulo = primerModulo("viento", en: datos) {
                let datosMod = modulo["datos"] as? [String: Any]
                let dir = flechaViento(num(datosMod?["direccion"]))
                var texto = fmtNum(num(datosMod?["viento"]), 0)
                    + (dir.isEmpty ? "" : " \(dir)")
                if let racha = num(datosMod?["racha"]) {
                    texto += L(" · racha %@", fmtNum(racha, 0))
                }
                statusItem.button?.title = texto
                let origen = rumbo(num(datosMod?["direccion"]))
                if !origen.isEmpty {
                    statusItem.button?.toolTip =
                        L("Viento del %@; la flecha indica hacia donde sopla.", origen)
                }
            } else if let viento = vientoPublico() {
                statusItem.button?.title = viento.valor
                if cfg.polling {
                    statusItem.button?.toolTip = viento.origen
                }
            } else {
                statusItem.button?.title = "--"
            }
        case "lluvia":
            if let modulo = primerModulo("lluvia", en: datos) {
                let datosMod = modulo["datos"] as? [String: Any]
                let actual = num(datosMod?["lluvia"]) ?? num(datosMod?["lluvia_1h"])
                let dec = num(datosMod?["lluvia"]) != nil ? 2 : 1
                var texto = fmtNum(actual, dec) + " mm"
                if let dia = num(datosMod?["lluvia_24h"]) {
                    texto += " · " + fmtNum(dia, 1) + " mm 24 h"
                }
                statusItem.button?.title = texto
            } else if let lluvia = lluviaPublica() {
                statusItem.button?.title = lluvia.valor
                if cfg.polling {
                    statusItem.button?.toolTip = lluvia.origen
                }
            } else {
                statusItem.button?.title = "--"
            }
        case "ninguno":
            statusItem.button?.title = ""
        default:
            statusItem.button?.title = fmtTemp(ext?["temperatura"])
        }
    }

    // Icono extra en la barra mientras la caldera esta encendida. Solo si el
    // dato es fresco y las consultas estan activas: si esta pausado o viejo,
    // mejor ocultar que afirmar algo que ya no sabemos.
    func actualizarIconoCaldera() {
        let fresco = cfg.polling && lastError == nil && datos != nil
            && (lastSuccess.map { Date().timeIntervalSince($0) <= STALE_SECONDS } ?? false)
        let termo = datos?["termostato"] as? [String: Any]
        let visible = fresco && (termo?["caldera"] as? Bool) == true
        guard visible else {
            if let item = statusCaldera {
                NSStatusBar.system.removeStatusItem(item)
                statusCaldera = nil
            }
            return
        }
        if statusCaldera == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.imagePosition = .imageLeading
            // El mismo menu que la barra principal: un solo sitio que mantener.
            item.menu = statusItem.menu
            statusCaldera = item
        }
        statusCaldera?.button?.image = simbolo("flame.fill", "flame")
        statusCaldera?.button?.title = ""
        statusCaldera?.button?.toolTip = L("Caldera encendida según Netatmo")
    }

    func primerModulo(_ tipo: String, en datos: [String: Any]) -> [String: Any]? {
        let modulos = datos["modulos"] as? [[String: Any]] ?? []
        return modulos.first { ($0["tipo"] as? String) == tipo }
    }

    // Valores de la estación pública para la barra. Solo se usan cuando la
    // cuenta no tiene ese sensor; el tooltip deja claro de dónde vienen.
    func vientoPublico() -> (valor: String, origen: String)? {
        guard let favorito = cfg.favorito, favorito.tieneViento,
              let viento = favoritoDatos?["viento"] as? [String: Any],
              let velocidad = num(viento["velocidad"]) else { return nil }
        let direccion = flechaViento(num(viento["direccion"]))
        var texto = fmtNum(velocidad, 0) + (direccion.isEmpty ? "" : " \(direccion)")
        if let racha = num(viento["racha"]) {
            texto += L(" · racha %@", fmtNum(racha, 0))
        }
        let origen = rumbo(num(viento["direccion"]))
        let nota = origen.isEmpty
            ? ""
            : L(" (viento del %@; la flecha indica hacia donde sopla)", origen)
        return (texto, L("Datos públicos de %@", favorito.etiqueta) + nota)
    }

    func lluviaPublica() -> (valor: String, origen: String)? {
        guard let favorito = cfg.favorito, favorito.tieneLluvia,
              let lluvia = favoritoDatos?["lluvia"] as? [String: Any] else { return nil }
        let actual = num(lluvia["actual"]) ?? num(lluvia["hace_1h"])
        guard actual != nil || num(lluvia["hace_24h"]) != nil else { return nil }
        var texto = fmtNum(actual, 2) + " mm"
        if let dia = num(lluvia["hace_24h"]) {
            texto += " · " + fmtNum(dia, 1) + " mm 24 h"
        }
        return (texto, L("Datos públicos de %@", favorito.etiqueta))
    }

    // Sustituye las lecturas principales (interior y exterior) por las de la
    // estación elegida en Ajustes. El termostato y la caldera no dependen de
    // esta selección.
    func datosConEstacionPrincipal(_ json: [String: Any]) -> [String: Any] {
        guard cfg.modo == "cuenta" else { return json }
        return aplicarEstacionPrincipal(json, estacion: cfg.estacionPrincipal)
    }

    func renderModulos(
        _ modulos: [[String: Any]],
        tieneExteriorHeredado: Bool
    ) {
        var exterior: [[String: Any]] = []
        var interior: [[String: Any]] = []
        var otras: [[String: Any]] = []

        var interiorSaltado = false
        var exteriorSaltado = false
        // La estación elegida manda; si ya no existe, se usa la de Netatmo.
        let nombres = Set(modulos.compactMap { $0["estacion"] as? String })
        let elegida = nombres.contains(cfg.estacionPrincipal)
            ? cfg.estacionPrincipal
            : ""
        let estacionPrincipal = elegida.isEmpty
            ? (modulos.first { ($0["principal"] as? Bool) == true }
                .flatMap { $0["estacion"] as? String } ?? "")
            : elegida
        let hayNombre = !estacionPrincipal.isEmpty

        for modulo in modulos {
            let esPrincipal = (modulo["principal"] as? Bool) == true
            let estacion = modulo["estacion"] as? String ?? ""
            let esDePrincipal = hayNombre ? estacion == estacionPrincipal : esPrincipal
            let esOtra = !esDePrincipal
            let tipo = modulo["tipo"] as? String ?? "otro"

            if esDePrincipal && tipo == "interior" && !interiorSaltado {
                // La estación principal ya se muestra como "Interior".
                interiorSaltado = true
                continue
            }
            if esDePrincipal && tipo == "exterior" && tieneExteriorHeredado
                && !exteriorSaltado {
                exteriorSaltado = true
                continue
            }
            if esOtra {
                otras.append(modulo)
            } else if tipo == "exterior" || tipo == "viento" || tipo == "lluvia" {
                exterior.append(modulo)
            } else {
                interior.append(modulo)
            }
        }

        renderGrupo(exterior, en: itemsModulosExt, prefijo: nil, clave: "exterior")
        renderGrupo(interior, en: itemsModulosInt, prefijo: nil, clave: "interior")
        renderGrupo(otras, en: itemsModulosOtras, prefijo: L("Estación "), clave: "otras")
    }

    func renderGrupo(
        _ modulos: [[String: Any]],
        en items: [NSMenuItem],
        prefijo: String?,
        clave: String
    ) {
        var usados = 0
        for modulo in modulos {
            if usados >= items.count { break }
            let tipo = modulo["tipo"] as? String ?? "otro"
            let datosMod = modulo["datos"] as? [String: Any] ?? [:]
            let nombre = (modulo["nombre"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            var etiqueta = nombre
            var partes: [String] = []
            switch tipo {
            case "viento":
                let direccion = flechaViento(num(datosMod["direccion"]))
                var velocidad = fmtNum(num(datosMod["viento"]), 0) + " km/h"
                if !direccion.isEmpty { velocidad += " " + direccion }
                partes.append(velocidad)
                if let racha = num(datosMod["racha"]) {
                    partes.append(L("racha %@ km/h", fmtNum(racha, 0)))
                }
                if etiqueta.isEmpty { etiqueta = L("Viento") }
            case "lluvia":
                if let actual = num(datosMod["lluvia"]) {
                    partes.append(L("%@ mm ahora", fmtNum(actual, 2)))
                }
                if let unaHora = num(datosMod["lluvia_1h"]) {
                    partes.append(fmtNum(unaHora, 1) + " mm 1 h")
                }
                if let dia = num(datosMod["lluvia_24h"]) {
                    partes.append(fmtNum(dia, 1) + " mm 24 h")
                }
                if partes.isEmpty { partes.append("--") }
                if etiqueta.isEmpty { etiqueta = L("Lluvia") }
            case "exterior":
                partes.append(fmtTemp(datosMod["temperatura"]))
                partes.append(fmtPct(datosMod["humedad"]))
                if etiqueta.isEmpty { etiqueta = L("Exterior") }
            default:
                partes.append(fmtTemp(datosMod["temperatura"]))
                partes.append(fmtPct(datosMod["humedad"]))
                if let co2 = num(datosMod["co2"]) {
                    partes.append("CO₂ " + fmtNum(co2, 0) + " ppm")
                }
                if etiqueta.isEmpty { etiqueta = L("Interior") }
            }
            if let bateria = num(modulo["bateria"]), bateria <= 20 {
                partes.append(L("batería %@ %%", fmtNum(bateria, 0)))
            }

            let item = items[usados]
            item.title = (prefijo ?? "") + etiqueta + ": "
                + partes.joined(separator: " · ")
            item.toolTip = prefijo == nil
                ? nil
                : L("Datos de otra estación de tu cuenta, no de la principal.")
            // La flecha de viento apunta hacia donde sopla; el rumbo de
            // procedencia queda en el tooltip para que no haya dudas.
            if tipo == "viento" {
                let origen = rumbo(num(datosMod["direccion"]))
                if !origen.isEmpty {
                    let base = item.toolTip.map { $0 + " " } ?? ""
                    item.toolTip = base
                        + L("Viento del %@; la flecha indica hacia donde sopla.", origen)
                }
            }
            // El bloque de resaltado depende del grupo; dentro de Exterior,
            // viento y lluvia se pueden marcar por separado.
            if clave == "exterior", tipo == "viento" || tipo == "lluvia" {
                item.representedObject = tipo
                item.action = #selector(elegirBarra(_:))
            } else if clave == "exterior" || clave == "interior" {
                item.representedObject = clave
                item.action = #selector(elegirBarra(_:))
            } else {
                item.representedObject = clave
                item.action = #selector(noop(_:))
            }
            item.isHidden = false
            usados += 1
        }
        for indice in usados..<items.count {
            items[indice].title = ""
            items[indice].toolTip = nil
            items[indice].representedObject = nil
            items[indice].isHidden = true
        }
    }

}
