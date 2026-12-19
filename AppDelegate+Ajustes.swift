// Ajustes, submenú de avisos, evaluación periódica y diagnóstico.
import Cocoa

extension AppDelegate {
    // ------------------------- avisos -------------------------
    func reconstruirSubmenuAvisos() {
        guard itAvisos != nil else { return }
        let s = motorAvisos.snapshot()
        let act = s.activados
        let reglas = s.reglas
        let sub = NSMenu()

        let conf = NSMenuItem(
            title: L("Configurar avisos…"),
            action: #selector(abrirAvisos(_:)),
            keyEquivalent: ""
        )
        conf.target = self
        sub.addItem(conf)

        let probar = NSMenuItem(
            title: L("Probar notificación"),
            action: #selector(probarNotificacion(_:)),
            keyEquivalent: ""
        )
        probar.target = self
        sub.addItem(probar)
        sub.addItem(.separator())

        let toggle = NSMenuItem(
            title: L("Activar avisos"),
            action: #selector(alternarAvisos(_:)),
            keyEquivalent: ""
        )
        toggle.target = self
        toggle.state = act ? .on : .off
        sub.addItem(toggle)
        sub.addItem(.separator())

        let n = reglas.filter { $0.activo }.count
        let ahora = Date().timeIntervalSince1970
        let silenciadas = reglas.filter { ahora < (s.silencios[$0.id] ?? 0) }.count
        var cabTxt = act ? L("Reglas activas: %d de %d", n, reglas.count) : L("Avisos desactivados")
        if silenciadas > 0 {
            cabTxt += silenciadas == 1
                ? L(" · 1 silenciada")
                : L(" · %d silenciadas", silenciadas)
        }
        let cab = NSMenuItem(title: cabTxt, action: #selector(noop(_:)), keyEquivalent: "")
        cab.target = self
        sub.addItem(cab)

        let ultimos = motorAvisos.registroAvisos()
        if ultimos.isEmpty {
            let it = NSMenuItem(
                title: L("Sin avisos disparados todavía"),
                action: #selector(noop(_:)),
                keyEquivalent: ""
            )
            it.target = self
            sub.addItem(it)
        } else {
            for a in ultimos.suffix(8) {
                var t = a.texto
                if t.count > 64 { t = String(t.prefix(63)) + "…" }
                let it = NSMenuItem(
                    title: Self.formatoRegistroAviso.string(from: Date(timeIntervalSince1970: a.ts)) + " · " + t,
                    action: #selector(noop(_:)),
                    keyEquivalent: ""
                )
                it.target = self
                sub.addItem(it)
            }
        }
        itAvisos.title = act ? L("Avisos (%d activos)", n) : L("Avisos (desactivados)")
        itAvisos.submenu = sub
    }

    @objc func abrirAvisos(_ sender: Any?) {
        abrirAjustes(seccion: .avisos)
    }

    @objc func alternarAvisos(_ sender: Any?) {
        let activo = motorAvisos.snapshot().activados
        motorAvisos.modificar { $0.activados = !activo }
        if !activo { NotificationPresenter.shared.pedirPermiso() }
        reconstruirSubmenuAvisos()
        updateMenu()
    }

    @objc func probarNotificacion(_ sender: Any?) {
        let enviar = {
            _ = NotificationPresenter.shared.enviar(
                titulo: L("Mirlo Weather · Prueba"),
                cuerpo: L("Si ves este aviso, las notificaciones funcionan.")
            )
        }
        NotificationPresenter.shared.refrescarPermiso { estado in
            if estado == .authorized || estado == .provisional {
                enviar()
            } else {
                NotificationPresenter.shared.pedirPermiso { ok in
                    if ok {
                        enviar()
                    } else {
                        DispatchQueue.main.async {
                            let alerta = NSAlert()
                            alerta.messageText = L("Notificaciones no permitidas")
                            alerta.informativeText = L(
                                "Actívalas en Ajustes del Sistema › Notificaciones › Mirlo Weather. Mientras tanto, los avisos se muestran en el menú y suenan."
                            )
                            alerta.runModal()
                        }
                    }
                }
            }
        }
    }

    func mostrarAvisoPendiente(_ texto: String) {
        avisoPendiente = texto
        avisoPendienteTimer?.invalidate()
        itAvisoPendiente.title = "⚠︎ " + (texto.count > 80
            ? String(texto.prefix(79)) + "…" : texto)
        itAvisoPendiente.isHidden = false
        // Sin permiso de notificaciones, la barra también lo anuncia unos
        // segundos (icono de campana y "Aviso") para que no pase inadvertido.
        avisoBarraHasta = Date().addingTimeInterval(20)
        avisoBarraTimer?.invalidate()
        avisoBarraTimer = Timer.scheduledTimer(
            withTimeInterval: 20,
            repeats: false
        ) { [weak self] _ in
            self?.avisoBarraHasta = nil
            self?.updateMenu()
        }
        reconstruirSubmenuAvisos()
        updateMenu()
        avisoPendienteTimer = Timer.scheduledTimer(
            withTimeInterval: 20,
            repeats: false
        ) { [weak self] _ in
            self?.avisoPendiente = nil
            self?.itAvisoPendiente.isHidden = true
            self?.updateMenu()
        }
    }

    // `muestra` solo se activa tras un refresco real de lecturas: así se guarda
    // una línea por consulta (~5 min) en vez de tres (lecturas, caldera y
    // estación cercana) con los mismos datos. Los avisos se evalúan siempre.
    func evaluarAvisos(muestra: Bool = false) {
        guard let datos = datos else { return }
        let valores = valoresAvisos(datos: datos)
        if muestra { guardarMuestraAvisos(valores) }
        let actualizado = fechaDelServicio(datos["actualizado"] as? String) ?? lastSuccess
        let necesitaHistorial = motorAvisos.snapshot().reglas.contains {
            $0.activo && $0.campo.contains("_cambio_")
        }
        let historial = necesitaHistorial ? leerHistorialAvisos(horas: 2) : []
        motorAvisos.evaluar(valores: valores, actualizado: actualizado,
                            historial: historial)
    }

    func valoresAvisos(datos: [String: Any]) -> [String: Double] {
        var v: [String: Double] = [:]
        func poner(_ clave: String, _ valor: Double?) {
            if let valor = valor { v[clave] = valor }
        }
        let ext = datos["exterior"] as? [String: Any]
        poner("exterior.temperatura", num(ext?["temperatura"]))
        poner("exterior.humedad", num(ext?["humedad"]))
        poner("exterior.min", num(ext?["min"]))
        poner("exterior.max", num(ext?["max"]))

        let inte = datos["interior"] as? [String: Any]
        poner("interior.temperatura", num(inte?["temperatura"]))
        poner("interior.humedad", num(inte?["humedad"]))
        poner("interior.co2", num(inte?["co2"]))
        poner("interior.ruido", num(inte?["ruido"]))
        poner("interior.presion", num(inte?["presion"]))

        let termo = datos["termostato"] as? [String: Any]
        poner("termostato.temperatura", num(termo?["temperatura"]))
        poner("termostato.consigna", num(termo?["consigna"]))
        if let on = termo?["caldera"] as? Bool {
            v["caldera.encendida"] = on ? 1 : 0
        }
        if let remota = caldera {
            v["caldera.hoy_min"] = Double(remota.hoyMin)
            v["caldera.ayer_min"] = Double(remota.ayerMin)
            v["caldera.mes_h"] = Double(remota.mesMin) / 60
        }

        let modulos = datos["modulos"] as? [[String: Any]] ?? []
        func datosModulo(_ tipo: String) -> [String: Any]? {
            modulos.first { ($0["tipo"] as? String) == tipo }?["datos"] as? [String: Any]
        }
        if let viento = datosModulo("viento") {
            poner("viento.velocidad", num(viento["viento"]))
            poner("viento.racha", num(viento["racha"]))
            poner("viento.direccion", num(viento["direccion"]))
        } else if let viento = favoritoDatos?["viento"] as? [String: Any] {
            poner("viento.velocidad", num(viento["velocidad"]))
            poner("viento.racha", num(viento["racha"]))
            poner("viento.direccion", num(viento["direccion"]))
        }
        if let lluvia = datosModulo("lluvia") {
            poner("lluvia.actual", num(lluvia["lluvia"]))
            poner("lluvia.ultima_hora", num(lluvia["lluvia_1h"]))
            poner("lluvia.24h", num(lluvia["lluvia_24h"]))
        } else if let lluvia = favoritoDatos?["lluvia"] as? [String: Any] {
            poner("lluvia.actual", num(lluvia["actual"]))
            poner("lluvia.ultima_hora", num(lluvia["hace_1h"]))
            poner("lluvia.24h", num(lluvia["hace_24h"]))
        }
        return v
    }

    func comprobarAvisosPeriodicos() {
        guard activo else { return }
        let ahora = Date()
        let actualizado = datos.flatMap {
            fechaDelServicio($0["actualizado"] as? String)
        } ?? lastSuccess
        let edad = actualizado.map { ahora.timeIntervalSince($0) }
        motorAvisos.comprobarObsoletos(
            edadSegundos: edad,
            ultimoIntento: lastAttempt,
            error: lastError
        )
        motorAvisos.comprobarResumen(lineas: lineasResumen())
    }

    func lineasResumen() -> [String] {
        var lineas: [String] = []
        if modoLocalidad {
            if let datos = datos {
                let ext = datos["exterior"] as? [String: Any]
                var linea = L("Exterior: %@ · %@", fmtTemp(ext?["temperatura"]), fmtPct(ext?["humedad"]))
                if let presion = num(ext?["presion"]) {
                    linea += " · \(fmtNum(presion, 0)) mbar"
                }
                lineas.append(linea)
                let modulos = datos["modulos"] as? [[String: Any]] ?? []
                if let viento = modulos.first(where: { ($0["tipo"] as? String) == "viento" }),
                   let valores = viento["datos"] as? [String: Any] {
                    lineas.append(L("Viento: %@ km/h · racha %@ km/h", fmtNum(num(valores["viento"]), 0), fmtNum(num(valores["racha"]), 0)))
                }
                if let lluvia = modulos.first(where: { ($0["tipo"] as? String) == "lluvia" }),
                   let valores = lluvia["datos"] as? [String: Any] {
                    lineas.append(L("Lluvia: %@ mm · %@ mm en 24 h", fmtNum(num(valores["lluvia"]), 2), fmtNum(num(valores["lluvia_24h"]), 1)))
                }
                if let nombre = datos["localidad"] as? String {
                    lineas.append(L("Localidad: %@", nombre))
                }
            } else {
                lineas.append(L("Sin datos de estaciones públicas todavía."))
            }
            lineas.append(L("Avisos registrados hoy: %d", motorAvisos.contarAvisosHoy()))
            return lineas
        }
        if let datos = datos {
            let ext = datos["exterior"] as? [String: Any]
            let inte = datos["interior"] as? [String: Any]
            let termo = datos["termostato"] as? [String: Any]
            lineas.append(
                L("Exterior: mín %@ (%@) · máx %@ (%@)",
                  fmtTemp(ext?["min"]),
                  ext?["min_hora"] as? String ?? "--",
                  fmtTemp(ext?["max"]),
                  ext?["max_hora"] as? String ?? "--")
            )
            lineas.append(
                L("Interior ahora: %@ · %@ · CO₂ %@ ppm",
                  fmtTemp(inte?["temperatura"]),
                  fmtPct(inte?["humedad"]),
                  fmtNum(num(inte?["co2"]), 0))
            )
            if let temp = num(termo?["temperatura"]) {
                var linea = L("Termostato: %@", fmtTemp(temp))
                if let consigna = num(termo?["consigna"]) {
                    linea += L(" · consigna %@", fmtTemp(consigna))
                }
                lineas.append(linea)
            }
        } else {
            lineas.append(L("Sin lecturas recientes del servicio."))
        }
        if let c = caldera {
            lineas.append(
                L("Caldera: %@ hoy · %@ este mes", fmtMinutos(c.hoyMin), fmtMinutos(c.mesMin))
            )
        }
        lineas.append(L("Avisos registrados hoy: %d", motorAvisos.contarAvisosHoy()))
        return lineas
    }

    @objc func despertar(_ notification: Notification) {
        refresh()
    }

    @objc func salir(_ sender: Any?) {
        NSApplication.shared.terminate(nil)
    }

    // ------------------------- ajustes -------------------------
    func cambiarIdioma(_ codigo: String) {
        guard cfg.idioma != codigo else { return }
        cfg.idioma = codigo
        IdiomaApp.aplicar(codigo)
        cfg.save()

        // Reconstruir el menú y las ventanas secundarias con el nuevo idioma.
        buildMenu()
        statusCaldera?.menu = statusItem.menu
        reconstruirSubmenuAvisos()
        updateMenu()

        if let g = ventanaGrafica {
            let visible = g.isVisible
            g.close()
            ventanaGrafica = nil
            popupGrafica = nil
            camposGraficaClaves.removeAll()
            if visible { abrirGrafica(nil) }
        }
        if ventanaEstacion != nil {
            ventanaEstacion?.cerrar()
            ventanaEstacion = nil
        }
        if let ob = onboardingWindow {
            ob.cerrar()
            onboardingWindow = nil
        }
        if let sel = selectorEstaciones {
            sel.cerrar()
            selectorEstaciones = nil
        }
        if let cw = connectWindow {
            cw.close()
            connectWindow = nil
        }

        let pos = settingsWindow?.frameOrigin
        settingsWindow?.close()
        settingsWindow = nil
        mostrarAjustes(nil)
        if let pos = pos {
            settingsWindow?.setFrameOrigin(pos)
        }
    }

    @objc func mostrarAjustes(_ sender: Any?) {
        abrirAjustes(seccion: nil)
    }

    func abrirAjustes(seccion: SeccionAjustes?) {
        if settingsWindow == nil {
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let window = SettingsWindow(
                currentVersion: version,
                motor: motorAvisos,
                pollSeconds: cfg.pollSeconds
            )
            window.onLanguageChanged = { [weak self] codigo in
                self?.cambiarIdioma(codigo)
            }
            window.onHighlightChanged = { [weak self] enabled, color, textColor, items in
                guard let self = self else { return }
                self.cfg.highlight = enabled
                self.cfg.highlightColor = color.hexRGB
                self.cfg.highlightTextColor = textColor
                self.cfg.highlightItems = items.sorted()
                self.cfg.save()
                self.updateMenu()
            }
            window.onBarValueChanged = { [weak self] clave in
                guard let self = self else { return }
                self.cfg.barValue = clave
                self.cfg.save()
                self.updateMenu()
            }
            window.onRotacionBarraChanged = { [weak self] activo, minutos in
                guard let self = self else { return }
                self.cfg.rotarBarra = activo
                self.cfg.rotarBarraMinutos = minutos
                self.cfg.save()
                self.programarRotacionBarra()
                self.updateMenu()
            }
            window.onSectionChanged = { [weak self] valor in
                guard let self = self else { return }
                self.cfg.ajustesSection = valor
                self.cfg.save()
            }
            window.onResetConnection = { [weak self] in
                self?.restablecer(nil)
            }
            window.onCambiarServicio = { [weak self] in
                self?.cambiarServicio(nil)
            }
            window.onClearHistory = { [weak self] in
                self?.borrarHistorial(nil)
            }
            window.onDiagnostics = { [weak self] in
                self?.copiarDiagnostico()
            }
            window.onBuscarEstacion = { [weak self] in
                self?.mostrarEstacionCercana(nil)
            }
            window.onElegirEstaciones = { [weak self] in
                self?.elegirEstaciones(nil)
            }
            window.onConectarCuenta = { [weak self] in
                self?.conectarCuenta(nil)
            }
            window.onEstacionPrincipalChanged = { [weak self] nombre in
                guard let self = self else { return }
                self.cfg.estacionPrincipal = nombre
                self.cfg.save()
                if let bruto = self.datosBrutos {
                    self.datos = self.datosConEstacionPrincipal(bruto)
                }
                self.updateMenu()
                self.settingsWindow?.actualizarEstaciones(
                    self.resumenEstacionesAjustes())
            }
            window.onTestNotification = { [weak self] in
                self?.probarNotificacion(nil)
            }
            #if !APPSTORE
            window.onAutoUpdateChanged = { [weak self] enabled in
                guard let self = self else { return }
                self.cfg.autoUpdate = enabled
                self.cfg.save()
                if enabled {
                    self.updateStatus = L("Comprobación automática activada.")
                    self.settingsWindow?.setStatus(self.updateStatus)
                    self.scheduleUpdateChecks()
                } else {
                    self.updateTimer?.invalidate()
                    self.updateTimer = nil
                    self.updateStatus = L("Comprobación automática desactivada.")
                    self.settingsWindow?.setStatus(self.updateStatus)
                }
            }
            window.onCheckNow = { [weak self] in
                self?.checkForUpdates(manual: true)
            }
            #endif
            settingsWindow = window
        }

        let barra = barraDisponibleAjustes()
        let resumen = resumenEstacionesAjustes()
        let seccionElegida = seccion?.rawValue ?? cfg.ajustesSection
        #if APPSTORE
        settingsWindow?.show(
            language: cfg.idioma,
            barValue: cfg.barValue,
            barra: barra,
            rotarBarra: cfg.rotarBarra,
            rotarMinutos: cfg.rotarBarraMinutos,
            highlight: cfg.highlight,
            color: NSColor.desdeHex(cfg.highlightColor) ?? .systemOrange,
            textColor: cfg.highlightTextColor,
            highlightItems: Set(cfg.highlightItems),
            seccion: seccionElegida,
            resumen: resumen,
            serviceUrl: cfg.serviceUrl.isEmpty ? L("Sin configurar") : cfg.serviceUrl
        )
        #else
        settingsWindow?.show(
            language: cfg.idioma,
            barValue: cfg.barValue,
            barra: barra,
            rotarBarra: cfg.rotarBarra,
            rotarMinutos: cfg.rotarBarraMinutos,
            autoUpdate: cfg.autoUpdate,
            status: updateStatus,
            highlight: cfg.highlight,
            color: NSColor.desdeHex(cfg.highlightColor) ?? .systemOrange,
            textColor: cfg.highlightTextColor,
            highlightItems: Set(cfg.highlightItems),
            seccion: seccionElegida,
            resumen: resumen,
            serviceUrl: cfg.serviceUrl.isEmpty ? L("Sin configurar") : cfg.serviceUrl
        )
        #endif
        settingsWindow?.refrescarAvisos()
    }

    func barraDisponibleAjustes() -> [(clave: String, titulo: String)] {
        let permitidos = CLAVES_BARRA_LOCALIDAD
        return VALORES_BARRA.filter { !modoLocalidad || permitidos.contains($0.0) }
    }

    // Resumen de estaciones y módulos para la sección Estaciones. Se calcula
    // al abrir Ajustes y cada vez que llega una lectura mientras está visible.
    func resumenEstacionesAjustes() -> ResumenEstacionesAjustes {
        let publica = cfg.favorito.map {
            L("%@ (%@ km)", $0.nombre, fmtNum($0.distanciaKm, 1))
        }

        if modoLocalidad {
            var estaciones: [EstacionAjustes] = []
            var publicaLocalidad: String? = nil
            if let loc = cfg.localidad {
                var modulosLoc: [ModuloAjustes] = []
                if let p = composicionLocalidad?.principal {
                    modulosLoc.append(ModuloAjustes(
                        nombre: nombreEstacion(p),
                        tipo: L("Exterior")
                    ))
                }
                if let v = composicionLocalidad?.viento {
                    modulosLoc.append(ModuloAjustes(
                        nombre: nombreEstacion(v),
                        tipo: L("Viento")
                    ))
                }
                if let l = composicionLocalidad?.lluvia {
                    modulosLoc.append(ModuloAjustes(
                        nombre: nombreEstacion(l),
                        tipo: L("Lluvia")
                    ))
                }
                estaciones.append(EstacionAjustes(nombre: loc.nombre, modulos: modulosLoc))
                publicaLocalidad = loc.nombre
            }
            return ResumenEstacionesAjustes(
                modo: L("Estación pública"),
                detalle: L("Sin cuenta de Netatmo. Los datos vienen de la estación pública elegida."),
                estaciones: estaciones,
                publica: publicaLocalidad,
                principalActual: nil,
                principales: [],
                mostrarConectarCuenta: true,
                esModoLocalidad: true
            )
        }

        guard isConnected else {
            return ResumenEstacionesAjustes(
                modo: L("Sin conexión"),
                detalle: L("Conecta tu cuenta de Netatmo para ver las estaciones y sus módulos."),
                estaciones: [],
                publica: publica,
                principalActual: nil,
                principales: [],
                mostrarConectarCuenta: true,
                esModoLocalidad: false
            )
        }

        let modulos = datos?["modulos"] as? [[String: Any]] ?? []
        var orden: [String] = []
        var porEstacion: [String: [ModuloAjustes]] = [:]
        for modulo in modulos {
            var estacion = (modulo["estacion"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if estacion.isEmpty { estacion = L("Mi casa") }
            let nombre = (modulo["nombre"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let tipo = modulo["tipo"] as? String ?? ""
            let visible = nombre.isEmpty ? nombreTipoModulo(tipo) : nombre
            if porEstacion[estacion] == nil {
                porEstacion[estacion] = []
                orden.append(estacion)
            }
            porEstacion[estacion]?.append(
                ModuloAjustes(nombre: visible, tipo: nombreTipoModulo(tipo))
            )
        }

        let estaciones = orden.map {
            EstacionAjustes(nombre: $0, modulos: porEstacion[$0] ?? [])
        }
        let detalle = estaciones.isEmpty
            ? L("Aún no hay lecturas. La primera consulta rellenará esta lista.")
            : L("%d estaciones, %d módulos.", estaciones.count, modulos.count)
        return ResumenEstacionesAjustes(
            modo: L("Cuenta de Netatmo"),
            detalle: detalle,
            estaciones: estaciones,
            publica: publica,
            principalActual: cfg.estacionPrincipal.isEmpty ? nil : cfg.estacionPrincipal,
            principales: orden,
            mostrarConectarCuenta: false,
            esModoLocalidad: false
        )
    }

    @objc func copiarDiagnosticoObjc(_ sender: Any?) {
        copiarDiagnostico()
    }

    func copiarDiagnostico() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let modo: String
        if modoLocalidad {
            modo = "localidad"
        } else if isConnected {
            modo = "cuenta"
        } else {
            modo = "sin conexión"
        }
        let modulos = (datos?["modulos"] as? [[String: Any]])?.count ?? 0
        let avisos = motorAvisos.snapshot()
        let activos = avisos.reglas.filter { $0.activo }.count
        let ultimo = (datos?["actualizado"] as? String) ?? "sin datos"
        let muestras = historialNetatmo.values.reduce(0) { $0 + $1.puntos.count }
        let consulta = lastSuccess.map {
            ISO8601DateFormatter().string(from: $0)
        } ?? "ninguna"
        let lineas = [
            "Mirlo Weather \(version)",
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "Modo: \(modo)",
            "Servicio: \(cfg.serviceUrl.isEmpty ? "sin configurar" : cfg.serviceUrl)",
            "Idioma: \(cfg.idioma)",
            "Último dato: \(ultimo)",
            "Última consulta: \(consulta)",
            "Último error: \(lastError ?? "ninguno")",
            "Módulos: \(modulos)",
            "Historial Netatmo en memoria: \(muestras) muestras",
            "Avisos: \(activos) activos de \(avisos.reglas.count)",
            "Generado: \(ISO8601DateFormatter().string(from: Date()))",
        ]
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(lineas.joined(separator: "\n"), forType: .string)

        NSApp.activate(ignoringOtherApps: true)
        let alerta = NSAlert()
        alerta.messageText = L("Diagnóstico copiado")
        alerta.informativeText = L("Pégalo en el informe de un problema. No incluye tu credencial de Netatmo.")
        alerta.addButton(withTitle: L("Aceptar"))
        alerta.runModal()
    }

    #if !APPSTORE
    func scheduleUpdateChecks() {
        updateTimer?.invalidate()
        updateTimer = nil
        guard cfg.autoUpdate else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.checkForUpdates(manual: false)
        }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            self?.checkForUpdates(manual: false)
        }
    }

    func checkForUpdates(manual: Bool) {
        guard !checkingUpdate else { return }
        guard cfg.autoUpdate || manual else { return }
        checkingUpdate = true
        if manual {
            settingsWindow?.setChecking(true)
        }

        Updater.shared.checkForUpdate { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.checkingUpdate = false
                self.settingsWindow?.setChecking(false)

                switch result {
                case .failure(let error):
                    let message = error.localizedDescription
                    self.updateStatus = message
                    self.settingsWindow?.setStatus(message)
                    if manual {
                        self.showError(L("No se pudo buscar actualizaciones"), message)
                    }

                case .success(let release):
                    if let release = release {
                        self.availableRelease = release
                        self.updateStatus = L("Nueva versión %@ disponible.", release.version)
                        self.settingsWindow?.setStatus(self.updateStatus)
                        self.updateMenu()

                        if manual {
                            self.promptInstall(release)
                        } else if self.cfg.notifiedUpdate != release.version {
                            self.cfg.notifiedUpdate = release.version
                            self.cfg.save()
                            NotificationPresenter.shared.updateAvailable(version: release.version)
                        }
                    } else {
                        self.availableRelease = nil
                        let message = L("Estás en la última versión (%@).", Updater.shared.currentVersion)
                        self.updateStatus = message
                        self.settingsWindow?.setStatus(message)
                        self.updateMenu()

                        if manual {
                            NSApp.activate(ignoringOtherApps: true)
                            let alert = NSAlert()
                            alert.messageText = L("No hay actualizaciones")
                            alert.informativeText = L("Ya tienes la última versión disponible (%@).", Updater.shared.currentVersion)
                            alert.addButton(withTitle: L("Aceptar"))
                            alert.runModal()
                        }
                    }
                }
            }
        }
    }

    @objc func instalarDisponible(_ sender: Any?) {
        if let release = availableRelease {
            promptInstall(release)
        }
    }

    func promptInstall(_ release: AppRelease) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Mirlo Weather \(release.version)"
        var info = L("Tienes la versión %@. ¿Quieres descargarla e instalarla ahora?", Updater.shared.currentVersion)
        if !release.notes.isEmpty {
            info += "\n\n" + String(release.notes.prefix(900))
        }
        alert.informativeText = info
        alert.addButton(withTitle: L("Instalar y reiniciar"))
        alert.addButton(withTitle: L("Más tarde"))
        if alert.runModal() == .alertFirstButtonReturn {
            downloadAndInstall(release)
        }
    }

