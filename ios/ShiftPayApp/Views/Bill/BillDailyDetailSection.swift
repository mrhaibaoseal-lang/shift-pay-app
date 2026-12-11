import SwiftUI

extension BillTabView {

    /// 每班明細：一班一列，點下去可以微調。
    func dailyDetailCard(comp: PayrollEngine.MonthComputation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SPSectionHeader(title: "每班明細", symbol: "list.bullet.rectangle", trailing: comp.rows.isEmpty ? nil : "點一列可以微調")

            if comp.rows.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.sp(.hero))
                        .foregroundStyle(SP.faint)
                    Text("本月還沒有班，到「排班」蓋章，或用右上角「匯入」拍班表")
                        .font(.sp(.body))
                        .foregroundStyle(SP.sub)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .spCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(comp.rows.enumerated()), id: \.element.id) { idx, row in
                        if idx > 0 { SPDivider() }
                        detailRow(row)
                    }
                }
                .spCard(padding: 0)
            }
        }
    }

    private func detailRow(_ row: PayrollEngine.DayPayrollRow) -> some View {
        let unpaid = PayrollEngine.isUnpaidLeave(row.shift)
        return Button {
            vm.editingDateKey = row.key
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(hex: row.shift.color))
                    .frame(width: 4, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("\(row.month)/\(row.day) 週\(row.weekdayText)")
                            .font(.sp(.body, .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text(row.shift.name)
                            .font(.sp(.caption, .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color(hex: row.shift.color).opacity(0.25), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .foregroundStyle(.white)
                        if row.shift.status == .swap {
                            Text("代班").font(.sp(.caption, .semibold)).foregroundStyle(SP.cyan)
                        } else if row.shift.status == .leave {
                            Text(row.shift.leaveType.badgeText).font(.sp(.caption, .semibold)).foregroundStyle(SP.red)
                        }
                    }
                    Text(unpaid
                         ? "\(row.shift.start)-\(row.shift.end)，不計薪"
                         : "\(row.shift.start)-\(row.shift.end)，\(PayrollEngine.formatHours(row.normalMin)) 小時\(row.otMin > 0 ? "，加班 \(row.otMin) 分" : "")")
                        .font(.sp(.caption))
                        .monospacedDigit()
                        .foregroundStyle(SP.sub)
                }
                Spacer(minLength: 8)
                Text(PayrollEngine.formatMoneySmart(row.totalDayPay))
                    .font(.sp(.title, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, SP.pad)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func buildStatementPlainText(comp: PayrollEngine.MonthComputation, settings: PayrollSettings) -> String {
        var lines: [String] = [
            "\(settings.myName)｜\(vm.viewYear)年\(vm.viewMonth)月 打工薪資對帳單",
            "時薪：$\(Int(settings.hourlyWage))｜加班倍率：×\(String(format: "%g", settings.otMultiplier))",
            "────────────────────"
        ]
        for r in comp.rows {
            let otStr = r.otMin > 0 ? " + 加班\(r.otMin)m" : ""
            lines.append("\(r.month)/\(r.day)(\(r.weekdayText)) \(r.shift.start)-\(r.shift.end) (\(PayrollEngine.formatHours(r.normalMin))h\(otStr)) = \(PayrollEngine.formatMoneySmart(r.totalDayPay))")
        }
        lines.append("────────────────────")
        lines.append("正常工時：\(PayrollEngine.formatHours(comp.normalMinTotal)) 小時 (\(PayrollEngine.formatMoney(comp.normalPay)))")
        lines.append("累計加班：\(comp.otMinTotal) 分鐘 (\(PayrollEngine.formatMoney(comp.otPay)))")
        lines.append("全勤獎金：\(PayrollEngine.formatMoney(comp.bonus)) (\(comp.bonusOk ? "全勤達成" : "未達成"))")
        lines.append("應領總薪資：\(PayrollEngine.formatMoney(comp.total))")
        return lines.joined(separator: "\n")
    }
}
