import SwiftUI

extension SettingsTabView {

    var liveActivityAndWidgetCard: some View {
        let payload = SharedStore.shared.loadWidgetPayload()

        return VStack(alignment: .leading, spacing: SP.inner) {
            Text("動態島會在上班時間即時顯示這一班賺了多少，桌面小工具顯示本月累積。")
                .font(.sp(.caption))
                .foregroundStyle(SP.sub)

            HStack(spacing: 8) {
                Button {
                    Task {
                        do {
                            try await LiveActivityManager.shared.startOrUpdateShiftLiveActivity(
                                state: vm.state,
                                viewYear: vm.viewYear,
                                viewMonth: vm.viewMonth
                            )
                            HapticsManager.shared.success()
                            vm.showToast("已啟動動態島即時薪資", style: .success)
                        } catch {
                            vm.showToast(error.localizedDescription, style: .warning)
                        }
                    }
                } label: {
                    Label("啟動動態島", systemImage: "sparkles")
                        .font(.sp(.body, .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "#5E5CE6"), in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                        .foregroundStyle(.white)
                }

                Button {
                    Task {
                        await LiveActivityManager.shared.stopAllLiveActivities()
                        vm.showToast("已關閉動態島")
                    }
                } label: {
                    Text("關閉")
                        .font(.sp(.body, .semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                        .foregroundStyle(.white)
                }
            }

            widgetPreviewBox(payload: payload)
        }
        .spCard()
    }

    func widgetPreviewBox(payload: WidgetSyncPayload) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(payload.monthTitle)累積（桌面小工具預覽）")
                    .font(.sp(.caption, .semibold))
                    .foregroundStyle(SP.sub)
                Spacer()
                Text(payload.bonusStatusText.removingEmoji)
                    .font(.sp(.caption, .semibold))
                    .foregroundStyle(payload.bonusOk ? SP.green : SP.red)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(PayrollEngine.formatMoney(payload.totalPay))
                    .font(.sp(.title, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Spacer()
                Text("加班 \(payload.otMinutes) 分")
                    .font(.sp(.caption, .semibold))
                    .foregroundStyle(SP.yellow)
            }
            if let nx = payload.nextShift {
                Text("下一班：\(nx.label) \(nx.time)（\(nx.name)），起床 \(nx.wakeTime)")
                    .font(.sp(.caption))
                    .foregroundStyle(SP.cyan)
            }

            Button {
                SharedStore.shared.saveState(vm.state, viewYear: vm.viewYear, viewMonth: vm.viewMonth)
                SharedStore.shared.reloadAllWidgets()
                HapticsManager.shared.success()
                vm.showToast("已更新桌面小工具", style: .success)
            } label: {
                Label("立即更新小工具", systemImage: "arrow.triangle.2.circlepath")
                    .font(.sp(.body, .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .padding(12)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
    }
}
