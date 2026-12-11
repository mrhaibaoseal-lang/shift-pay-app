import SwiftUI

extension MainRootView {

    /// 連續蓋章時浮在下方的提示條（草稿沒畫；照草稿的膠囊、字級、配色做）。
    @ViewBuilder
    var stampModeFloatingBar: some View {
        let isClear = (vm.activeStampId == "clear")
        let quick = QuickShift.from(armedId: vm.activeStampId)
        let stamp = vm.state.stamps.first { $0.id == vm.activeStampId }
        let tint: Color = isClear ? AD.danger : (quick?.draftColor ?? Color(hex: stamp?.color ?? "#0A84FF"))
        let message: String = {
            if isClear { return "橡皮擦：點日期清除" }
            if let quick { return "連續蓋「\(quick.label)」：點日期" }
            return "蓋「\(stamp?.name ?? "")」：點日期"
        }()

        HStack(spacing: AD.chipGap) {
            if isClear {
                Image(systemName: "eraser.fill")
                    .font(AD.font(AD.mutedSize - 2, .semibold))
                    .foregroundStyle(tint)
            } else {
                Circle().fill(tint).frame(width: AD.dot, height: AD.dot)
            }
            Text(message)
                .font(AD.font(AD.mutedSize))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Button {
                withAnimation(.spring(response: 0.25)) {
                    vm.activeStampId = nil
                    vm.continuousStamp = false
                }
            } label: {
                Text("完成")
                    .font(AD.font(AD.mutedSize))
                    .foregroundStyle(.white)
                    .padding(.vertical, AD.chipPadV)
                    .padding(.horizontal, AD.chipPadH)
                    .background(AD.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, AD.chipPadH)
        .padding(.trailing, AD.chipPadV)
        .padding(.vertical, AD.chipPadV)
        .background(AD.surface1, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
    }

    var liquidGlassTabBar: some View {
        HStack(spacing: 0) {
            tabBarItem(tab: .schedule, icon: "calendar", title: "排班")
            tabBarItem(tab: .bill, icon: "doc.text.fill", title: "帳單")
            tabBarItem(tab: .tools, icon: "alarm.fill", title: "鬧鐘")
            tabBarItem(tab: .settings, icon: "gearshape.fill", title: "設定")
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider().background(.white.opacity(0.12))
        }
    }

    private func tabBarItem(tab: ShiftPayViewModel.AppTab, icon: String, title: String) -> some View {
        let selected = (vm.activeTab == tab)
        return Button {
            KeyboardDismissManager.dismiss()
            HapticsManager.shared.lightTap()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                vm.activeTab = tab
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.sp(.title, selected ? .semibold : .regular))
                Text(title)
                    .font(.sp(.caption, .semibold))
            }
            .foregroundStyle(selected ? SP.accent : .white.opacity(0.42))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }

    func toastOverlay(text: String, style: ShiftPayViewModel.ToastStyle) -> some View {
        let borderColor: Color = {
            switch style {
            case .normal: return .white.opacity(0.18)
            case .success: return Color.green.opacity(0.5)
            case .warning: return Color.orange.opacity(0.5)
            case .error: return Color.red.opacity(0.5)
            }
        }()
        return Text(text)
            .font(.sp(.body, .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(hex: "#2C2C2E").opacity(0.95), in: Capsule())
            .overlay(Capsule().stroke(borderColor, lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }
}

struct TabContentContainer: View {
    @Bindable var vm: ShiftPayViewModel

    var body: some View {
        Group {
            switch vm.activeTab {
            case .schedule:
                ScheduleTabView(vm: vm)
            case .bill:
                BillTabView(vm: vm)
            case .tools:
                WakeTabView(vm: vm)
            case .settings:
                SettingsTabView(vm: vm)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
