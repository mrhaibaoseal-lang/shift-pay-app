import SwiftUI

extension ScheduleTabView {

    /// 選到那天的班別卡片：看班別、蓋早／晚／整、清除、進階編輯。
    func selectedDayCard(comp: PayrollEngine.MonthComputation) -> some View {
        let key = vm.selectedDateKey
        let shift = vm.state.shifts[key]
        let row = comp.rows.first { $0.key == key }
        let isToday = key == ShiftPayViewModel.todayKey()

        return VStack(alignment: .leading, spacing: SP.inner) {
            // 標題列
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(dayTitle(key))
                    .font(.sp(.title, .semibold))
                    .foregroundStyle(.white)
                if isToday { dayTag("今天", tint: SP.accent) }
                if vm.isHoliday(dateKey: key) { dayTag("假日", tint: SP.red) }
                Spacer()
                Button {
                    HapticsManager.shared.lightTap()
                    vm.editingDateKey = key
                } label: {
                    Label("編輯", systemImage: "slider.horizontal.3")
                        .font(.sp(.body, .semibold))
                        .foregroundStyle(SP.accent)
                }
            }

            // 班別資訊
            if let sh = shift {
                shiftInfoBlock(sh: sh, row: row)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.sp(.title))
                    Text("這天還沒排班，點下面的早／晚／整蓋章")
                        .font(.sp(.body))
                }
                .foregroundStyle(SP.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(SP.pad)
                .background(SP.field.opacity(0.6), in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
            }

            // 早／晚／整
            HStack(spacing: 8) {
                ForEach(QuickShift.allCases) { kind in
                    quickButton(kind: kind, dateKey: key)
                }
            }

            // 清除、連續蓋章
            HStack {
                eraserButton(dateKey: key, hasShift: shift != nil)
                Spacer()
                continuousToggle
            }
        }
        .spCard()
    }

    private func dayTitle(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return key }
        let wd = ShiftPayConstants.weekDays[PayrollEngine.weekdayIndex(of: key)]
        return "\(parts[1]) 月 \(parts[2]) 日 週\(wd)"
    }

    private func dayTag(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.sp(.caption, .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(tint.opacity(0.18), in: Capsule())
    }

    private func shiftInfoBlock(sh: ShiftRecord, row: PayrollEngine.DayPayrollRow?) -> some View {
        let unpaid = PayrollEngine.isUnpaidLeave(sh)
        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(hex: sh.color))
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(sh.name)
                        .font(.sp(.title, .semibold))
                        .foregroundStyle(.white)
                    if sh.status == .swap {
                        dayTag("代班", tint: SP.cyan)
                    } else if sh.status == .leave {
                        dayTag(sh.leaveType.badgeText, tint: SP.red)
                    }
                }
                Text("\(sh.start) – \(sh.end)")
                    .font(.sp(.body))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))

                if unpaid {
                    Text("請假，當日不計薪")
                        .font(.sp(.caption))
                        .foregroundStyle(SP.sub)
                } else if let row {
                    let ot = row.otMin > 0 ? "，加班 \(row.otMin) 分" : ""
                    Text("工時 \(PayrollEngine.formatHours(row.normalMin)) 小時\(ot)，\(PayrollEngine.formatMoneySmart(row.totalDayPay))")
                        .font(.sp(.caption))
                        .monospacedDigit()
                        .foregroundStyle(SP.sub)
                }
                if !sh.note.isEmpty {
                    Text(sh.note)
                        .font(.sp(.caption))
                        .foregroundStyle(SP.faint)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SP.field.opacity(0.6), in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
    }

    private func quickButton(kind: QuickShift, dateKey: String) -> some View {
        let stamp = vm.quickStamp(kind, dateKey: dateKey)
        let armed = vm.activeStampId == kind.armedId
        let current = !vm.continuousStamp && vm.currentQuickKind(dateKey: dateKey) == kind
        let on = armed || current
        let tint = Color(hex: stamp?.color ?? "#0A84FF")

        return Button {
            HapticsManager.shared.lightTap()
            if vm.continuousStamp {
                withAnimation(.spring(response: 0.25)) {
                    vm.activeStampId = armed ? nil : kind.armedId
                }
            } else {
                vm.applyQuick(kind, dateKey: dateKey)
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: kind.symbol)
                    .font(.sp(.title))
                    .foregroundStyle(tint)
                Text(kind.label)
                    .font(.sp(.title, .semibold))
                    .foregroundStyle(.white)
                Text(stamp.map { "\($0.start)–\($0.end)" } ?? "未設定")
                    .font(.sp(.caption))
                    .monospacedDigit()
                    .foregroundStyle(SP.sub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(on ? tint.opacity(0.25) : SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous)
                    .stroke(on ? tint : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func eraserButton(dateKey: String, hasShift: Bool) -> some View {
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
            Label(vm.continuousStamp ? "橡皮擦" : "清除這天", systemImage: "eraser.fill")
                .font(.sp(.body, .semibold))
                .foregroundStyle(armed ? Color.white : SP.red)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(armed ? SP.red : SP.red.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
        .opacity((hasShift || vm.continuousStamp) ? 1 : 0.4)
        .disabled(!hasShift && !vm.continuousStamp)
    }

    private var continuousToggle: some View {
        Button {
            HapticsManager.shared.lightTap()
            withAnimation(.spring(response: 0.25)) {
                vm.continuousStamp.toggle()
                if !vm.continuousStamp { vm.activeStampId = nil }
            }
        } label: {
            Label("連續蓋章", systemImage: vm.continuousStamp ? "checkmark.circle.fill" : "circle")
                .font(.sp(.body, .semibold))
                .foregroundStyle(vm.continuousStamp ? SP.accent : SP.sub)
        }
        .buttonStyle(.plain)
    }
}
