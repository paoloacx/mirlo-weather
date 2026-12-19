// Ventana de gráfica 24 h, exportación PNG e histórico remoto.
import Cocoa
import UniformTypeIdentifiers

extension AppDelegate {
    // ------------------------- gráfica 24 h -------------------------
    // La gráfica vive en su propia ventana flotante para poder cambiar de
    // campo (viento, temperatura, lluvia…) sin que se cierre el cuadro. Se
    // redimensiona como cualquier ventana y recuerda tamaño y posición.
    func construirVentanaGrafica() {
        let ventana = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 380),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        ventana.title = L("Gráfica 24 h")
        ventana.isReleasedWhenClosed = false
        ventana.minSize = NSSize(width: 380, height: 260)
        ventana.level = cfg.graficaFlotante ? .floating : .normal
        ventana.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        ventana.setFrameAutosaveName("MirloGrafica")
        graficaRestaurada = ventana.setFrameUsingName("MirloGrafica")

        let contenido = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: 380))
        ventana.contentView = contenido

        vistaGrafica.translatesAutoresizingMaskIntoConstraints = false
        vistaGrafica.setContentHuggingPriority(.defaultLow, for: .vertical)
        vistaGrafica.setContentHuggingPriority(.defaultLow, for: .horizontal)
        vistaGrafica.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        vistaGrafica.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let etiqueta = NSTextField(labelWithString: L("Campo"))
        etiqueta.font = NSFont.systemFont(ofSize: 11)
        etiqueta.textColor = .secondaryLabelColor
        etiqueta.setContentHuggingPriority(.required, for: .horizontal)

        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.font = NSFont.systemFont(ofSize: 12)
        popup.target = self
        popup.action = #selector(cambiarCampoGrafica(_:))
        popup.setContentHuggingPriority(.defaultLow, for: .horizontal)
        popupGrafica = popup

        let pin = NSButton()
        pin.bezelStyle = .texturedRounded
        pin.setButtonType(.toggle)
        pin.image = NSImage(
            systemSymbolName: "pin",
            accessibilityDescription: L("Mantener encima")
        )
        pin.state = cfg.graficaFlotante ? .on : .off
        pin.target = self
        pin.action = #selector(alternarPinGrafica(_:))
        pin.toolTip = L("Mantener encima")
        pin.imagePosition = .imageOnly
        pin.setAccessibilityLabel(L("Mantener encima"))
        pin.setContentHuggingPriority(.required, for: .horizontal)

        let exportar = NSButton()
        exportar.bezelStyle = .texturedRounded
        exportar.image = NSImage(
            systemSymbolName: "square.and.arrow.up",
            accessibilityDescription: L("Exportar PNG")
        )
        exportar.target = self
        exportar.action = #selector(exportarGrafica(_:))
        exportar.toolTip = L("Exportar PNG")
        exportar.imagePosition = .imageOnly
        exportar.setAccessibilityLabel(L("Exportar PNG"))
        exportar.setContentHuggingPriority(.required, for: .horizontal)

        let barra = NSStackView(views: [etiqueta, popup, pin, exportar])
        barra.orientation = .horizontal
        barra.spacing = 8
        barra.alignment = .centerY
        barra.distribution = .fill
        barra.translatesAutoresizingMaskIntoConstraints = false

        let borrar = NSButton(
            title: L("Borrar historial local…"),
            target: self,
            action: #selector(borrarHistorial(_:))
        )
        borrar.bezelStyle = .inline
        borrar.font = NSFont.systemFont(ofSize: 11)
        borrar.setContentHuggingPriority(.required, for: .horizontal)

        let pie = NSStackView(views: [borrar])
        pie.orientation = .horizontal
        pie.spacing = 8
        pie.alignment = .centerY
        pie.translatesAutoresizingMaskIntoConstraints = false

        let pila = NSStackView(views: [barra, vistaGrafica, pie])
        pila.orientation = .vertical
        pila.spacing = 10
        pila.alignment = .leading
        pila.distribution = .fill
        pila.translatesAutoresizingMaskIntoConstraints = false
        contenido.addSubview(pila)

        NSLayoutConstraint.activate([
            pila.topAnchor.constraint(equalTo: contenido.topAnchor, constant: 12),
            pila.leadingAnchor.constraint(equalTo: contenido.leadingAnchor, constant: 14),
            pila.trailingAnchor.constraint(equalTo: contenido.trailingAnchor, constant: -14),
            pila.bottomAnchor.constraint(equalTo: contenido.bottomAnchor, constant: -12),

            barra.widthAnchor.constraint(equalTo: pila.widthAnchor),
            vistaGrafica.widthAnchor.constraint(equalTo: pila.widthAnchor),
            vistaGrafica.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),
            pie.widthAnchor.constraint(equalTo: pila.widthAnchor),
        ])

        ventanaGrafica = ventana
    }

    @objc func alternarPinGrafica(_ sender: NSButton) {
        cfg.graficaFlotante = sender.state == .on
        cfg.save()
        ventanaGrafica?.level = cfg.graficaFlotante ? .floating : .normal
        if cfg.graficaFlotante {
            ventanaGrafica?.orderFrontRegardless()
        }
    }

    @objc func exportarGrafica(_ sender: Any?) {
        guard let ventana = ventanaGrafica,
              let rep = vistaGrafica.bitmapImageRepForCachingDisplay(
                  in: vistaGrafica.bounds
              ) else { return }
        vistaGrafica.cacheDisplay(in: vistaGrafica.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = L("Mirlo gráfica 24 h.png")
        panel.beginSheetModal(for: ventana) { respuesta in
            guard respuesta == .OK, let url = panel.url else { return }
            try? png.write(to: url, options: .atomic)
        }
    }

    @objc func abrirGrafica(_ sender: Any?) {
        if ventanaGrafica == nil { construirVentanaGrafica() }
        actualizarGrafica()
        // El menú aún se está cerrando cuando llega la acción; se muestra en
        // el siguiente ciclo para que la ventana reciba el foco.
        DispatchQueue.main.async {
            if !self.graficaRestaurada || !self.ventanaGraficaEnPantalla() {
                self.posicionarVentanaGrafica()
            }
            NSApp.activate(ignoringOtherApps: true)
            self.ventanaGrafica?.makeKeyAndOrderFront(nil)
        }
    }

    func ventanaGraficaEnPantalla() -> Bool {
        guard let ventana = ventanaGrafica else { return false }
        return NSScreen.screens.contains { $0.visibleFrame.intersects(ventana.frame) }
    }

    func posicionarVentanaGrafica() {
        guard let ventana = ventanaGrafica else { return }
        let tam = ventana.frame.size
        var origen = NSPoint(x: 0, y: 0)
        if let boton = statusItem.button, let barra = boton.window {
            let rect = barra.convertToScreen(boton.convert(boton.bounds, to: nil))
            origen = NSPoint(
                x: rect.midX - tam.width / 2,
                y: rect.minY - tam.height - 6
            )
        }
        let pantallaObjetivo = statusItem.button?.window?.screen
            ?? NSScreen.main
            ?? NSScreen.screens.first
        if let pantalla = pantallaObjetivo?.visibleFrame {
            origen.x = min(max(origen.x, pantalla.minX + 8),
                           pantalla.maxX - tam.width - 8)
            if origen.y < pantalla.minY + 8 { origen.y = pantalla.minY + 8 }
        }
        ventana.setFrameOrigin(origen)
    }

    // Catálogo de la gráfica. En modo cuenta sale de `modulos` para que cada
    // sensor tenga su propia serie; si todavía no hay lecturas, se usan los
    // campos heredados.
    var catalogoGraficaListo: Bool {
        if modoLocalidad { return true }
        let modulos = datos?["modulos"] as? [[String: Any]] ?? []
        return !modulos.isEmpty
    }

    func camposGraficaDisponibles() -> [CampoGrafica] {
        if modoLocalidad {
            let permitidos: Set<String> = [
                "exterior.temperatura", "exterior.humedad",
                "viento.velocidad", "viento.racha",
                "lluvia.actual", "lluvia.24h",
            ]
            return CAMPOS_GRAFICA.filter { permitidos.contains($0.clave) }
        }

        let modulos = datos?["modulos"] as? [[String: Any]] ?? []
        guard !modulos.isEmpty else { return CAMPOS_GRAFICA }

        var salida: [CampoGrafica] = []
        for modulo in modulos {
            guard let id = modulo["id"] as? String, !id.isEmpty,
                  let tipo = modulo["tipo"] as? String else { continue }
            let datosMod = modulo["datos"] as? [String: Any] ?? [:]
            let estacion = (modulo["estacion"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let nombreModulo = (modulo["nombre"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let etiquetaModulo = nombreModulo.isEmpty
                ? nombreTipoModulo(tipo)
                : nombreModulo
            let grupo = estacion.isEmpty
                ? etiquetaModulo
                : "\(estacion) · \(etiquetaModulo)"

            for campo in camposDeModulo(tipo: tipo, datos: datosMod) {
                salida.append(CampoGrafica(
                    clave: "mod:\(id):\(campo.clave)",
                    nombre: grupo + " — " + campo.nombre,
                    nombreCorto: campo.nombre,
                    unidad: campo.unidad,
                    decimales: campo.decimales,
                    idModulo: id,
                    modulo: nil,
                    tipo: tipo,
                    grupo: grupo,
                    campoBase: campo.clave
                ))
            }
        }

        // Además de los módulos, se mantienen los campos que solo tienen
        // historial local en este Mac (caldera y lluvia instantánea).
        let locales: Set<String> = ["caldera.encendida", "lluvia.actual"]
        for campo in CAMPOS_GRAFICA where locales.contains(campo.clave) {
            salida.append(CampoGrafica(
                clave: campo.clave,
                nombre: campo.nombre,
                nombreCorto: campo.nombreCorto,
                unidad: campo.unidad,
                decimales: campo.decimales,
                idModulo: nil,
                modulo: nil,
                tipo: campo.tipo,
                grupo: L("Este Mac"),
                campoBase: campo.campoBase
            ))
        }
        return salida.isEmpty ? CAMPOS_GRAFICA : salida
    }

    func nombreTipoModulo(_ tipo: String) -> String {
        switch tipo {
        case "exterior": return L("Exterior")
        case "interior": return L("Interior")
        case "viento": return L("Viento")
        case "lluvia": return L("Lluvia")
        case "termostato": return L("Termostato")
        default: return L("Sensor")
        }
    }

    struct CampoModulo {
        let clave: String
        let nombre: String
        let unidad: String
        let decimales: Int
    }

    func camposDeModulo(tipo: String, datos: [String: Any]) -> [CampoModulo] {
        func hay(_ clave: String) -> Bool { num(datos[clave]) != nil }
        var campos: [CampoModulo] = []
        func añadir(_ clave: String, _ nombre: String, _ unidad: String, _ decimales: Int) {
            guard hay(clave) else { return }
            campos.append(CampoModulo(
                clave: clave,
                nombre: nombre,
                unidad: unidad,
                decimales: decimales
            ))
        }

        switch tipo {
        case "exterior":
            añadir("temperatura", L("Temperatura"), "°C", 1)
            añadir("humedad", L("Humedad"), "%", 0)
        case "interior":
            añadir("temperatura", L("Temperatura"), "°C", 1)
            añadir("humedad", L("Humedad"), "%", 0)
            añadir("co2", L("CO₂"), "ppm", 0)
            añadir("presion", L("Presión"), "hPa", 0)
            añadir("ruido", L("Ruido"), "dB", 0)
        case "viento":
            añadir("viento", L("Viento"), "km/h", 0)
            añadir("racha", L("Racha"), "km/h", 0)
        case "lluvia":
            añadir("lluvia", L("Lluvia en 24 h"), "mm", 1)
        case "termostato":
            añadir("temperatura", L("Temperatura"), "°C", 1)
        default:
            añadir("temperatura", L("Temperatura"), "°C", 1)
            añadir("humedad", L("Humedad"), "%", 0)
            añadir("co2", L("CO₂"), "ppm", 0)
            añadir("presion", L("Presión"), "hPa", 0)
            añadir("ruido", L("Ruido"), "dB", 0)
            añadir("viento", L("Viento"), "km/h", 0)
            añadir("racha", L("Racha"), "km/h", 0)
            añadir("lluvia", L("Lluvia en 24 h"), "mm", 1)
        }
        return campos
    }

    func seleccionarCampoGrafica(_ clave: String, en popup: NSPopUpButton) {
        if let item = popup.itemArray.first(where: {
            ($0.representedObject as? String) == clave
        }) {
            popup.select(item)
        }
    }

    @discardableResult
    func actualizarCamposGrafica() -> [CampoGrafica] {
        let campos = camposGraficaDisponibles()
        guard let popup = popupGrafica else { return campos }
        if catalogoGraficaListo,
           !campos.contains(where: { $0.clave == cfg.graphField }) {
            // Por defecto, la temperatura exterior de la primera estación. Si
            // no hay exterior, el primer campo disponible. No se guarda nada
            // mientras el catálogo es el de respaldo: si las lecturas aún no
            // han llegado, se perdería la elección del usuario.
            let preferido = campos.first {
                $0.tipo == "exterior" && $0.campoBase == "temperatura"
            } ?? campos.first
            if let preferido {
                cfg.graphField = preferido.clave
                cfg.save()
            }
        }

        let claves = campos.map { $0.clave }
        if claves != camposGraficaClaves {
            popup.removeAllItems()
            var grupoAnterior = ""
            for campo in campos {
                if !campo.grupo.isEmpty && campo.grupo != grupoAnterior {
                    if popup.numberOfItems > 0 {
                        popup.menu?.addItem(.separator())
                    }
                    grupoAnterior = campo.grupo
                }
                let item = NSMenuItem(
                    title: campo.nombre,
                    action: nil,
                    keyEquivalent: ""
                )
                item.representedObject = campo.clave
                popup.menu?.addItem(item)
            }
            camposGraficaClaves = claves
        }
        seleccionarCampoGrafica(cfg.graphField, en: popup)
        return campos
    }

    @objc func cambiarCampoGrafica(_ sender: NSPopUpButton) {
        guard let clave = sender.selectedItem?.representedObject as? String,
              camposGraficaDisponibles().contains(where: {
                  $0.clave == clave
              }) else { return }
        cfg.graphField = clave
        cfg.save()
        actualizarGrafica()
    }

    func actualizarGrafica() {
        let campos = actualizarCamposGrafica()
        guard let campo = campos.first(where: { $0.clave == cfg.graphField })
            ?? campos.first else { return }
        if catalogoGraficaListo, cfg.graphField != campo.clave {
            cfg.graphField = campo.clave
            cfg.save()
        }

        ventanaGrafica?.title = L("Gráfica 24 h") + " · " + campo.nombreCorto
        vistaGrafica.campo = campo.clave
        vistaGrafica.nombreCampo = campo.nombre
        vistaGrafica.unidadCampo = campo.unidad
        vistaGrafica.decimalesCampo = campo.decimales

        if let remota = historialNetatmo[campo.clave], remota.puntos.count >= 2 {
            vistaGrafica.puntos = remota.puntos
            vistaGrafica.origen = "Netatmo"
            vistaGrafica.nota = ""
        } else {
            // Solo los campos heredados tienen muestras locales.
            vistaGrafica.puntos = campo.idModulo == nil
                ? leerHistorialGrafica(campo: campo.clave)
                : []
            vistaGrafica.origen = "local"
            // Si el módulo ya respondió 404, Netatmo no publica histórico de
            // ese campo: se avisa en el pie para que no parezca un fallo.
            if !modoLocalidad,
               let objetivo = objetivoHistorial(campo),
               moduloSinHistorial.contains(objetivo.etiqueta) {
                vistaGrafica.nota = L("sin histórico de Netatmo")
            } else {
                vistaGrafica.nota = ""
            }
        }
        vistaGrafica.needsDisplay = true
        NSAccessibility.post(element: vistaGrafica, notification: .valueChanged)
        refrescarHistorialNetatmo(campo: campo)
    }

    // Consulta al Worker para un campo: por `id` de módulo (recomendado) o por
    // la forma antigua `modulo=`. La caldera no tiene serie en getmeasure.
    func objetivoHistorial(
        _ campo: CampoGrafica
    ) -> (consulta: String, etiqueta: String, prefijo: String)? {
        if let id = campo.idModulo, !id.isEmpty {
            let codificado = id.addingPercentEncoding(
                withAllowedCharacters: .urlQueryAllowed
            ) ?? id
            return ("id=" + codificado, "id:" + id, "mod:" + id + ":")
        }
        if let modulo = campo.modulo {
            return ("modulo=" + modulo, "modulo:" + modulo, "")
        }
        return nil
    }

    // Pide a Netatmo (a través del Worker) la serie de 24 h del módulo que
    // muestra la gráfica. Se cachea 15 min: en ese tiempo no se repite la
    // consulta ni al cambiar de campo ni al abrir el menú varias veces.
    func refrescarHistorialNetatmo(campo: CampoGrafica) {
        guard !modoLocalidad,
              isConnected, let credential = credential,
              let objetivo = objetivoHistorial(campo),
              !moduloSinHistorial.contains(objetivo.etiqueta),
              !cargandoHistorial.contains(objetivo.etiqueta) else { return }
        if let actual = historialNetatmo[campo.clave],
           Date().timeIntervalSince(actual.cargado) < 15 * 60 { return }
        if let intento = intentoHistorial[objetivo.etiqueta],
           Date().timeIntervalSince(intento) < 5 * 60 { return }

        intentoHistorial[objetivo.etiqueta] = Date()
        cargandoHistorial.insert(objetivo.etiqueta)
        let url = cfg.serviceUrl + "/v1/history?" + objetivo.consulta
        let prefijo = objetivo.prefijo
        let etiqueta = objetivo.etiqueta
        DispatchQueue.global(qos: .utility).async {
            do {
                let result = try httpJSON(
                    url,
                    bearer: credential,
                    timeZone: TimeZone.current.identifier
                )
                DispatchQueue.main.async {
                    self.cargandoHistorial.remove(etiqueta)
                    if result.status == 404 {
                        // El módulo no existe en esta cuenta o no tiene serie:
                        // se usa el historial local cuando lo haya.
                        self.moduloSinHistorial.insert(etiqueta)
                    } else if (200..<300).contains(result.status),
                              let series = result.json?["series"] as? [String: Any] {
                        var cargados = 0
                        for (clave, valor) in series {
                            guard let filas = valor as? [[Any]] else { continue }
                            var puntos: [(ts: Double, valor: Double)] = []
                            for fila in filas where fila.count >= 2 {
                                if let ts = num(fila[0]), let v = num(fila[1]) {
                                    puntos.append((ts: ts, valor: v))
                                }
                            }
                            if puntos.count >= 2 {
                                self.historialNetatmo[prefijo + clave] = (puntos, Date())
                                cargados += 1
                            }
                        }
                        if cargados == 0 { self.moduloSinHistorial.insert(etiqueta) }
                    }
                    self.actualizarGrafica()
                }
            } catch {
                DispatchQueue.main.async {
                    self.cargandoHistorial.remove(etiqueta)
                }
            }
        }
    }

    @objc func borrarHistorial(_ sender: Any?) {
        let alerta = NSAlert()
        alerta.messageText = L("¿Borrar el historial local?")
        alerta.informativeText = L(
            "Se eliminarán las muestras guardadas en este Mac. La gráfica seguirá mostrando el histórico de Netatmo cuando ese campo lo tenga; para los demás empezará de cero y las tendencias de 30/60 min necesitarán nuevos datos. Los avisos y sus reglas no se tocan."
        )
        alerta.addButton(withTitle: L("Borrar historial local"))
        alerta.addButton(withTitle: L("Cancelar"))
        guard alerta.runModal() == .alertFirstButtonReturn else { return }
        try? FileManager.default.removeItem(at: AVISOS_HIST_PATH)
        actualizarGrafica()
    }

    @objc func abrirWeb(_ sender: Any?) {
        if let url = URL(string: NETATMO_WEB) {
            NSWorkspace.shared.open(url)
        }
    }

}
