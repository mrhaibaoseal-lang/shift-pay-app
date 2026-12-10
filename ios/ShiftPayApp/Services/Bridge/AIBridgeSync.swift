import Foundation
import Security
import Observation

/// App token 只存在這支手機的 Keychain（不進 App Group、不進備份、不進 repo）。
enum AIBridgeKeychain {
    private static let service = "com.mrhaibaoseal.shiftpay.aibridge"
    private static let account = "app-token"

    static func read() -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    @discardableResult
    static func save(_ token: String) -> Bool {
        delete()
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(q as CFDictionary)
    }
}

/// 和 shiftpay-bridge Worker 溝通：回前景時拉收件匣 → 放進「AI 送來的班表」等你確認 → ack → 上傳唯讀快照。
/// AI 送來的班表一律要你按確認才寫進班表（寫入走 vm.save()，鬧鐘照舊由 App 自己排）。
@MainActor
@Observable
final class AIBridgeSync {
    static let shared = AIBridgeSync()

    private enum Key {
        static let url = "shiftpay.aibridge.url"
        static let lastSync = "shiftpay.aibridge.lastSync"
        static let lastError = "shiftpay.aibridge.lastError"
        /// 已經收進來（或已處理）的批次 id，ack 失敗重拉時不要再收一次
        static let seen = "shiftpay.aibridge.seenIds"
    }

    private let defaults = UserDefaults.standard
    private(set) var syncing = false
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    private(set) var pending: [AIBridgeBatch] = []
    /// 設定頁打開時用來觸發 UI 重讀（連接狀態存在 Keychain，Observation 看不到）
    private(set) var connectionTick = 0

    private init() {
        lastSync = defaults.object(forKey: Key.lastSync) as? Date
        lastError = defaults.string(forKey: Key.lastError)
        pending = AIBridgePendingStore.load()
    }

    var baseURL: String { _ = connectionTick; return defaults.string(forKey: Key.url) ?? "" }
    var isConnected: Bool { !baseURL.isEmpty && AIBridgeKeychain.read() != nil }
    var pendingDayCount: Int { pending.reduce(0) { $0 + $1.shifts.count + $1.deletes.count } }

    /// 使用者貼的網址整理成 https://xxx.workers.dev（去掉 /setup、/mcp 等路徑）。
    static func normalize(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        guard var c = URLComponents(string: s), let host = c.host, host.contains(".") else { return nil }
        c.scheme = "https"
        c.path = ""
        c.query = nil
        c.fragment = nil
        return c.string
    }

    // MARK: - 連接

    /// 測試網址＋App token，成功才存起來並馬上同步。回傳錯誤訊息（nil＝成功）。
    func connect(url raw: String, token rawToken: String, state: ShiftPayState) async -> String? {
        guard let base = Self.normalize(raw) else { return "網址看起來不對，要像 https://shiftpay-bridge.xxx.workers.dev" }
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.hasPrefix("spa_") else {
            if token.hasPrefix("spc_") || token.hasPrefix("spm_") { return "這是給 Claude／Muse 的，App 要貼 setup 頁的 spa_ 開頭那組" }
            return "App token 要是 spa_ 開頭（Worker 的 /setup 頁產生）"
        }
        do {
            _ = try await request("GET", "/api/status", base: base, token: token)
        } catch {
            return describe(error)
        }
        guard AIBridgeKeychain.save(token) else { return "token 存不進 Keychain" }
        defaults.set(base, forKey: Key.url)
        connectionTick += 1
        await sync(state: state, force: true)
        return nil
    }

    func disconnect() {
        AIBridgeKeychain.delete()
        defaults.removeObject(forKey: Key.url)
        defaults.removeObject(forKey: Key.lastError)
        lastError = nil
        // 中斷後不再套用 AI 留下、還沒確認的班表
        pending = []
        AIBridgePendingStore.save([])
        connectionTick += 1
    }

    // MARK: - 同步

    /// 回前景時呼叫；30 秒內同步過就跳過。
    func sync(state: ShiftPayState, force: Bool = false) async {
        guard isConnected, !syncing else { return }
        if !force, let last = lastSync, Date().timeIntervalSince(last) < 30 { return }
        syncing = true
        defer { syncing = false }
        do {
            try await pullInbox()
            try await uploadSnapshot(state: state)
            let now = Date()
            lastSync = now
            defaults.set(now, forKey: Key.lastSync)
            lastError = nil
            defaults.removeObject(forKey: Key.lastError)
        } catch {
            lastError = describe(error)
            defaults.set(lastError, forKey: Key.lastError)
        }
    }

