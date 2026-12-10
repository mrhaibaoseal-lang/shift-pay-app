import SwiftUI
import UIKit

/// 設定 → AI 助理連接（Claude／Muse）：連到 shiftpay-bridge Worker，產生給 Claude 和 Muse 的連接網址。
struct SettingsAIBridgeCard: View {
    @Bindable var vm: ShiftPayViewModel
    private var bridge: AIBridgeSync { AIBridgeSync.shared }

    @State private var url = ""
    @State private var token = ""
    @State private var working = false
    @State private var message: String?
    @State private var claudeOn: Bool?
    @State private var museOn: Bool?
    @State private var shown: (who: String, info: AIBridgeSync.ConnectorInfo)?
    @State private var confirmRevoke: String?
    @State private var confirmDisconnect = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("AI 助理連接（Claude／Muse）", systemImage: "link.badge.plus")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)

            Text("把班表（文字或照片）傳給 Claude 或 Muse，它整理好給你看過，再送到這裡。送來的班表會出現在「AI 送來的班表」，你勾選、按確認後才寫入，鬧鐘照舊自動排。")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))

            if bridge.isConnected {
                connectedContent
            } else {
                connectContent
            }
        }
        .padding(16)
        .background(Color(hex: "#1C1C1E"), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        }
        .confirmationDialog(
            "停用\(confirmRevoke == "claude" ? " Claude" : " Muse")？",
            isPresented: Binding(get: { confirmRevoke != nil }, set: { if !$0 { confirmRevoke = nil } }),
            titleVisibility: .visible
        ) {
            Button("停用", role: .destructive) { if let w = confirmRevoke { revoke(w) } }
        } message: {
            Text("連接網址會立刻失效，另一個不受影響。")
        }
        .confirmationDialog("中斷連接？", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("中斷連接", role: .destructive) {
                bridge.disconnect()
                claudeOn = nil
                museOn = nil
                shown = nil
            }
        } message: {
            Text("App 會忘記 token，不再收 AI 送來的班表；還沒確認的也會丟掉。已經寫進班表的不會動。")
        }
        .task(id: bridge.isConnected) {
            await refreshStatus()
        }
    }

    // MARK: - 還沒連接

    private var connectContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            field("Worker 網址（https://shiftpay-bridge…workers.dev）", text: $url, secure: false)
            field("App token（spa_ 開頭）", text: $token, secure: true)
            Button {
                working = true
                Task {
                    let err = await bridge.connect(url: url, token: token, state: vm.state)
                    working = false
                    if let err { message = err } else { token = ""; message = "連接成功 ✅ 接著產生 Claude／Muse 的連接網址。" }
                }
            } label: {
                HStack {
                    Text(working ? "連接中…" : "連接")
                    if working { Spacer(); ProgressView().tint(.black) }
                }
                .font(.system(size: 14, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Color(hex: "#30D158"), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.black)
            }
            .disabled(working || url.isEmpty || token.isEmpty)
            Text("網址和 App token 在 Worker 的 /setup 頁（第一次部署後打開一次）。token 只存在這支手機的 Keychain。")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    // MARK: - 已連接

    private var connectedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("已連接 \(bridge.baseURL.replacingOccurrences(of: "https://", with: ""))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Spacer()
                Button(bridge.syncing ? "同步中…" : "立即同步") {
                    Task { await bridge.sync(state: vm.state, force: true) }
                }
                .font(.system(size: 12, weight: .bold))
                .disabled(bridge.syncing)
            }
            if let last = bridge.lastSync {
                Text("上次同步：\(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
            }
            if let e = bridge.lastError {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundStyle(.orange)
            }

            connectorRow(who: "claude", name: "Claude", on: claudeOn)
            connectorRow(who: "muse", name: "Muse", on: museOn)

            if let shown {
                shownConnector(shown.who, shown.info)
            }

            Button("中斷連接", role: .destructive) { confirmDisconnect = true }
                .font(.system(size: 12, weight: .bold))
        }
    }

    private func connectorRow(who: String, name: String, on: Bool?) -> some View {
        HStack(spacing: 8) {
            Circle().fill(on == true ? Color(hex: "#30D158") : .white.opacity(0.25)).frame(width: 8, height: 8)
            Text("\(name)\(on == true ? "：已啟用" : "：未啟用")")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Spacer()
            Button(on == true ? "換新網址" : "產生連接網址") { make(who) }
                .font(.system(size: 12, weight: .bold))
                .disabled(working)
            if on == true {
                Button("停用") { confirmRevoke = who }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: "#FF453A"))
                    .disabled(working)
            }
        }
        .padding(10)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private func shownConnector(_ who: String, _ info: AIBridgeSync.ConnectorInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(who == "claude" ? "Claude 連接網址" : "Muse 連接網址")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
            Text(info.mcpUrl)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .textSelection(.enabled)
                .lineLimit(3)
            Button("複製網址") {
                UIPasteboard.general.string = info.mcpUrl
                message = who == "claude"
                    ? "已複製。到 Claude 的「設定 → 連接器 → 新增自訂連接器」，名稱填「打工薪水帳」，網址貼上，驗證留空。"
                    : "已複製。到 Muse 的「設定 → Connectors → Add custom connector」，網址貼上，驗證選 None。"
            }
            .font(.system(size: 12, weight: .bold))
            if who == "muse" {
                Text("Muse 也可以改用：網址 \(info.mcpBase)，驗證選 Bearer token，再貼下面這組 token。")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                Button("複製 Muse token") {
                    UIPasteboard.general.string = info.token
                    message = "已複製 token。"
                }
                .font(.system(size: 12, weight: .bold))
            }
            Text("這個網址就是鑰匙，只顯示這一次。不要貼到別的地方或傳給別人；外流了就按「換新網址」。")
                .font(.system(size: 10)).foregroundStyle(.orange)
        }
        .padding(10)
        .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    private func field(_ placeholder: String, text: Binding<String>, secure: Bool) -> some View {
        Group {
            if secure { SecureField(placeholder, text: text) } else { TextField(placeholder, text: text).keyboardType(.URL) }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.done)
        .font(.system(size: 13))
        .padding(10)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - 動作

    private func refreshStatus() async {
        guard bridge.isConnected else { claudeOn = nil; museOn = nil; return }
        if let s = await bridge.status() {
            claudeOn = s.claudeConnected ?? false
            museOn = s.museConnected ?? false
        }
    }

    private func make(_ who: String) {
        working = true
        Task {
            switch await bridge.makeConnector(who) {
            case .success(let info):
                shown = (who, info)
                if who == "claude" { claudeOn = true } else { museOn = true }
            case .failure(let e):
                message = e.text
            }
            working = false
        }
    }

    private func revoke(_ who: String) {
        working = true
        Task {
            if let err = await bridge.revokeConnector(who) {
                message = err
            } else {
                if who == "claude" { claudeOn = false } else { museOn = false }
                if shown?.who == who { shown = nil }
                message = "已停用"
            }
            working = false
        }
    }
}
