import SwiftUI

/// 設定分頁：分組清單卡片（薪資、班別、AI、小工具、備份）。
struct SettingsTabView: View {
    @Bindable var vm: ShiftPayViewModel
    @State var showImportJSONSheet = false
    @State var importJSONText = ""

    var body: some View {
        ScrollView {
            VStack(spacing: SP.gap) {
                group("薪資與全勤", symbol: "dollarsign.circle.fill") { wageAndRulesCard }
                group("班別", symbol: "tag.fill") { stampsCard }
                group("AI 辨識", symbol: "sparkles") { aiEngineConfigCard }
                group("AI 助理連接", symbol: "link") { SettingsAIBridgeCard(vm: vm) }
                group("動態島與小工具", symbol: "platter.filled.top.iphone") { liveActivityAndWidgetCard }
                group("備份", symbol: "externaldrive.fill") { backupAndMigrationCard }
            }
            .padding(.horizontal, SP.pad)
            .padding(.bottom, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTap()
        .sheet(isPresented: $showImportJSONSheet) {
            importBackupJSONModal
        }
    }

    private func group<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SPSectionHeader(title: title, symbol: symbol)
            content()
        }
    }

    // MARK: 薪資
    private var wageAndRulesCard: some View {
        VStack(alignment: .leading, spacing: SP.inner) {
            HStack(spacing: SP.inner) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("基本時薪（元）").font(.sp(.caption)).foregroundStyle(SP.sub)
                    TextField("200", value: $vm.state.settings.hourlyWage, format: .number)
                        .keyboardType(.decimalPad)
                        .submitLabel(.done)
                        .font(.sp(.title, .semibold))
                        .spField()
                        .onChange(of: vm.state.settings.hourlyWage) { _, _ in vm.save() }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("全勤獎金（元）").font(.sp(.caption)).foregroundStyle(SP.sub)
                    TextField("500", value: $vm.state.settings.attendanceBonus, format: .number)
                        .keyboardType(.decimalPad)
                        .submitLabel(.done)
                        .font(.sp(.title, .semibold))
                        .spField()
                        .onChange(of: vm.state.settings.attendanceBonus) { _, _ in vm.save() }
                }
            }

            SPDivider()

            VStack(alignment: .leading, spacing: 8) {
                Text("加班費倍率（目前 ×\(String(format: "%g", vm.state.settings.otMultiplier))）")
                    .font(.sp(.body)).foregroundStyle(.white)
                HStack(spacing: 8) {
                    ForEach([1.0, 1.34, 1.67, 2.0], id: \.self) { mult in
                        let active = abs(vm.state.settings.otMultiplier - mult) < 0.001
                        Button {
                            KeyboardDismissManager.dismiss()
                            vm.state.settings.otMultiplier = mult
                            HapticsManager.shared.lightTap()
                            vm.save()
                        } label: {
                            Text(mult == 1.0 ? "同薪" : "×\(String(format: "%.2f", mult))")
                                .font(.sp(.body, .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(active ? SP.accent : SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                                .foregroundStyle(.white)
                        }
                    }
                }
                HStack(spacing: 8) {
                    Text("自訂 ×").font(.sp(.body)).foregroundStyle(SP.sub)
                    TextField("1.34", value: $vm.state.settings.otMultiplier, format: .number)
                        .keyboardType(.decimalPad)
                        .submitLabel(.done)
                        .font(.sp(.body, .semibold, mono: true))
                        .frame(width: 88)
                        .spField()
                        .onChange(of: vm.state.settings.otMultiplier) { _, _ in vm.save() }
                    Spacer()
                }
            }

            SPDivider()

            VStack(alignment: .leading, spacing: 8) {
                Text("小數點進位").font(.sp(.body)).foregroundStyle(.white)
                Picker("進位模式", selection: $vm.state.settings.roundingMode) {
                    ForEach(RoundingMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: vm.state.settings.roundingMode) { _, _ in vm.save() }

                Text(vm.state.settings.roundingMode.hint)
                    .font(.sp(.caption))
                    .foregroundStyle(SP.sub)
            }
        }
        .spCard()
    }

    // MARK: 班別
    private var stampsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(vm.state.stamps.enumerated()), id: \.element.id) { idx, st in
                if idx > 0 { SPDivider() }
                HStack(spacing: SP.inner) {
                    Circle().fill(Color(hex: st.color)).frame(width: 12, height: 12)
                    Text(st.name).font(.sp(.body)).foregroundStyle(.white)
                    Spacer()
                    Text("\(st.start)–\(st.end)\(st.breakMin > 0 ? "，休 \(PayrollEngine.formatBreakLabel(st.breakMin))" : "")")
                        .font(.sp(.caption))
                        .monospacedDigit()
                        .foregroundStyle(SP.sub)
                }
                .padding(.horizontal, SP.pad)
                .padding(.vertical, 12)
            }
            SPDivider()
            Button {
                HapticsManager.shared.lightTap()
                vm.showStampManager = true
            } label: {
                HStack {
                    Label("管理班別", systemImage: "slider.horizontal.3")
                        .font(.sp(.body, .semibold))
                        .foregroundStyle(SP.accent)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.sp(.caption, .semibold))
                        .foregroundStyle(SP.faint)
                }
                .padding(.horizontal, SP.pad)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .spCard(padding: 0)
    }
}
