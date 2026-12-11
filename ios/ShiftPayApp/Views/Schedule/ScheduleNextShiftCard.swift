import SwiftUI

/// 「下一個班」卡片：沒選日期時放在月曆下面。草稿：docs/design/shiftpay-next-shift.png（300px 寬，尺寸同樣 ×AD.k）。
extension ScheduleTabView {

    struct NextShiftInfo {
        let key: String
        let shift: ShiftRecord
        let daysAhead: Int
    }

    /// 下一個班：今天的班還沒結束就算今天那班，否則找之後最近的一班；請假（不計薪）跳過。
    /// 跟看的是哪個月無關，永遠從今天往後找。
    func findNextShift(now: Date = Date()) -> NextShiftInfo? {
        let cal = Calendar(identifier: .gregorian)
        let todayKey = ShiftPayViewModel.todayKey()
        let nowMin = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let keys = vm.state.shifts.keys.filter { $0 >= todayKey && PayrollEngine.isValidDateKey($0) }.sorted()
        for key in keys {
            guard let sh = vm.state.shifts[key], !PayrollEngine.isUnpaidLeave(sh) else { continue }
            if key == todayKey {
                let start = PayrollEngine.parseMinutes(sh.start)
                let end = PayrollEngine.parseMinutes(sh.end)
                // 同一天內結束的班，已經下班就不算；跨夜班當天都還算
                if end > start && end <= nowMin { continue }
            }
            return NextShiftInfo(key: key, shift: sh, daysAhead: daysBetween(todayKey, key))
        }
        return nil
    }

    private func daysBetween(_ a: String, _ b: String) -> Int {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let da = f.date(from: a), let db = f.date(from: b) else { return 0 }
        return Calendar(identifier: .gregorian).dateComponents([.day], from: da, to: db).day ?? 0
    }

    var nextShiftCard: some View {
        let next = findNextShift()
        return Button {
            guard let next else { return }
            HapticsManager.shared.lightTap()
            // 點卡片＝選取那一天（看別的月份時先跳到那個月）
            let parts = next.key.split(separator: "-").compactMap { Int($0) }
            if parts.count == 3, (parts[0], parts[1]) != (vm.viewYear, vm.viewMonth) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    vm.viewYear = parts[0]
                    vm.viewMonth = parts[1]
                }
            }
            vm.handleCalendarDayTap(dateKey: next.key)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("下一個班")
                        .foregroundStyle(AD.textMuted)
                    Spacer()
                    if let next {
                        Text(relativeLabel(next.daysAhead))
                            .foregroundStyle(AD.warning)
                    }
                }
                .font(AD.font(AD.mutedSize))

                HStack(spacing: AD.s(8)) {
                    if let next {
                        Circle().fill(lineColor(next.shift)).frame(width: AD.s(8), height: AD.s(8))
                        Text(titleLine(next))
                            .font(AD.font(AD.s(16), .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else {
                        Text("接下來還沒排班")
                            .font(AD.font(AD.s(16), .bold))
                            .foregroundStyle(AD.textMuted)
                    }
                }
                .padding(.top, AD.s(4))

                // 沒有班時也留這一行，卡片高度不變
                Text(next.map(detailLine) ?? " ")
                    .font(AD.font(AD.secondarySize))
                    .monospacedDigit()
                    .foregroundStyle(AD.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, AD.s(2))
            }
            .padding(.vertical, AD.s(10))
            .padding(.horizontal, AD.s(12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AD.surface1, in: RoundedRectangle(cornerRadius: AD.cardRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        // 沒有班時點了沒反應（不用 .disabled，免得整張卡被系統調淡）
        .buttonStyle(.plain)
    }

    private func relativeLabel(_ days: Int) -> String {
        switch days {
        case 0: return "今天"
        case 1: return "明天"
        default: return "\(days) 天後"
        }
    }

    /// 「12/12 週六 · 整天」：班別名字最後的「班」字拿掉（整天班→整天）
    private func titleLine(_ n: NextShiftInfo) -> String {
        let parts = n.key.split(separator: "-").compactMap { Int($0) }
        let wd = ShiftPayConstants.weekDays[PayrollEngine.weekdayIndex(of: n.key)]
        var name = n.shift.name
        if name.hasSuffix("班") && name.count > 1 { name.removeLast() }
        let md = parts.count == 3 ? "\(parts[1])/\(parts[2])" : n.key
        return "\(md) 週\(wd) · \(name)"
    }

    /// 「10:30–21:00 · 休 2 小時 · 8.5 小時 · $1,751」：工時、金額用 App 原本的每日計算；沒休息就省略
    private func detailLine(_ n: NextShiftInfo) -> String {
        var parts = ["\(n.shift.start)–\(n.shift.end)"]
        if n.shift.breakMin > 0 {
            parts.append("休 \(PayrollEngine.formatHours(n.shift.breakMin)) 小時")
        }
        let ym = n.key.split(separator: "-").compactMap { Int($0) }
        if ym.count == 3,
           let row = PayrollEngine.computeMonth(state: vm.state, year: ym[0], month: ym[1]).rows.first(where: { $0.key == n.key }) {
            parts.append("\(PayrollEngine.formatHours(row.normalMin)) 小時")
            parts.append(PayrollEngine.formatMoneySmart(row.totalDayPay))
        }
        return parts.joined(separator: " · ")
    }
}
