import Foundation
import Security

/// API 金鑰（Gemini、Claude）只存在這支手機的 Keychain。
/// 以前整份設定（含金鑰）會跟著班表寫進 App Group，同一張憑證的其他 App 都讀得到；
/// 現在 PayrollSettings 編碼時不寫金鑰，這裡負責把金鑰放回記憶體、搬走舊檔裡的金鑰。
extension SharedStore {

    private static let secretService = "com.mrhaibaoseal.shiftpay.secrets"
    private static let geminiAccount = "gemini-api-key"
    private static let claudeAccount = "claude-api-key"

    /// 小工具等 extension 不碰金鑰（它們讀不到也用不到）。
    internal var isAppExtension: Bool {
        Bundle.main.bundleURL.pathExtension == "appex"
    }

    private enum SecretRead {
        case value(String)
        case missing
        case unreadable
    }

    private func readSecret(_ account: String) -> SecretRead {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.secretService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return .missing }
        guard status == errSecSuccess, let d = item as? Data, let s = String(data: d, encoding: .utf8) else { return .unreadable }
        return .value(s)
    }

    @discardableResult
    private func writeSecret(_ value: String, account: String) -> Bool {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.secretService,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        if value.isEmpty { return true }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    /// 把 Keychain 的金鑰放進 state.settings。舊版存檔還帶著金鑰的話，先搬進 Keychain。
    /// 回傳 true＝舊檔裡有金鑰而且已經安全搬好，呼叫端要重存一次把舊檔洗掉。
    internal func attachSecrets(to state: inout ShiftPayState) -> Bool {
        let legacyGemini = state.settings.apiKey
        let legacyClaude = state.settings.claudeApiKey
        let hadLegacy = !legacyGemini.isEmpty || !legacyClaude.isEmpty

        if isAppExtension {
            // extension 不搬也不重存；而且不讓舊檔的金鑰留在記憶體
            state.settings.apiKey = ""
            state.settings.claudeApiKey = ""
            secretsReadable = false
            return false
        }

        var migrated = true
        func resolve(_ legacy: String, _ account: String) -> String? {
            switch readSecret(account) {
            case .value(let v):
                return v
            case .missing:
                if legacy.isEmpty { return "" }
                writeSecret(legacy, account: account)
                if case .value(let v) = readSecret(account), v == legacy { return legacy }
                migrated = false
                return legacy
            case .unreadable:
                migrated = false
                return nil
            }
        }
        let gemini = resolve(legacyGemini, Self.geminiAccount)
        let claude = resolve(legacyClaude, Self.claudeAccount)
        secretsReadable = (gemini != nil && claude != nil)
        state.settings.apiKey = gemini ?? legacyGemini
        state.settings.claudeApiKey = claude ?? legacyClaude
        return hadLegacy && migrated && secretsReadable
    }

    /// 存檔時把金鑰寫進 Keychain（有變才寫）。Keychain 讀不到時不動，避免把金鑰洗成空白。
    internal func persistSecrets(from settings: PayrollSettings) {
        guard !isAppExtension, secretsReadable else { return }
        for (value, account) in [(settings.apiKey, Self.geminiAccount), (settings.claudeApiKey, Self.claudeAccount)] {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            switch readSecret(account) {
            case .value(let v) where v == trimmed: continue
            case .missing where trimmed.isEmpty: continue
            case .unreadable: continue
            default: writeSecret(trimmed, account: account)
            }
        }
    }
}
