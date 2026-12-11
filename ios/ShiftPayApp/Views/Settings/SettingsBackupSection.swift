import SwiftUI

extension SettingsTabView {

    var backupAndMigrationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("備份是一份 JSON，跟網頁版（shiftpay.v1）互通。把網頁版的備份複製起來，按「匯入備份」就能搬過來。API 金鑰不會放進備份。")
                .font(.sp(.caption))
                .foregroundStyle(.white.opacity(0.5))

            HStack(spacing: 8) {
                Button {
                    let json = SharedStore.shared.exportWebCompatibleJSON(state: vm.state)
                    UIPasteboard.general.string = json
                    HapticsManager.shared.success()
                    vm.showToast("已複製完整備份 JSON 至剪貼簿！", style: .success)
                } label: {
                    Label("匯出備份至剪貼簿", systemImage: "doc.on.doc.fill")
                        .font(.sp(.body, .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "#0A84FF"), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                        .foregroundStyle(.white)
                }

                Button {
                    importJSONText = UIPasteboard.general.string ?? ""
                    showImportJSONSheet = true
                } label: {
                    Label("匯入 Web/JSON 備份", systemImage: "square.and.arrow.down")
                        .font(.sp(.body, .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                        .foregroundStyle(.white)
                }
            }
        }
        .spCard()
    }

    var importBackupJSONModal: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("請貼上從 Web 版或原生版匯出的 JSON 備份內容：")
                    .font(.sp(.body))
                    .foregroundStyle(.white.opacity(0.7))
                TextEditor(text: $importJSONText)
                    .font(.sp(.caption, .regular, mono: true))
                    .padding(8)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                Button {
                    do {
                        var imported = try SharedStore.shared.importFromJSONString(importJSONText)
                        // 備份不含 API 金鑰：沒帶金鑰的備份就沿用這支手機現在的金鑰
                        if imported.settings.apiKey.isEmpty { imported.settings.apiKey = vm.state.settings.apiKey }
                        if imported.settings.claudeApiKey.isEmpty { imported.settings.claudeApiKey = vm.state.settings.claudeApiKey }
                        vm.state = imported
                        vm.save()
                        HapticsManager.shared.success()
                        vm.showToast("備份匯入成功！共載入 \(imported.shifts.count) 筆班表", style: .success)
                        showImportJSONSheet = false
                    } catch {
                        vm.showToast("匯入失敗：\(error.localizedDescription)", style: .error)
                    }
                } label: {
                    Text("確認還原備份")
                        .font(.sp(.body, .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(hex: "#30D158"), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                        .foregroundStyle(.black)
                }
            }
            .padding(16)
            .background(
                Color(hex: "#1C1C1E")
                    .ignoresSafeArea()
                    .onTapGesture { KeyboardDismissManager.dismiss() }
            )
            .navigationTitle("匯入 JSON 備份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("關閉") {
                        KeyboardDismissManager.dismiss()
                        showImportJSONSheet = false
                    }
                }
            }
            .dismissKeyboardOnTap()
        }
    }
}
