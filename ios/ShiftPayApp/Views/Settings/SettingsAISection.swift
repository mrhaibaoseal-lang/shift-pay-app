import SwiftUI

extension SettingsTabView {

    var aiEngineConfigCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("班表上的我的姓名（AI 將鎖定此姓名列）").font(.sp(.caption)).foregroundStyle(.white.opacity(0.55))
                TextField("王凱弘", text: $vm.state.settings.myName)
                    .submitLabel(.done)
                    .padding(10)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                    .onChange(of: vm.state.settings.myName) { _, _ in vm.save() }
            }

            ForEach(AIProviderTier.allCases) { tier in
                let selected = (vm.state.settings.aiProvider == tier)
                Button {
                    KeyboardDismissManager.dismiss()
                    vm.state.settings.aiProvider = tier
                    HapticsManager.shared.lightTap()
                    vm.save()
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? Color(hex: "#0A84FF") : .white.opacity(0.35))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tier.title).font(.sp(.body, .bold)).foregroundStyle(.white)
                            Text(tier.subtitle).font(.sp(.caption)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.leading)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(selected ? Color.blue.opacity(0.15) : .white.opacity(0.04), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Gemini API Key（選填，儲存在本機 Keychain）").font(.sp(.caption)).foregroundStyle(.white.opacity(0.55))
                SecureField("貼上 Google AI Studio API Key", text: $vm.state.settings.apiKey)
                    .submitLabel(.done)
                    .padding(10)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                    .onChange(of: vm.state.settings.apiKey) { _, _ in vm.save() }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("AI 模型名稱（預設 gemini-3.8-flash，可隨時自訂）").font(.sp(.caption)).foregroundStyle(.white.opacity(0.55))
                TextField("gemini-3.8-flash", text: $vm.state.settings.aiModel)
                    .submitLabel(.done)
                    .font(.sp(.body, .regular, mono: true))
                    .padding(10)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                    .onChange(of: vm.state.settings.aiModel) { _, _ in vm.save() }

                HStack(spacing: 6) {
                    ForEach(["gemini-3.8-flash", "gemini-3.8-flash-preview", "claude-sonnet-4-6"], id: \.self) { preset in
                        Button {
                            KeyboardDismissManager.dismiss()
                            vm.state.settings.aiModel = preset
                            if preset.contains("claude") {
                                vm.state.settings.aiProvider = .claude
                            } else if vm.state.settings.aiProvider == .claude {
                                vm.state.settings.aiProvider = .hybridDynamic
                            }
                            vm.save()
                        } label: {
                            Text(preset)
                                .font(.sp(.caption, .semibold, mono: true))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("店家手寫代號對照（ShiftRuleLookupTool 規則）").font(.sp(.caption)).foregroundStyle(.white.opacity(0.55))
                TextField("例如：A=09:00-17:00、晚=18:00-22:00", text: $vm.state.settings.codeHints)
                    .submitLabel(.done)
                    .padding(10)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: SP.innerRadius))
                    .onChange(of: vm.state.settings.codeHints) { _, _ in vm.save() }
            }
        }
        .spCard()
    }
}
