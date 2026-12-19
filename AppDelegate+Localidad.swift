// Estación pública cercana, modo solo localidad y localidades guardadas.
import Cocoa

extension AppDelegate {
    // ------------------------- estación cercana -------------------------
    // Si la cuenta no tiene anemómetro o pluviómetro, se ofrece una estación
    // pública de Netatmo cercana. El dato se etiqueta con su nombre: nunca se
    // hace pasar por una lectura propia.
    func actualizarEstacionCercana(_ datos: [String: Any]?) {
        guard let datos = datos else {
            itEstacionCercana.isHidden = true
            itFavViento.isHidden = true
            itFavLluvia.isHidden = true
            actualizarSeparadorEstaciones()
            return
        }
        let modulos = datos["modulos"] as? [[String: Any]] ?? []
        func tieneModulo(_ tipo: String) -> Bool {
            modulos.contains { ($0["tipo"] as? String) == tipo }
        }
        let propioViento = tieneModulo("viento")
        let propioLluvia = tieneModulo("lluvia")
        let fav = cfg.favorito

        var faltan: [String] = []
        if !propioViento && !(fav?.tieneViento ?? false) { faltan.append("viento") }
        if !propioLluvia && !(fav?.tieneLluvia ?? false) { faltan.append("lluvia") }

        if let fav = fav {
            itEstacionCercana.isHidden = false
            itEstacionCercana.title = (faltan.isEmpty ? "" : "⚠︎ ")
                + L("Estación %@", fav.nombre)
            itEstacionCercana.toolTip =
                L("Cambiar o quitar %@. Datos públicos de Netatmo.", fav.etiqueta)
        } else if !propioViento || !propioLluvia {
            itEstacionCercana.isHidden = false
            let que: String
            if !propioViento && !propioLluvia {
                que = L("Sin viento ni lluvia")
            } else if !propioViento {
                que = L("Sin viento")
            } else {
                que = L("Sin lluvia")
            }
            itEstacionCercana.title = L("⚠︎ %@ · Buscar estación cercana…", que)
            itEstacionCercana.toolTip =
                L("Usa los datos públicos de una estación Netatmo cercana.")
        } else {
            itEstacionCercana.isHidden = true
        }

        let mostrarViento = !propioViento && (fav?.tieneViento ?? false)
        let mostrarLluvia = !propioLluvia && (fav?.tieneLluvia ?? false)
        itFavViento.isHidden = !mostrarViento
        itFavLluvia.isHidden = !mostrarLluvia
        let sufijo = sufijoDatoPublico()

        if mostrarViento {
            if let viento = favoritoDatos?["viento"] as? [String: Any],
               let velocidad = num(viento["velocidad"]) {
                var texto = L("Viento: %@ km/h", fmtNum(velocidad, 0))
                let direccion = flechaViento(num(viento["direccion"]))
                if !direccion.isEmpty { texto += " " + direccion }
                if let racha = num(viento["racha"]) {
                    texto += L(" · racha %@ km/h", fmtNum(racha, 0))
                }
                itFavViento.title = texto + sufijo
            } else {
                itFavViento.title = L("Viento: --")
            }
            itFavViento.toolTip = favoritoError
                ?? fav.map { L("Datos públicos de %@", $0.etiqueta) }
        }
        if mostrarLluvia {
            if let lluvia = favoritoDatos?["lluvia"] as? [String: Any] {
                var partes: [String] = []
                if let actual = num(lluvia["actual"]) {
                    partes.append(L("%@ mm ahora", fmtNum(actual, 2)))
                }
                if let unaHora = num(lluvia["hace_1h"]) {
                    partes.append(fmtNum(unaHora, 1) + " mm 1 h")
                }
                if let unDia = num(lluvia["hace_24h"]) {
                    partes.append(fmtNum(unDia, 1) + " mm 24 h")
                }
                itFavLluvia.title = L("Lluvia: %@", partes.isEmpty ? "--" : partes.joined(separator: " · "))
                    + sufijo
            } else {
                itFavLluvia.title = L("Lluvia: --")
            }
            itFavLluvia.toolTip = favoritoError
                ?? fav.map { L("Datos públicos de %@", $0.etiqueta) }
        }
        actualizarSeparadorEstaciones()
    }

