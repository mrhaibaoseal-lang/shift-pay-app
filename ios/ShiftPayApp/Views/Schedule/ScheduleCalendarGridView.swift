import SwiftUI

extension ScheduleTabView {

    func calendarCard(comp: PayrollEngine.MonthComputation) -> some View {
        let firstKey = PayrollEngine.dateKey(year: vm.viewYear, month: vm.viewMonth, day: 1)
        let firstWeekday = PayrollEngine.weekdayIndex(of: firstKey)
        let daysCount = PayrollEngine.daysInMonth(year: vm.viewYear, month: vm.viewMonth)
        let todayKey = ShiftPayViewModel.todayKey()

        let leadingSlots = (0..<firstWeekday).map { "empty-\(vm.viewYear)-\(vm.viewMonth)-\($0)" }
        let dayNumbers = Array(1...daysCount)

        return VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { idx in
                    Text(ShiftPayConstants.weekDays[idx])
                        .font(.sp(.caption, .semibold))
                        .foregroundStyle(idx == 0 ? SP.red : (idx == 6 ? SP.accent : SP.sub))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(leadingSlots, id: \.self) { slotId in
                    Color.clear.frame(height: 56).id(slotId)
                }

                ForEach(dayNumbers, id: \.self) { day in
                    let key = PayrollEngine.dateKey(year: vm.viewYear, month: vm.viewMonth, day: day)
                    let weekday = (firstWeekday + day - 1) % 7
                    dayCell(
                        day: day,
                        weekday: weekday,
                        dateKey: key,
                        shift: vm.state.shifts[key],
                        isToday: key == todayKey,
                        isSelected: key == vm.selectedDateKey
                    )
                }
            }
            .id("\(vm.viewYear)-\(vm.viewMonth)")

            HStack(spacing: 6) {
                Image(systemName: "calendar")
                Text(comp.hasShift ? "本月已排 \(comp.rows.count) 班，預估 \(PayrollEngine.formatMoney(comp.total))" : "本月還沒排班")
                Spacer()
                Text("左右滑動換月")
            }
            .font(.sp(.caption))
            .foregroundStyle(SP.faint)
            .padding(.horizontal, 4)
            .padding(.top, 4)
        }
        .padding(12)
        .background(SP.card, in: RoundedRectangle(cornerRadius: SP.cardRadius, style: .continuous))
        .contentShape(Rectangle())
    }

    private func dayCell(day: Int, weekday: Int, dateKey: String, shift: ShiftRecord?, isToday: Bool, isSelected: Bool) -> some View {
        let dayColor: Color = weekday == 0 ? SP.red : (weekday == 6 ? SP.accent : .white.opacity(0.9))
        return Button {
            vm.handleCalendarDayTap(dateKey: dateKey)
        } label: {
            VStack(spacing: 4) {
                Text("\(day)")
                    .font(.sp(.caption, isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Color.white : dayColor)
                    .frame(width: 24, height: 24)
                    .background(isToday ? SP.accent : Color.clear, in: Circle())

                if let sh = shift {
                    shiftChip(sh)
                } else {
                    Color.clear.frame(height: 20)
                }
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56, alignment: .top)
            .padding(.top, 2)
            .background(
                isSelected ? Color.white.opacity(0.12) : Color.clear,
                in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous)
                    .stroke(isSelected ? SP.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func shiftChip(_ sh: ShiftRecord) -> some View {
        let unpaid = PayrollEngine.isUnpaidLeave(sh)
        return Text(sh.shortLabel)
            .font(.sp(.caption, .bold))
            .foregroundStyle(unpaid ? Color.white.opacity(0.8) : spReadableText(onHex: sh.color))
            .frame(maxWidth: .infinity)
            .frame(height: 20)
            .background(
                Color(hex: sh.color).opacity(unpaid ? 0.35 : 1),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(sh.status == .swap ? SP.cyan : Color.clear, lineWidth: 1.5)
            )
            .overlay(alignment: .topTrailing) {
                if sh.otMin > 0 && !unpaid {
                    Circle().fill(SP.yellow).frame(width: 6, height: 6).offset(x: 2, y: -2)
                }
            }
    }
}
