import SwiftUI

/// 帳單分頁：頂部大數字＝本月預估薪資，下面工時、班數、獎金摘要卡，再下面每班明細。
struct BillTabView: View {
    @Bindable var vm: ShiftPayViewModel

    var body: some View {
        let comp = vm.currentMonthComputation
        let s = vm.state.settings

        ScrollView {
            VStack(alignment: .leading, spacing: SP.gap) {
                heroBlock(comp: comp, settings: s)
                summaryCards(comp: comp)
                actionButtons(comp: comp, settings: s)
                dailyDetailCard(comp: comp)
            }
            .padding(.horizontal, SP.pad)
            .padding(.bottom, 110)
        }
        .horizontalMonthSwipe(vm: vm)
        .sheet(isPresented: $vm.showStatementPreviewSheet) {
            BillStatementSheet(vm: vm)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: 頂部大數字
    private func heroBlock(comp: PayrollEngine.MonthComputation, settings: PayrollSettings) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(vm.viewMonth) 月預估薪資")
                .font(.sp(.body, .medium))
                .foregroundStyle(SP.sub)
            Text(PayrollEngine.formatMoney(comp.total))
                .font(.sp(.hero, .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            Text("\(comp.paydayHint.removingEmoji)　時薪 $\(Int(settings.hourlyWage))")
                .font(.sp(.caption))
                .foregroundStyle(SP.faint)
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    // MARK: 摘要卡：工時、班數、獎金
    private func summaryCards(comp: PayrollEngine.MonthComputation) -> some View {
        let otText = comp.otMinTotal > 0 ? "含加班 \(comp.otMinTotal) 分" : "沒有加班"
        let shiftSub = comp.leaveCount > 0 ? "請假／遲到 \(comp.leaveCount) 天" : "本月已排"
        let bonusSub = !comp.hasShift ? "尚未排班" : (comp.bonusOk ? "全勤達成" : "已扣全勤")
        let bonusTint: Color = !comp.hasShift ? SP.sub : (comp.bonusOk ? SP.green : SP.red)

        return HStack(spacing: 12) {
            summaryCard(symbol: "clock.fill", tint: SP.accent, title: "工時",
                        value: "\(PayrollEngine.formatHours(comp.normalMinTotal)) 小時", sub: otText)
            summaryCard(symbol: "calendar", tint: SP.orange, title: "班數",
                        value: "\(comp.rows.count) 班", sub: shiftSub)
            summaryCard(symbol: "medal.fill", tint: bonusTint, title: "獎金",
                        value: PayrollEngine.formatMoney(comp.bonus), sub: bonusSub)
        }
    }

    private func summaryCard(symbol: String, tint: Color, title: String, value: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title).foregroundStyle(SP.sub)
            }
            .font(.sp(.caption, .semibold))
            Text(value)
                .font(.sp(.title, .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(sub)
                .font(.sp(.caption))
                .foregroundStyle(SP.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SP.card, in: RoundedRectangle(cornerRadius: SP.cardRadius, style: .continuous))
    }

    // MARK: 對帳單
    private func actionButtons(comp: PayrollEngine.MonthComputation, settings: PayrollSettings) -> some View {
        HStack(spacing: 12) {
            Button {
                HapticsManager.shared.lightTap()
                vm.showStatementPreviewSheet = true
            } label: {
                Label("對帳單長圖", systemImage: "photo.badge.arrow.down.fill")
                    .font(.sp(.body, .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(SP.accent, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                    .foregroundStyle(.white)
            }

            Button {
                UIPasteboard.general.string = buildStatementPlainText(comp: comp, settings: settings)
                HapticsManager.shared.success()
                vm.showToast("已複製文字版對帳單，可以直接貼到 LINE", style: .success)
            } label: {
                Label("複製明細", systemImage: "doc.on.doc.fill")
                    .font(.sp(.body, .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
                    .foregroundStyle(.white)
            }
        }
    }
}