    func actualizarSeparadorEstaciones() {
        let hayOtras = itemsModulosOtras.contains { !$0.isHidden }
        let hayPublica = !itEstacionCercana.isHidden
            || !itFavViento.isHidden || !itFavLluvia.isHidden
        sepEstaciones.isHidden = !(hayOtras || hayPublica)
    }

    // " · hace 25 min" solo si el dato público lleva un rato sin renovarse.
    func sufijoDatoPublico() -> String {
        guard let ts = num(favoritoDatos?["actualizado_ts"]) else { return "" }
        let minutos = Int(max(0, Date().timeIntervalSince1970 - ts) / 60)
        return minutos > 20 ? L(" · hace %d min", minutos) : ""
    }

    @objc func mostrarEstacionCercana(_ sender: Any?) {
        if ventanaEstacion == nil {
            let ventana = BuscarEstacionWindow()
            ventana.onBuscar = { [weak self] radio, completion in
                self?.buscarEstaciones(radio: radio, completion: completion)
            }
            ventana.onElegir = { [weak self] favorito in
                self?.guardarFavorito(favorito)
            }
            ventana.onQuitar = { [weak self] in
                self?.quitarFavorito()
            }
            ventanaEstacion = ventana
        }
        ventanaEstacion?.mostrar(favorito: cfg.favorito)
    }