    func downloadAndInstall(_ release: AppRelease) {
        mostrarAjustes(nil)
        updateStatus = L("Descargando la versión %@…", release.version)
        settingsWindow?.setStatus(updateStatus)
        settingsWindow?.setChecking(true)

        Updater.shared.download(release) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .failure(let error):
                    self.settingsWindow?.setChecking(false)
                    self.updateStatus = L("No se pudo descargar la actualización.")
                    self.settingsWindow?.setStatus(self.updateStatus)
                    self.showError(L("No se pudo descargar la actualización"), error.localizedDescription)

                case .success(let zip):
                    self.updateStatus = L("Instalando la versión %@…", release.version)
                    self.settingsWindow?.setStatus(self.updateStatus)
                    Updater.shared.install(zipURL: zip) { installResult in
                        DispatchQueue.main.async {
                            self.settingsWindow?.setChecking(false)
                            switch installResult {
                            case .failure(let error):
                                self.updateStatus = L("No se pudo instalar la actualización.")
                                self.settingsWindow?.setStatus(self.updateStatus)
                                self.showError(L("No se pudo instalar la actualización"), error.localizedDescription)
                            case .success:
                                self.updateStatus = L("Actualización lista. Reiniciando…")
                                self.settingsWindow?.setStatus(self.updateStatus)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                    NSApp.terminate(nil)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    #endif

    @objc func noop(_ sender: Any?) {}

    // ------------------------- avisos -------------------------
    func showError(_ titulo: String, _ mensaje: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = titulo
        alert.informativeText = mensaje
        alert.addButton(withTitle: L("Aceptar"))
        alert.runModal()
    }

    func pedirTexto(titulo: String, mensaje: String, valor: String,
                            completion: @escaping (String) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let alerta = NSAlert()
        alerta.messageText = titulo
        alerta.informativeText = mensaje
        alerta.addButton(withTitle: L("Guardar"))
        alerta.addButton(withTitle: L("Cancelar"))
        let campo = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        campo.stringValue = valor
        alerta.accessoryView = campo
        alerta.window.initialFirstResponder = campo
        guard alerta.runModal() == .alertFirstButtonReturn else { return }
        completion(campo.stringValue)
    }

}
