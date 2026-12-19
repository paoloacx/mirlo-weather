// Almacenamiento seguro de credenciales en el Llavero de macOS.
import Foundation
import Security

// ----------------------------- llavero -----------------------------
// En la versión de App Store se usa el llavero de datos protegidos, propio de la
// app: no pide permiso al usuario y no toca elementos de otras apps.
func keychainBase() -> [String: Any] {
    var q: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: KEYCHAIN_SERVICE,
        kSecAttrAccount as String: KEYCHAIN_ACCOUNT,
    ]
    #if APPSTORE
    q[kSecUseDataProtectionKeychain as String] = true
    #endif
    return q
}

func keychainRead() -> String? {
    var q = keychainBase()
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
          let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
}

func keychainSave(_ value: String) -> Bool {
    let base = keychainBase()
    SecItemDelete(base as CFDictionary)
    var add = base
    add[kSecValueData as String] = Data(value.utf8)
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
}

func keychainDelete() {
    SecItemDelete(keychainBase() as CFDictionary)
}