    func buscarEstaciones(
        radio: Int,
        completion: @escaping (Result<[[String: Any]], Error>) -> Void
    ) {
        guard isConnected, let credential = credential else {
            completion(.failure(AppError(L("Conecta la cuenta de Netatmo primero."))))
            return
        }
        let url = cfg.serviceUrl + "/v1/nearby?radio_km=\(radio)"
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let result = try httpJSON(url, bearer: credential)
                guard (200..<300).contains(result.status),
                      let estaciones = result.json?["estaciones"] as? [[String: Any]] else {
                    throw AppError(self.describePublicFailure(result))
                }
                DispatchQueue.main.async { completion(.success(estaciones)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    func guardarFavorito(_ favorito: FavoritoPublico) {
        cfg.favorito = favorito
        cfg.save()
        favoritoDatos = nil
        favoritoActualizado = nil
        favoritoError = nil
        ventanaEstacion?.cerrar()
        updateMenu()
        refrescarFavorito(forzar: true)
    }

    func quitarFavorito() {
        cfg.favorito = nil
        cfg.save()
        favoritoDatos = nil
        favoritoActualizado = nil
        favoritoError = nil
        ventanaEstacion?.cerrar()
        updateMenu()
    }

    func refrescarFavorito(forzar: Bool = false) {
        guard let favorito = cfg.favorito, isConnected,
              let credential = credential, !cargandoFavorito else { return }
        if !forzar, let ultimo = favoritoActualizado,
           Date().timeIntervalSince(ultimo) < 600 { return }

        cargandoFavorito = true
        var componentes = URLComponents(
            string: cfg.serviceUrl + "/v1/public/favorite"
        )
        componentes?.queryItems = [
            URLQueryItem(name: "id", value: favorito.id),
            URLQueryItem(name: "lat", value: String(favorito.lat)),
            URLQueryItem(name: "lon", value: String(favorito.lon)),
        ]
        guard let url = componentes?.url?.absoluteString else {
            cargandoFavorito = false
            return
        }

        DispatchQueue.global(qos: .utility).async {
            do {
                let result = try httpJSON(url, bearer: credential)
                DispatchQueue.main.async {
                    self.cargandoFavorito = false
                    if (200..<300).contains(result.status),
                       let estacion = result.json?["estacion"] as? [String: Any] {
                        self.favoritoDatos = estacion
                        self.favoritoActualizado = Date()
                        self.favoritoError = nil
                        self.evaluarAvisos()
                    } else {
                        self.favoritoError = self.describePublicFailure(result)
                    }
                    self.updateMenu()
                }
            } catch {
                DispatchQueue.main.async {
                    self.cargandoFavorito = false
                    self.favoritoError = error.localizedDescription
                    self.updateMenu()
                }
            }
        }
    }

    func describePublicFailure(_ result: HTTPResult) -> String {
        switch result.json?["error"] as? String {
        case "public_station_not_found":
            return L("La estación ya no comparte sus datos.")
        case "public_station_without_data":
            return L("La estación no publica lluvia ni viento.")
        case "home_location_unavailable":
            return L("Tu estación no tiene ubicación; no se puede buscar cerca.")
        case "invalid_radius", "invalid_coordinates", "invalid_station_id":
            return L("La búsqueda no es válida.")
        case "authorization_expired":
            return L("Vuelve a conectar la cuenta de Netatmo.")
        case "home_stations_unavailable":
            return L("No se pudo leer la ubicación de tu estación.")
        default:
            return L("No se pudieron leer los datos públicos de Netatmo.")
        }
    }

    // ------------------------- modo solo localidad -------------------------
    func buscarAlrededor(
        lat: Double,
        lon: Double,
        radio: Int,
        completion: @escaping (Result<[[String: Any]], Error>) -> Void
    ) {
        var componentes = URLComponents(string: servicioBase + "/v1/public/around")
        componentes?.queryItems = [
            URLQueryItem(name: "lat", value: String(lat)),
            URLQueryItem(name: "lon", value: String(lon)),
            URLQueryItem(name: "radio_km", value: String(radio)),
        ]
        guard let url = componentes?.url?.absoluteString else {
            completion(.failure(AppError(L("La dirección del servicio no es válida."))))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let result = try httpJSON(url)
                guard (200..<300).contains(result.status),
                      let estaciones = result.json?["estaciones"] as? [[String: Any]] else {
                    throw AppError(self.describeAroundFailure(result))
                }
                DispatchQueue.main.async { completion(.success(estaciones)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    func describeAroundFailure(_ result: HTTPResult) -> String {
        switch result.json?["error"] as? String {
        case "invalid_coordinates", "invalid_radius":
            return L("La localidad no es válida para buscar estaciones.")
        case "too_many_attempts":
            return L("Demasiadas búsquedas. Espera unos minutos y vuelve a probar.")
        case "public_service_unavailable":
            return L("El servicio de estaciones públicas no está disponible ahora.")
        case "authorization_expired":
            return L("El servicio necesita volver a autorizarse. Prueba más tarde.")
        case "temporarily_unavailable":
            return L("El servicio está ocupado. Se reintentará.")
        default:
            return (200..<300).contains(result.status)
                ? L("El servicio no devolvió estaciones.")
                : L("No se pudieron leer las estaciones públicas (HTTP %d).", result.status)
        }
    }

    func refrescarLocalidad(manual: Bool = false) {
        guard let localidad = cfg.localidad, !refreshing else {
            updateMenu()
            return
        }
        refreshing = true
        lastAttempt = Date()
        if manual { updateMenu() }
        // Si el usuario cambia de localidad mientras hay una consulta en
        // marcha, la respuesta antigua se descarta en vez de pisar los datos.
        let generacion = generacionLocalidad

        buscarAlrededor(
            lat: localidad.lat,
            lon: localidad.lon,
            radio: localidad.radioKm
        ) { [weak self] resultado in
            guard let self = self, generacion == self.generacionLocalidad else { return }
            self.refreshing = false
            switch resultado {
            case .success(let estaciones):
                self.estacionesLocalidad = estaciones
                let composicion = ComposicionLocalidad.componer(
                    estaciones: estaciones,
                    localidad: localidad
                )
                self.composicionLocalidad = composicion
                self.datos = composicion.datos
                self.avisoLocalidad = composicion.aviso
                self.lastSuccess = Date()
                self.lastError = nil
                self.needsReconnect = false
                self.arranqueTimer?.invalidate()
                self.arranqueTimer = nil
                self.evaluarAvisos(muestra: true)
            case .failure(let error):
                self.lastError = error.localizedDescription
            }
            self.updateMenu()
        }
    }

    func recomponerLocalidad() {
        guard let localidad = cfg.localidad else { return }
        let composicion = ComposicionLocalidad.componer(
            estaciones: estacionesLocalidad,
            localidad: localidad
        )
        composicionLocalidad = composicion
        datos = composicion.datos
        avisoLocalidad = composicion.aviso
        lastSuccess = Date()
        evaluarAvisos(muestra: true)
        updateMenu()
    }

    func activarLocalidad(
        nombre: String,
        lat: Double,
        lon: Double,
        radio: Int,
        estaciones: [[String: Any]],
        seleccion: (principal: String?, viento: String?, lluvia: String?)? = nil,
        completion: ((Result<Int, Error>) -> Void)? = nil
    ) {
        var localidad = LocalidadConfig(
            nombre: nombre,
            lat: lat,
            lon: lon,
            radioKm: radio
        )
        if let seleccion = seleccion {
            localidad.automatico = seleccion.principal == nil
                && seleccion.viento == nil
                && seleccion.lluvia == nil
            localidad.principalId = seleccion.principal
            localidad.vientoId = seleccion.viento
            localidad.lluviaId = seleccion.lluvia
        }
        cfg.modo = "localidad"
        cfg.guardarLocalidad(localidad)
        if cfg.serviceUrl.isEmpty { cfg.serviceUrl = DEFAULT_SERVICE_URL }
        if !["exterior", "humedad_ext", "viento", "lluvia", "ninguno"]
            .contains(cfg.barValue) {
            cfg.barValue = "exterior"
        }
        cfg.save()

        estacionesLocalidad = estaciones
        composicionLocalidad = ComposicionLocalidad.componer(
            estaciones: estaciones,
            localidad: localidad
        )
        datos = composicionLocalidad?.datos
        avisoLocalidad = composicionLocalidad?.aviso
        // La gráfica del modo localidad usa solo muestras de estaciones
        // públicas, no el histórico de la cuenta que hubiera antes.
        historialNetatmo.removeAll()
        moduloSinHistorial.removeAll()
        lastSuccess = Date()
        lastError = nil
        needsReconnect = false
        refreshing = false
        generacionLocalidad += 1
        updateMenu()
        startPolling()
        completion?(.success(estaciones.count))
    }

    func buscarYActivarLocalidad(
        nombre: String,
        lat: Double,
        lon: Double,
        completion: @escaping (Result<Int, Error>) -> Void
    ) {
        buscarAlrededor(lat: lat, lon: lon, radio: 10) { [weak self] resultado in
            guard let self = self else { return }
            switch resultado {
            case .failure(let error):
                completion(.failure(error))
            case .success(let cercanas) where !cercanas.isEmpty:
                self.activarLocalidad(
                    nombre: nombre,
                    lat: lat,
                    lon: lon,
                    radio: 10,
                    estaciones: cercanas,
                    completion: completion
                )
            case .success:
                // Sin estaciones en 10 km: se amplía a 20 km y, si hay,
                // se avisa y se deja elegir a mano cuáles usar.
                self.buscarAlrededor(lat: lat, lon: lon, radio: 20) { [weak self] amplio in
                    guard let self = self else { return }
                    switch amplio {
                    case .failure(let error):
                        completion(.failure(error))
                    case .success(let lejanas) where lejanas.isEmpty:
                        completion(.failure(AppError(L(
                            "No hay estaciones públicas de Netatmo en 20 km. Prueba otra localidad o conecta tu estación."
                        ))))
                    case .success(let lejanas):
                        self.mostrarSelectorLocalidad(
                            estaciones: lejanas,
                            aviso: L(
                                "No hay estaciones a menos de 10 km. Estas están más lejos: elige a mano cuáles usar."
                            ),
                            alGuardar: { [weak self] principal, viento, lluvia in
                                self?.activarLocalidad(
                                    nombre: nombre,
                                    lat: lat,
                                    lon: lon,
                                    radio: 20,
                                    estaciones: lejanas,
                                    seleccion: (principal, viento, lluvia),
                                    completion: completion
                                )
                            },
                            alCancelar: {
                                completion(.failure(AppError(L(
                                    "Selección cancelada. Prueba otra localidad."
                                ))))
                            }
                        )
                    }
                }
            }
        }
    }

    func mostrarSelectorLocalidad(
        estaciones: [[String: Any]],
        aviso: String?,
        alGuardar: @escaping (String?, String?, String?) -> Void,
        alCancelar: (() -> Void)? = nil
    ) {
        if selectorEstaciones == nil {
            selectorEstaciones = SelectorEstacionesWindow()
        }
        guard let ventana = selectorEstaciones else { return }
        ventana.onGuardar = { [weak self] principal, viento, lluvia in
            self?.selectorEstaciones = nil
            alGuardar(principal, viento, lluvia)
        }
        ventana.onCancelar = { [weak self] in
            self?.selectorEstaciones = nil
            alCancelar?()
        }
        let localidad = cfg.localidad
        ventana.mostrar(
            estaciones: estaciones,
            principalId: localidad?.principalId,
            vientoId: localidad?.vientoId,
            lluviaId: localidad?.lluviaId,
            aviso: aviso
        )
    }

    func mostrarOnboarding(localidad: Bool) {
        if onboardingWindow == nil {
            let ventana = OnboardingWindow()
            ventana.onConectar = { [weak self] in
                self?.showConnectWindow(reconnect: false)
            }
            ventana.onLocalidad = { [weak self] nombre, lat, lon, completion in
                self?.buscarYActivarLocalidad(
                    nombre: nombre,
                    lat: lat,
                    lon: lon,
                    completion: completion
                )
            }
            onboardingWindow = ventana
        }
        if localidad {
            onboardingWindow?.mostrarLocalidad(
                nombreActual: cfg.localidad?.nombre,
                volverAlInicio: false
            )
        } else {
            onboardingWindow?.mostrarInicio()
        }
    }

    @objc func cambiarLocalidad(_ sender: Any?) {
        mostrarOnboarding(localidad: true)
    }

    @objc func configurar(_ sender: Any?) {
        mostrarOnboarding(localidad: false)
    }

    @objc func usarLocalidad(_ sender: Any?) {
        mostrarOnboarding(localidad: true)
    }

    @objc func conectarCuenta(_ sender: Any?) {
        showConnectWindow(reconnect: false)
    }

    @objc func elegirEstaciones(_ sender: Any?) {
        guard cfg.localidad != nil else { return }
        guard !estacionesLocalidad.isEmpty else {
            refresh()
            showError(
                L("Todavía no hay estaciones cargadas"),
                L("Espera a que termine la consulta y vuelve a abrir «Elegir estaciones».")
            )
            return
        }
        mostrarSelectorLocalidad(
            estaciones: estacionesLocalidad,
            aviso: L(
                "Elige qué estación aporta cada dato. «Automático» usa la estación más cercana a la mediana de la zona."
            ),
            alGuardar: { [weak self] principal, viento, lluvia in
                guard let self = self, var localidad = self.cfg.localidad else { return }
                localidad.automatico = principal == nil
                    && viento == nil
                    && lluvia == nil
                localidad.principalId = principal
                localidad.vientoId = viento
                localidad.lluviaId = lluvia
                self.cfg.guardarLocalidad(localidad)
                self.cfg.save()
                self.recomponerLocalidad()
            }
        )
    }


    // ------------------------- localidades guardadas -------------------------
    func reconstruirSubmenuLocalidades() {
        let menu = NSMenu()
        let actual = cfg.localidad
        for (indice, loc) in cfg.localidades.enumerated() {
            let item = NSMenuItem(
                title: loc.nombre,
                action: #selector(elegirLocalidadGuardada(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = indice
            item.state = loc.nombre == actual?.nombre ? .on : .off
            item.toolTip = L("Estaciones públicas en %d km a la redonda", loc.radioKm)
            menu.addItem(item)
        }
        if !cfg.localidades.isEmpty { menu.addItem(.separator()) }

        let anadir = NSMenuItem(
            title: L("Añadir localidad…"),
            action: #selector(cambiarLocalidad(_:)),
            keyEquivalent: ""
        )
        anadir.target = self
        menu.addItem(anadir)

        let renombrar = NSMenuItem(
            title: L("Renombrar esta localidad…"),
            action: #selector(renombrarLocalidad(_:)),
            keyEquivalent: ""
        )
        renombrar.target = self
        renombrar.isEnabled = actual != nil
        menu.addItem(renombrar)

        let quitar = NSMenuItem(
            title: L("Quitar esta localidad…"),
            action: #selector(quitarLocalidad(_:)),
            keyEquivalent: ""
        )
        quitar.target = self
        quitar.isEnabled = cfg.localidades.count > 1
        menu.addItem(quitar)

        itCambiarLocalidad.title = L("Localidad")
        itCambiarLocalidad.action = nil
        itCambiarLocalidad.submenu = menu
    }

    @objc func elegirLocalidadGuardada(_ sender: NSMenuItem) {
        guard let indice = sender.representedObject as? Int,
              indice >= 0, indice < cfg.localidades.count else { return }
        activarLocalidadGuardada(cfg.localidades[indice])
    }

    func activarLocalidadGuardada(_ localidad: LocalidadConfig) {
        if let actual = cfg.localidad,
           actual.nombre == localidad.nombre,
           actual.lat == localidad.lat,
           actual.lon == localidad.lon {
            return
        }
        cfg.modo = "localidad"
        cfg.localidad = localidad
        if cfg.serviceUrl.isEmpty { cfg.serviceUrl = DEFAULT_SERVICE_URL }
        cfg.save()

        generacionLocalidad += 1
        refreshing = false
        datos = nil
        datosBrutos = nil
        composicionLocalidad = nil
        avisoLocalidad = nil
        estacionesLocalidad = []
        historialNetatmo.removeAll()
        moduloSinHistorial.removeAll()
        lastSuccess = nil
        lastError = nil
        needsReconnect = false
        updateMenu()
        refrescarLocalidad(manual: true)
    }

    @objc func renombrarLocalidad(_ sender: Any?) {
        guard let actual = cfg.localidad else { return }
        pedirTexto(
            titulo: L("Renombrar localidad"),
            mensaje: L("El nombre solo se usa en este Mac para reconocerla en el menú."),
            valor: actual.nombre
        ) { [weak self] texto in
            guard let self = self else { return }
            let nuevo = texto.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !nuevo.isEmpty, nuevo != actual.nombre else { return }
            guard !self.cfg.localidades.contains(where: { $0.nombre == nuevo }) else {
                self.showError(
                    L("Nombre repetido"),
                    L("Ya hay una localidad guardada con ese nombre.")
                )
                return
            }
            var renombrada = actual
            renombrada.nombre = nuevo
            if let indice = self.cfg.localidades.firstIndex(where: {
                $0.nombre == actual.nombre
            }) {
                self.cfg.localidades[indice] = renombrada
            }
            self.cfg.localidad = renombrada
            self.cfg.save()
            self.updateMenu()
        }
    }

    @objc func quitarLocalidad(_ sender: Any?) {
        guard cfg.localidades.count > 1, let actual = cfg.localidad else { return }
        NSApp.activate(ignoringOtherApps: true)
        let alerta = NSAlert()
        alerta.alertStyle = .warning
        alerta.messageText = L("¿Quitar «%@»?", actual.nombre)
        alerta.informativeText = L(
            "Se elimina de la lista guardada. No se borra ningún historial de lecturas."
        )
        alerta.addButton(withTitle: L("Quitar"))
        alerta.addButton(withTitle: L("Cancelar"))
        guard alerta.runModal() == .alertFirstButtonReturn else { return }
        cfg.localidades.removeAll { $0.nombre == actual.nombre }
        cfg.save()
        if let siguiente = cfg.localidades.first {
            activarLocalidadGuardada(siguiente)
        }
    }
}
