// Consultas al Worker, flujo OAuth y acciones de menú.
import Cocoa

extension AppDelegate {
    // ------------------------- consultas -------------------------
    // Histórico oficial de la caldera (getmeasure de Netatmo). Se cachea un
    // cuarto de hora para no gastar llamadas de más; una consulta manual
    // fuerza la actualización.
    func refrescarCaldera(forzar: Bool = false) {
        guard isConnected, let credential = credential, !cargandoCaldera else { return }
        if !forzar, let cargada = calderaCargada,
           Date().timeIntervalSince(cargada) < 900 { return }

        cargandoCaldera = true
        let url = cfg.serviceUrl + "/v1/boiler"
        DispatchQueue.global(qos: .utility).async {
            do {
                let result = try httpJSON(
                    url,
                    bearer: credential,
                    timeZone: TimeZone.current.identifier
                )
                DispatchQueue.main.async {
                    self.cargandoCaldera = false
                    if (200..<300).contains(result.status),
                       let json = result.json,
                       let hoy = num(json["hoy_min"]),
                       let ayer = num(json["ayer_min"]),
                       let mes = num(json["mes_min"]) {
                        self.caldera = CalderaRemota(
                            hoyMin: Int(hoy),
                            ayerMin: Int(ayer),
                            mesMin: Int(mes),
                            actualizado: json["actualizado"] as? String
                        )
                        self.calderaCargada = Date()
                        self.calderaError = nil
                        self.sinCaldera = false
                        self.evaluarAvisos()
                    } else if result.status == 404 {
                        // La cuenta no tiene caldera: no es un fallo temporal.
                        self.caldera = nil
                        self.calderaError = self.describeCalderaFailure(result)
                        self.sinCaldera = true
                    } else {
                        // Un fallo pasajero no borra el último dato bueno.
                        self.calderaError = self.describeCalderaFailure(result)
                    }
                    self.updateMenu()
                }
            } catch {
                DispatchQueue.main.async {
                    self.cargandoCaldera = false
                    self.calderaError = error.localizedDescription
                    self.updateMenu()
                }
            }
        }
    }

    func describeCalderaFailure(_ result: HTTPResult) -> String {
        switch result.json?["error"] as? String {
        case "boiler_not_found":
            return L("La cuenta no tiene termostato con caldera.")
        case "invalid_time_zone":
            return L("La zona horaria no es válida.")
        case "authorization_expired":
            return L("Vuelve a conectar la cuenta de Netatmo.")
        case "temporarily_unavailable":
            return L("El servicio está ocupado. Se reintentará.")
        case "boiler_data_unavailable":
            return L("Netatmo no devolvió el histórico de la caldera.")
        default:
            return L("No se pudo leer el histórico de la caldera.")
        }
    }

