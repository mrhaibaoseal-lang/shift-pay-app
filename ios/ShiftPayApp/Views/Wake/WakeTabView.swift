import SwiftUI

/// 鬧鐘分頁：打工薪水帳自己不響鈴，只負責算出每個班要幾點起床。
/// （之後會加「送到起床 App」的按鈕，起床那邊支援後再做。）
struct WakeTabView: View {
    @Bindable var vm: ShiftPayViewModel

    private struct WakeItem: Identifiable {
        let id: String
        let dayLabel: String
        let dateText: String
        let shift: ShiftRecord
        let wake: String
        let isToday: Bool
    }

    var body: some View {
        let lead = max(5, vm.state.settings.reminders.wakeLeadMin)
        let items = wakeItems(lead: lead)

        ScrollView {
            VStack(spacing: SP.gap) {
                heroCard(next: items.first, lead: lead)
                settingsCard
                listCard(items: items)
            }
            .padding(.horizontal, SP.pad)
            .padding(.bottom, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .dismissKeyboardOnTap()
    }

    // MARK: 資料：接下來的班，各自幾點起床
    private func wakeItems(lead: Int, limit: Int = 14, horizonDays: Int = 45) -> [WakeItem] {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)
        let nowMinutes = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        var result: [WakeItem] = []

        for offset in 0..<horizonDays {
            guard let dt = cal.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            let m = cal.component(.month, from: dt)
            let d = cal.component(.day, from: dt)
            let key = PayrollEngine.dateKey(year: cal.component(.year, from: dt), month: m, day: d)
            guard let sh = vm.state.shifts[key], !PayrollEngine.isUnpaidLeave(sh) else { continue }
            // 今天已經下班的班不用再列
            if offset == 0,
               PayrollEngine.parseMinutes(sh.end) <= nowMinutes,
               PayrollEngine.parseMinutes(sh.end) > PayrollEngine.parseMinutes(sh.start) { continue }

            let wd = ShiftPayConstants.weekDays[cal.component(.weekday, from: dt) - 1]
            let dayLabel = offset == 0 ? "今天" : (offset == 1 ? "明天" : "週\(wd)")
            result.append(WakeItem(
                id: key,
                dayLabel: dayLabel,
                dateText: "\(m)/\(d)",
                shift: sh,
                wake: PayrollEngine.calculateWakeTime(shiftStart: sh.start, leadMinutes: lead),
                isToday: offset == 0
            ))
            if result.count >= limit { break }
        }
        return result
    }

    // MARK: 下一班起床
    private func heroCard(next: WakeItem?, lead: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "alarm.fill")
                Text(next.map { "下一班（\($0.dayLabel) \($0.dateText)）要起床" } ?? "下一班起床")
            }
            .font(.sp(.body, .semibold))
            .foregroundStyle(SP.yellow)

            if let next {
                Text(next.wake)
                    .font(.sp(.hero, .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("\(next.shift.name)　\(next.shift.start)–\(next.shift.end)，上班前 \(lead) 分鐘")
                    .font(.sp(.caption))
                    .monospacedDigit()
                    .foregroundStyle(SP.sub)
            } else {
                Text("沒有排班")
                    .font(.sp(.hero, .bold))
                    .foregroundStyle(.white)
                Text("接下來沒有排班，可以睡到自然醒")
                    .font(.sp(.caption))
                    .foregroundStyle(SP.sub)
            }
        }
        .padding(SP.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(hex: "#2A2110"), SP.card], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: SP.cardRadius, style: .continuous)
        )
    }

    // MARK: 起床時間設定
    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: SP.inner) {
            Text("上班前幾分鐘起床")
                .font(.sp(.title, .semibold))
                .foregroundStyle(.white)

            HStack(spacing: 8) {
                ForEach([45, 60, 90, 120], id: \.self) { lead in
                    let active = (vm.state.settings.reminders.wakeLeadMin == lead)
                    Button {
                        KeyboardDismissManager.dismiss()
                        vm.state.settings.reminders.wakeLeadMin = lead
                        HapticsManager.shared.lightTap()
                        vm.save()
                    } label: {
                        Text("\(lead) 分")
                            .font(.sp(.body, .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(active ? SP.accent : SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                            .foregroundStyle(.white)
                    }
                }
            }

            HStack(spacing: 8) {
                Text("自訂")
                    .font(.sp(.body))
                    .foregroundStyle(SP.sub)
                TextField("90", value: $vm.state.settings.reminders.wakeLeadMin, format: .number)
                    .keyboardType(.numberPad)
                    .submitLabel(.done)
                    .font(.sp(.body, .semibold, mono: true))
                    .multilineTextAlignment(.center)
                    .frame(width: 72)
                    .spField()
                    .onChange(of: vm.state.settings.reminders.wakeLeadMin) { _, _ in vm.save() }
                Text("分鐘")
                    .font(.sp(.body))
                    .foregroundStyle(SP.sub)
                Spacer()
            }

            SPDivider()

            Toggle(isOn: Binding(
                get: { vm.state.settings.reminders.prevDayEnabled },
                set: { val in vm.state.settings.reminders.prevDayEnabled = val; vm.save() }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("前一晚提醒").font(.sp(.body)).foregroundStyle(.white)
                    Text("前一天 \(vm.state.settings.reminders.prevDayTime) 用通知提醒明天有班")
                        .font(.sp(.caption)).foregroundStyle(SP.sub)
                }
            }
            .tint(SP.green)

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle")
                Text("打工薪水帳不會自己響鈴，這裡只算出每班幾點該起床。")
            }
            .font(.sp(.caption))
            .foregroundStyle(SP.faint)
        }
        .spCard()
    }

    // MARK: 每班起床時間
    private func listCard(items: [WakeItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SPSectionHeader(title: "每班起床時間", symbol: "sun.max.fill", trailing: items.isEmpty ? nil : "接下來 \(items.count) 班")

            if items.isEmpty {
                Text("接下來沒有排班")
                    .font(.sp(.body))
                    .foregroundStyle(SP.sub)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .spCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        if idx > 0 { SPDivider() }
                        wakeRow(item)
                    }
                }
                .spCard(padding: 0)
            }
        }
    }

    private func wakeRow(_ item: WakeItem) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(hex: item.shift.color))
                .frame(width: 4, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.dayLabel)
                        .font(.sp(.body, .semibold))
                        .foregroundStyle(item.isToday ? SP.accent : Color.white)
                    Text(item.dateText)
                        .font(.sp(.caption))
                        .monospacedDigit()
                        .foregroundStyle(SP.sub)
                }
                Text("\(item.shift.name)　\(item.shift.start)–\(item.shift.end)")
                    .font(.sp(.caption))
                    .monospacedDigit()
                    .foregroundStyle(SP.sub)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Image(systemName: "sun.max.fill")
                    .font(.sp(.caption))
                    .foregroundStyle(SP.yellow)
                Text(item.wake)
                    .font(.sp(.title, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, SP.pad)
        .padding(.vertical, 12)
    }
}
