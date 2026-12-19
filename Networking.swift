// Cliente HTTP, validación de URLs y utilidades PKCE/OAuth.
import CryptoKit
import Foundation

// ----------------------------- criptografia -----------------------------
func randomToken() -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
    return Data(bytes).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

func sha256Base64url(_ value: String) -> String {
    let digest = SHA256.hash(data: Data(value.utf8))
    return Data(digest).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

// ----------------------------- red -----------------------------
struct HTTPResult {
    let status: Int
    let json: [String: Any]?
    let text: String
}

func httpJSON(
    _ urlString: String,
    method: String = "GET",
    body: [String: Any]? = nil,
    bearer: String? = nil,
    timeZone: String? = nil,
    timeout: TimeInterval = 20
) throws -> HTTPResult {
    guard let url = URL(string: urlString) else { throw AppError(L("URL no válida")) }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = timeout
    request.setValue("NetatmoFree/0.1", forHTTPHeaderField: "User-Agent")
    if let timeZone = timeZone, !timeZone.isEmpty {
        request.setValue(timeZone, forHTTPHeaderField: "X-Time-Zone")
    }
    if let body = body {
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    if let bearer = bearer, !bearer.isEmpty {
        request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
    }

    let sem = DispatchSemaphore(value: 0)
    var outData: Data?
    var outResponse: URLResponse?
    var outError: Error?
    let task = URLSession.shared.dataTask(with: request) { data, response, error in
        outData = data
        outResponse = response
        outError = error
        sem.signal()
    }
    task.resume()

    if sem.wait(timeout: .now() + timeout + 5) == .timedOut {
        task.cancel()
        throw AppError(L("El servicio no respondió a tiempo"))
    }
    if let error = outError {
        throw AppError(L("Error de red: %@", error.localizedDescription))
    }
    guard let http = outResponse as? HTTPURLResponse, let data = outData else {
        throw AppError(L("Sin respuesta del servicio"))
    }
    let text = String(data: data, encoding: .utf8) ?? ""
    let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    return HTTPResult(status: http.statusCode, json: json, text: text)
}

func normalizarServicio(_ raw: String) -> String? {
    var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    while value.hasSuffix("/") { value.removeLast() }
    guard let url = URL(string: value),
          let scheme = url.scheme?.lowercased(),
          let host = url.host, !host.isEmpty,
          url.path.isEmpty || url.path == "/",
          url.query == nil, url.fragment == nil else { return nil }
    if scheme == "https" { return value }
    if scheme == "http" && (host == "127.0.0.1" || host == "localhost") { return value }
    return nil
}

func codigoError(_ resultado: HTTPResult) -> String {
    resultado.json?["error"] as? String ?? ""
}

