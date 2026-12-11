import SwiftUI

extension ScheduleTabView {

    /// 選到日期才出現的當日資訊列（草稿沒有這塊，照草稿的卡片樣式做成精簡一條）。
    /// 第一行：日期＋標籤＋編輯；第二行：班別與時間、工時、當日薪水；第三行：清除這天、連續蓋章。
    func selectedDayBar(comp: PayrollEngine.MonthComputation) -> some View {
        let key = vm.selectedDateKey
        let shift = vm.state.shifts[key]
        let row = comp.rows.first { $0.key == key }
        let isToday = key == ShiftPayViewModel.todayKey()

        return VStack(alignment: .leading, spacing: AD.s(4)) {
            HStack(alignment: .firstTextBaseline, spacing: AD.s(4)) {
                Text(dayTitle(key))
                    .font(AD.font(AD.secondarySize, .semibold))
                    .foregroundStyle(.white)
                if isToday { tag("今天", AD.accent) }
                if vm.isHoliday(dateKey: key) { tag("假日", AD.danger) }
                if let sh = shift, sh.status == .swap { tag("代班", SP.cyan) }
                if let sh = shift, sh.status == .leave { tag(sh.leaveType.badgeText, AD.danger) }
                Spacer()
                Button {
                    HapticsManager.shared.lightTap()
                    vm.editingDateKey = key
                } label: {
                    Text("編輯")
                        .font(AD.font(AD.mutedSize, .medium))
                        .foregroundStyle(AD.accent)
                }
                .buttonStyle(.plain)
            }

            Text(infoLine(shift: shift, row: row))
                .font(AD.font(AD.mutedSize))
                .monospacedDigit()
                .foregroundStyle(AD.textMuted)
                .lineLimit(2)

            HStack(spacing: AD.chipGap) {
                eraserChip(dateKey: key, hasShift: shift != nil)
                continuousChip
                Spacer(minLength: 0)
            }
            .padding(.top, AD.s(2))
        }
        .adCard()
    }

    private func dayTitle(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return key }
        let wd = ShiftPayConstants.weekDays[PayrollEngine.weekdayIndex(of: key)]
        return "\(parts[1]) 月 \(parts[2]) 日 週\(wd)"
    }

    private func infoLine(shift: ShiftRecord?, row: PayrollEngine.DayPayrollRow?) -> String {
        guard let sh = shift else { return "沒有班，點上面的早／晚／整蓋章" }
        var parts = ["\(sh.name) \(sh.start)–\(sh.end)"]
        if PayrollEngine.isUnpaidLeave(sh) {
            parts.append("請假不計薪")
        } else if let row {
            parts.append("\(PayrollEngine.formatHours(row.normalMin)) 小時")
            if row.otMin > 0 { parts.append("加班 \(row.otMin) 分") }
            parts.append(PayrollEngine.formatMoneySmart(row.totalDayPay))
        }
        if !sh.note.isEmpty { parts.append(sh.note) }
        return parts.joined(separator: " · ")
    }

    private func tag(_ text: String, _ tint: Color) -> some View {
        Text(text)
            .font(AD.font(AD.mutedSize, .medium))
            .foregroundStyle(tint)
    }

    /// 跟早／晚／整同款的小膠囊
    private func smallChip(_ title: String, symbol: String, tint: Color, filled: Bool) -> some View {
        HStack(spacing: AD.chipGap) {
            Image(systemName: symbol).font(AD.font(AD.mutedSize - 2, .semibold))
            Text(title).font(AD.font(AD.mutedSize))
        }
        .foregroundStyle(filled ? Color.white : tint)
        .padding(.vertical, AD.chipPadV)
        .padding(.horizontal, AD.chipPadH)
        .background(filled ? tint : Color.white.opacity(0.08), in: Capsule())
    }

    private func eraserChip(dateKey: String, hasShift: Bool) -> some View {
        let armed = vm.activeStampId == "clear"
        return Button {
            HapticsManager.shared.lightTap()
            if vm.continuousStamp {
                withAnimation(.spring(response: 0.25)) {
                    vm.activeStampId = armed ? nil : "clear"
                }
            } else {
                vm.applyStamp(dateKey: dateKey, stampId: "clear")
            }
        } label: {
            smallChip(vm.continuousStamp ? "橡皮擦" : "清除這天", symbol: "eraser.fill", tint: AD.danger, filled: armed)
        }
        .buttonStyle(.plain)
        .opacity((hasShift || vm.continuousStamp) ? 1 : 0.4)
        .disabled(!hasShift && !vm.continuousStamp)
    }

    private var continuousChip: some View {
        Button {
            HapticsManager.shared.lightTap()
            withAnimation(.spring(response: 0.25)) {
                vm.continuousStamp.toggle()
                if !vm.continuousStamp { vm.activeStampId = nil }
            }
        } label: {
            smallChip("連續蓋章", symbol: vm.continuousStamp ? "checkmark.circle.fill" : "circle", tint: AD.accent, filled: vm.continuousStamp)
        }
        .buttonStyle(.plain)
    }
}