    func startPolling() {
        pollTimer?.invalidate()
        let interval = TimeInterval(max(60, cfg.pollSeconds))
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh(manual: Bool = false) {
        guard !refreshing else { return }
        if modoLocalidad {
            refrescarLocalidad(manual: manual)
            return
        }
        if credential == nil {
            credential = keychainRead()
        }
        guard isConnected, let credential = credential else {
            updateMenu()
            return
        }
        if needsReconnect && !manual {
            return
        }
        guard cfg.polling || manual else {
            updateMenu()
            return
        }
        refreshing = true
        lastAttempt = Date()
        let generation = pauseGeneration
        if manual { updateMenu() }

        let endpoint = cfg.endpoint
        DispatchQueue.global(qos: .utility).async {
            do {
                let result = try httpJSON(
                    endpoint,
                    bearer: credential,
                    timeZone: TimeZone.current.identifier
                )
                DispatchQueue.main.async {
                    self.refreshing = false
                    if (200..<300).contains(result.status), let json = result.json {
                        self.datosBrutos = json
                        self.datos = self.datosConEstacionPrincipal(json)
                        self.lastSuccess = Date()
                        self.lastError = nil
                        self.needsReconnect = false
                        self.arranqueTimer?.invalidate()
                        self.arranqueTimer = nil
                        // Una consulta manual con exito reanuda las consultas.
                        if manual && !self.cfg.polling
                            && generation == self.pauseGeneration {
                            self.cfg.polling = true
                            self.cfg.save()
                        }
                        self.refrescarFavorito()
                        self.refrescarCaldera(forzar: manual)
                        self.evaluarAvisos(muestra: true)
                    } else {
                        self.applyFailure(status: result.status, json: result.json)
                    }
                    self.updateMenu()
                }
            } catch {
                DispatchQueue.main.async {
                    self.refreshing = false
                    self.lastError = error.localizedDescription
                    self.updateMenu()
                }
            }
        }
    }

    func applyFailure(status: Int, json: [String: Any]?) {
        let code = json?["error"] as? String ?? ""
        switch (status, code) {
        case (401, _):
            requireReconnect(L("La credencial no es válida. Reconecta la cuenta."))
        case (429, _):
            lastError = L("Demasiados intentos. Espera unos minutos.")
        case (503, "authorization_expired"):
            requireReconnect(L("Netatmo exige volver a autorizar la cuenta."))
        case (503, "temporarily_unavailable"):
            lastError = L("El servicio está ocupado. Se reintentará.")
        case (502, _):
            lastError = L("No se pudieron leer los datos de Netatmo.")
        default:
            lastError = L("Error del servicio (HTTP %d).", status)
        }
    }

    func requireReconnect(_ message: String) {
        let yaAvisado = needsReconnect
        needsReconnect = true
        lastError = message
        if !yaAvisado {
            NotificationPresenter.shared.reconnectNeeded()
        }
    }

    // ------------------------- conexion OAuth -------------------------
    @objc func conectar(_ sender: Any?) {
        showConnectWindow(reconnect: credential != nil)
    }

    @objc func reconectar(_ sender: Any?) {
        showConnectWindow(reconnect: true)
    }

    func showConnectWindow(reconnect: Bool) {
        if connectWindow == nil {
            let window = ConnectWindow()
            window.onConnect = { [weak self] in self?.connectFromWindow() }
            connectWindow = window
        }
        connectWindow?.configure(reconnect: reconnect)
        connectWindow?.show()
    }

    func connectFromWindow() {
        let url = cfg.serviceUrl.isEmpty ? DEFAULT_SERVICE_URL : cfg.serviceUrl
        guard !url.isEmpty else {
            connectWindow?.setError(L("Falta la dirección del servicio."))
            return
        }
        beginConnect(serviceUrl: url)
    }

    func limpiarCachesCuenta() {
        historialNetatmo.removeAll()
        moduloSinHistorial.removeAll()
        intentoHistorial.removeAll()
        caldera = nil
        calderaCargada = nil
        calderaError = nil
        sinCaldera = false
        favoritoDatos = nil
        favoritoActualizado = nil
        favoritoError = nil
    }

    @objc func cambiarServicio(_ sender: Any?) {
        askService(prefill: cfg.serviceUrl) { url in
            if url != self.cfg.serviceUrl {
                keychainDelete()
                self.credential = nil
                self.cfg.serviceUrl = url
                self.cfg.endpoint = ""
                self.cfg.installationId = UUID().uuidString.lowercased()
                self.cfg.save()
                self.datos = nil
                self.datosBrutos = nil
                self.lastSuccess = nil
                self.lastError = nil
                self.needsReconnect = false
                self.limpiarCachesCuenta()
            }
            self.showConnectWindow(reconnect: false)
            self.beginConnect(serviceUrl: url)
        }
    }

    @objc func restablecer(_ sender: Any?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("¿Restablecer la conexión?")
        alert.informativeText = L(
            "Se borrarán la credencial local y el identificador de instalación. Después tendrás que volver a autorizar la cuenta de Netatmo."
        )
        alert.addButton(withTitle: L("Restablecer"))
        alert.addButton(withTitle: L("Cancelar"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        keychainDelete()
        credential = nil
        cfg.endpoint = ""
        cfg.installationId = UUID().uuidString.lowercased()
        cfg.save()
        datos = nil
        datosBrutos = nil
        lastSuccess = nil
        lastError = nil
        needsReconnect = false
        pending = nil
        connecting = false
        limpiarCachesCuenta()
        updateMenu()
        showConnectWindow(reconnect: false)
    }

    func askService(prefill: String, completion: @escaping (String) -> Void) {
        let alert = NSAlert()
        alert.messageText = L("Servicio de Mirlo Weather")
        alert.informativeText = L(
            "Escribe la dirección del servicio (Cloudflare Worker). Debe empezar por https://"
        )
        alert.addButton(withTitle: L("Continuar"))
        alert.addButton(withTitle: L("Cancelar"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 24))
        field.stringValue = prefill
        field.placeholderString = "https://mi-servicio.workers.dev"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let url = normalizarServicio(field.stringValue) else {
            showError(
                L("Dirección no válida"),
                L("Usa una URL https (o http solo para localhost), sin rutas ni parámetros.")
            )
            return
        }
        completion(url)
    }

    func beginConnect(serviceUrl: String) {
        guard !connecting else { return }
        let usarCredencial = serviceUrl == cfg.serviceUrl ? credential : nil
        let appState = randomToken()
        let verifier = randomToken()
        let challenge = sha256Base64url(verifier)
        let installationId = cfg.installationId

        pending = PendingOAuth(
            appState: appState,
            verifier: verifier,
            serviceUrl: serviceUrl,
            credential: usarCredencial
        )
        connecting = true
        connectWindow?.setWaiting(L("Abriendo el navegador…"))
        updateMenu()

        let body: [String: Any] = [
            "state": appState,
            "redirect_uri": APP_CALLBACK,
            "installation_id": installationId,
            "code_challenge": challenge,
            "code_challenge_method": "S256",
        ]

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let result = try httpJSON(
                    serviceUrl + "/v1/oauth/start",
                    method: "POST",
                    body: body,
                    bearer: usarCredencial
                )
                guard (200..<300).contains(result.status),
                      let authorization = result.json?["authorization_url"] as? String,
                      let url = URL(string: authorization) else {
                    throw AppError(self.describeStartFailure(result))
                }
                DispatchQueue.main.async {
                    self.connecting = false
                    self.connectWindow?.setWaiting(L("Esperando autorización en el navegador…"))
                    self.updateMenu()
                    NSWorkspace.shared.open(url)
                }
            } catch {
                DispatchQueue.main.async {
                    self.connecting = false
                    self.pending = nil
                    self.updateMenu()
                    self.reportConnectError(error.localizedDescription)
                }
            }
        }
    }

    func reportConnectError(_ message: String) {
        if let window = connectWindow, window.isVisible {
            window.setError(message)
        } else {
            showError(L("No se pudo conectar"), message)
        }
    }

    func handleCallback(_ url: URL) {
        guard let pending = pending else {
            // Un callback repetido o antiguo no es un error. Puede llegar
            // incluso antes de terminar de arrancar la app, así que no se
            // toca la interfaz: solo se trae al frente si ya está lista.
            if credential != nil {
                NSApp.activate(ignoringOtherApps: true)
            }
            return
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = components?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value
        }

        guard value("state") == pending.appState else {
            // Respuesta de otra solicitud: se ignora sin interrumpir.
            return
        }
        if let error = value("error") {
            self.pending = nil
            updateMenu()
            let motivo = error == "access_denied"
                ? L("Has cancelado la autorización en Netatmo.")
                : L("Netatmo no autorizó la conexión (%@).", error)
            reportConnectError(motivo)
            return
        }
        guard let code = value("code"), !code.isEmpty else {
            self.pending = nil
            updateMenu()
            reportConnectError(L("Netatmo no devolvió un código de autorización."))
            return
        }

        connecting = true
        connectWindow?.setWaiting(L("Terminando la conexión…"))
        updateMenu()
        let body: [String: Any] = [
            "code": code,
            "state": pending.appState,
            "installation_id": cfg.installationId,
            "code_verifier": pending.verifier,
        ]

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let result = try httpJSON(
                    pending.serviceUrl + "/v1/oauth/redeem",
                    method: "POST",
                    body: body,
                    bearer: pending.credential
                )
                guard (200..<300).contains(result.status),
                      let credential = result.json?["credential"] as? String,
                      let endpoint = result.json?["endpoint"] as? String,
                      !credential.isEmpty, !endpoint.isEmpty else {
                    throw AppError(self.describeRedeemFailure(result))
                }
                guard keychainSave(credential) else {
                    throw AppError(L("No se pudo guardar la credencial en el Llavero."))
                }
                DispatchQueue.main.async {
                    self.credential = credential
                    self.cfg.serviceUrl = pending.serviceUrl
                    self.cfg.endpoint = endpoint
                    self.cfg.modo = "cuenta"
                    self.cfg.save()
                    self.pending = nil
                    self.connecting = false
                    self.datos = nil
                    self.datosBrutos = nil
                    self.lastSuccess = nil
                    self.lastError = nil
                    self.needsReconnect = false
                    self.limpiarCachesCuenta()
                    NSApp.activate(ignoringOtherApps: true)
                    self.connectWindow?.setSuccess()
                    self.updateMenu()
                    self.refresh()
                }
            } catch {
                DispatchQueue.main.async {
                    self.connecting = false
                    self.pending = nil
                    self.updateMenu()
                    self.reportConnectError(error.localizedDescription)
                }
            }
        }
    }

    func describeStartFailure(_ result: HTTPResult) -> String {
        switch codigoError(result) {
        case "not_configured":
            return L("El servicio no tiene configurada la app de Netatmo.")
        case "installation_not_verified":
            return L("La instalación ya existe en el servicio, pero la credencial local no está disponible. Usa «Restablecer conexión».")
        case "too_many_attempts":
            return L("Demasiados intentos. Espera unos minutos y vuelve a probar.")
        case "invalid_connection_request":
            return L("El servicio rechazó la solicitud de conexión. Comprueba la dirección.")
        default:
            return L("El servicio respondió HTTP %d.", result.status)
        }
    }

    func describeRedeemFailure(_ result: HTTPResult) -> String {
        switch codigoError(result) {
        case "invalid_or_expired_code":
            return L("El código de conexión caducó. Vuelve a conectar la cuenta.")
        case "installation_not_verified":
            return L("La instalación no se pudo verificar. Usa «Restablecer conexión» y vuelve a empezar.")
        case "installation_already_registered":
            return L("La instalación ya estaba registrada. Usa «Restablecer conexión».")
        case "too_many_attempts":
            return L("Demasiados intentos. Espera unos minutos y vuelve a probar.")
        default:
            return L("El servicio respondió HTTP %d.", result.status)
        }
    }

    // ------------------------- acciones -------------------------
    // El menú de la barra ya declara ⌘, y ⌘R, pero esos atajos solo llegan a la
    // app mientras el menú está abierto. Este monitor los atiende también
    // cuando hay una ventana de Mirlo en primer plano (Ajustes, gráfica…) y
    // permite cerrar la gráfica con Esc.
    func instalarAtajosLocales() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] evento in
            guard let self = self else { return evento }
            let cmd = evento.modifierFlags.contains(.command)
            if cmd, let tecla = evento.charactersIgnoringModifiers?.lowercased() {
                if tecla == "," {
                    self.mostrarAjustes(nil)
                    return nil
                }
                if tecla == "r" {
                    self.actualizarAhora(nil)
                    return nil
                }
            }
            if evento.keyCode == 53,
               let ventana = self.ventanaGrafica,
               ventana.isVisible,
               ventana.attachedSheet == nil,
               NSApp.keyWindow === ventana {
                ventana.orderOut(nil)
                return nil
            }
            return evento
        }
    }

    @objc func actualizarAhora(_ sender: Any?) {
        if activo {
            refresh(manual: true)
        } else {
            conectar(sender)
        }
    }

    @objc func elegirBarra(_ sender: NSMenuItem) {
        guard let clave = sender.representedObject as? String else { return }
        cfg.barValue = clave
        if cfg.rotarBarra {
            cfg.rotarBarra = false
            programarRotacionBarra()
        }
        cfg.save()
        updateMenu()
        if settingsWindow?.isVisible == true {
            settingsWindow?.sincronizarBarra(valor: cfg.barValue, rotar: cfg.rotarBarra)
        }
    }

}