    private func pullInbox() async throws {
        let data = try await request("GET", "/api/inbox")
        let batches = try JSONDecoder().decode(AIBridgeInboxResponse.self, from: data).batches
        guard !batches.isEmpty else { return }

        var seen = defaults.stringArray(forKey: Key.seen) ?? []
        let known = Set(seen).union(pending.map(\.id))
        let fresh = batches.filter { !known.contains($0.id) && (!$0.shifts.isEmpty || !$0.deletes.isEmpty) }
        if !fresh.isEmpty {
            pending.append(contentsOf: fresh)
            AIBridgePendingStore.save(pending)
        }
        seen.append(contentsOf: batches.map(\.id))
        defaults.set(Array(seen.suffix(300)), forKey: Key.seen)

        let body = try JSONEncoder().encode(["ids": batches.map(\.id)])
        _ = try await request("POST", "/api/ack", body: body)
    }

    /// 只上傳快照（例如按完確認之後），失敗也沒關係，下次打開會再傳。
    func uploadSnapshotQuietly(state: ShiftPayState) {
        guard isConnected else { return }
        Task { try? await uploadSnapshot(state: state) }
    }

    private func uploadSnapshot(state: ShiftPayState) async throws {
        let snap = AIBridgeSnapshot.build(state: state, pending: pending)
        let data = try JSONEncoder().encode(snap)
        _ = try await request("PUT", "/api/snapshot", body: data)
    }

    // MARK: - 待確認批次

    /// 處理完（寫入或不要）就從待確認拿掉。
    func finish(_ batchID: String) {
        pending.removeAll { $0.id == batchID }
        AIBridgePendingStore.save(pending)
    }

    // MARK: - Claude／Muse 連接網址

    struct ConnectorInfo: Decodable { var token: String; var mcpUrl: String; var mcpBase: String }

    /// 產生（或換一組新的）連接網址；舊的立刻失效。網址就是鑰匙，只顯示這一次。
    func makeConnector(_ who: String) async -> Result<ConnectorInfo, AIBridgeMessage> {
        do {
            let data = try await request("POST", "/api/token/\(who)")
            return .success(try JSONDecoder().decode(ConnectorInfo.self, from: data))
        } catch {
            return .failure(AIBridgeMessage(describe(error)))
        }
    }

    /// 停用 Claude 或 Muse（另一個不受影響）。回傳錯誤訊息（nil＝成功）。
    func revokeConnector(_ who: String) async -> String? {
        do {
            _ = try await request("DELETE", "/api/token/\(who)")
            return nil
        } catch {
            return describe(error)
        }
    }

    struct Status: Decodable { var claudeConnected: Bool?; var museConnected: Bool? }

    func status() async -> Status? {
        guard let data = try? await request("GET", "/api/status") else { return nil }
        return try? JSONDecoder().decode(Status.self, from: data)
    }

    // MARK: - HTTP

    struct HTTPError: Error { let status: Int }

    private func request(_ method: String, _ path: String, body: Data? = nil, base: String? = nil, token: String? = nil) async throws -> Data {
        guard let b = base ?? (baseURL.isEmpty ? nil : baseURL),
              let t = token ?? AIBridgeKeychain.read(),
              let url = URL(string: b + path) else { throw HTTPError(status: 0) }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = method
        req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw HTTPError(status: status) }
        return data
    }

    private func describe(_ error: Error) -> String {
        if let h = error as? HTTPError {
            switch h.status {
            case 401: return "token 不對（要貼 setup 頁的 App token，spa_ 開頭）"
            case 404: return "網址不對，或 Worker 還沒部署好"
            case 413: return "資料太多，快照上傳失敗（收件匣照常）"
            case 0: return "網址不對"
            default: return "伺服器錯誤（\(h.status)）"
            }
        }
        if error is URLError { return "連不上（沒有網路或網址錯）" }
        return error.localizedDescription
    }
}

struct AIBridgeMessage: Error { let text: String; init(_ t: String) { text = t } }
