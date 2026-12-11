import SwiftUI

/// 排班分頁：照 docs/design/shiftpay-a-draft.png（A 卡片月曆草稿）排版。
/// 由上到下：標題列（月份＋匯入）→ 薪水卡 → 早／晚／整膠囊 → 月曆卡 → 下一個班（沒選日期）／當日資訊列（選了日期）。
struct ScheduleTabView: View {
    @Bindable var vm: ShiftPayViewModel

    var body: some View {
        let comp = vm.currentMonthComputation
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: AD.gap) {
                    headerRow
                    payCard(comp: comp)
                    stampChipRow
                    calendarCard
                    // 月曆下面：選了日期＝當日資訊列；沒選＝下一個班（docs/design/shiftpay-next-shift.png）
                    if vm.selectedDateKey.isEmpty {
                        nextShiftCard
                            .transition(.opacity)
                    } else {
                        selectedDayBar(comp: comp)
                            .id(Self.dayBarId)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, AD.side)
                .padding(.top, 8)
                .padding(.bottom, AD.gap)
                .animation(.spring(response: 0.25, dampingFraction: 0.9), value: vm.selectedDateKey.isEmpty)
            }
            // 分頁列（連續蓋章時再加提示條）是浮在畫面上的：把它的高度告訴捲動區，
            // 可見範圍才會停在分頁列上緣，捲到底時資訊列能完整露出。
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: vm.activeStampId == nil ? 80 : 135)
            }
            .onChange(of: vm.selectedDateKey) { _, key in
                scrollToDayBar(proxy, key: key)
            }
            .onAppear { scrollToDayBar(proxy, key: vm.selectedDateKey, delay: 0.4) }
        }
        .horizontalMonthSwipe(vm: vm)
    }

    static let dayBarId = "selected-day-bar"

    /// 選了日期：把當日資訊列捲到看得見（連續蓋章時不捲，免得一直跳）。
    private func scrollToDayBar(_ proxy: ScrollViewProxy, key: String, delay: Double = 0.05) {
        guard !key.isEmpty, vm.activeStampId == nil else { return }
        // 剛出現時畫面還沒排好，等久一點再捲
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(Self.dayBarId, anchor: .bottom)
            }
        }
    }
}

// MARK: - 草稿尺寸
//
// 草稿是 250px 寬的手機示意圖，放到 iPhone（約 390pt 寬）要整體放大同一個倍率，
// 比例、留白、字級層次才會跟草稿一樣。下面每個數字後面的註解是草稿原本的 px。
// 想整體調大調小只改 k。
enum AD {
    static let k: CGFloat = 390.0 / 250.0

    static func s(_ px: CGFloat) -> CGFloat { (px * k).rounded() }

    static let side = s(14)           // 手機外框左右內距 14
    static let gap = s(10)            // 區塊間距 10
    static let cardRadius = s(16)     // .cd 圓角 16
    static let cardPad = s(12)        // .cd 內距 12
    static let calPad = s(8)          // 月曆卡內距 8
    static let gridGap = s(3)         // 月曆格間距 3
    static let cellHeight = s(30)     // 日期格高 30
    static let cellRadius = s(8)      // 日期格圓角 8
    static let cellTop = s(3)         // 日期數字上方留白 3
    static let lineHeight = s(3)      // 班別細線高 3
    static let lineTop = s(3)         // 細線與數字距離 3
    static let todayStroke = s(1.5)   // 今天外框 1.5
    static let chipPadV = s(5)        // 膠囊上下 5
    static let chipPadH = s(9)        // 膠囊左右 9
    static let chipGap = s(5)         // 圓點與字、膠囊之間 5
    static let dot = s(7)             // 圓點 7

    static let titleSize = s(20)      // 「12 月」20 semibold
    static let bigSize = s(28)        // 金額 28 semibold
    static let secondarySize = s(12)  // .se 12
    static let mutedSize = s(11)      // .mu 11（星期列、日期數字、膠囊字、薪水卡第三行）

    // 草稿的 CSS 變數（iOS 深色）
    static let surface1 = Color(hex: "#2C2C2E")
    static let textSecondary = Color(hex: "#AEAEB2")
    static let textMuted = Color(hex: "#8E8E93")
    static let accent = Color(hex: "#0A84FF")
    static let warning = Color(hex: "#FF9F0A")
    static let success = Color(hex: "#30D158")
    static let danger = Color(hex: "#FF453A")

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

extension Font {
    /// 草稿外的畫面（編輯這天）用的字級，跟排班分頁同一套：
    /// hero→標題 20px、title→.se 12px、body→.mu 11px、caption→分頁字 10px（都 ×k）
    static func ad(_ level: SPLevel, _ weight: Font.Weight = .regular, mono: Bool = false) -> Font {
        let size: CGFloat
        switch level {
        case .hero:    size = AD.titleSize
        case .title:   size = AD.secondarySize
        case .body:    size = AD.mutedSize
        case .caption: size = AD.s(10)
        }
        return .system(size: size, weight: weight, design: mono ? .monospaced : .default)
    }
}

extension QuickShift {
    /// 草稿配色：早藍、晚橘、整綠
    var draftColor: Color {
        switch self {
        case .morning: return AD.accent
        case .evening: return AD.warning
        case .full:    return AD.success
        }
    }
}

extension View {
    /// 草稿的 .cd 卡片
    func adCard(padding: CGFloat = AD.cardPad) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AD.surface1, in: RoundedRectangle(cornerRadius: AD.cardRadius, style: .continuous))
    }
}

// MARK: - 1. 標題列
extension ScheduleTabView {

    var headerRow: some View {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let isThisMonth = vm.viewYear == cal.component(.year, from: now) && vm.viewMonth == cal.component(.month, from: now)
        let isThisYear = vm.viewYear == cal.component(.year, from: now)
        let title = isThisYear ? "\(vm.viewMonth) 月" : "\(String(vm.viewYear)) 年 \(vm.viewMonth) 月"

        return HStack(alignment: .center) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title)
                    .font(AD.font(AD.titleSize, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                if !isThisMonth {
                    // 草稿沒有；只在看別的月份時出現的小文字鈕
                    Button("回本月") { vm.jumpToToday() }
                        .font(AD.font(AD.mutedSize, .medium))
                        .foregroundStyle(AD.accent)
                }
            }
            Spacer()
            Button {
                HapticsManager.shared.lightTap()
                vm.showPhotoImportSheet = true
            } label: {
                Text("匯入")
                    .font(AD.font(AD.mutedSize))
                    .foregroundStyle(.white)
                    .padding(.vertical, AD.chipPadV)
                    .padding(.horizontal, AD.chipPadH)
                    .background(AD.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - 2. 薪水卡
extension ScheduleTabView {

    func payCard(comp: PayrollEngine.MonthComputation) -> some View {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let isThisMonth = vm.viewYear == cal.component(.year, from: now) && vm.viewMonth == cal.component(.month, from: now)
        let payMonth = (vm.viewMonth % 12) + 1
        let label = "\(isThisMonth ? "本月" : "\(vm.viewMonth) 月")累積 · \(payMonth) 月發"
        let hours = PayrollEngine.formatHours(comp.normalMinTotal + comp.otMinTotal)
        let workDays = comp.rows.filter { !PayrollEngine.isUnpaidLeave($0.shift) }.count

        return VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(AD.font(AD.secondarySize))
                .foregroundStyle(AD.textSecondary)
            Text(PayrollEngine.formatMoney(comp.total))
                .font(AD.font(AD.bigSize, .semibold))
                .monospacedDigit()
                .kerning(-1 * AD.k)
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            Group {
                if comp.hasShift {
                    HStack(spacing: 0) {
                        Text("\(hours) 小時 · \(workDays) 天 · ")
                            .foregroundStyle(AD.textMuted)
                        if comp.bonusOk {
                            Text("全勤").foregroundStyle(AD.success)
                        } else {
                            Text("請假 \(comp.leaveCount) 次").foregroundStyle(AD.warning)
                        }
                    }
                } else {
                    Text("這個月還沒排班").foregroundStyle(AD.textMuted)
                }
            }
            .font(AD.font(AD.mutedSize))
            .monospacedDigit()
            .padding(.top, AD.s(4))
        }
        .adCard()
    }
}

// MARK: - 3. 蓋章列（早／晚／整）
extension ScheduleTabView {

    var stampChipRow: some View {
        HStack(spacing: AD.chipGap) {
            ForEach(QuickShift.allCases) { kind in
                stampChip(kind)
            }
            Spacer(minLength: 0)
        }
    }

    private func stampChip(_ kind: QuickShift) -> some View {
        let key = vm.selectedDateKey
        let armed = vm.activeStampId == kind.armedId
        let current = !key.isEmpty && !vm.continuousStamp && vm.currentQuickKind(dateKey: key) == kind
        let tint = kind.draftColor

        return Button {
            HapticsManager.shared.lightTap()
            if vm.continuousStamp {
                withAnimation(.spring(response: 0.25)) {
                    vm.activeStampId = armed ? nil : kind.armedId
                }
            } else if key.isEmpty {
                vm.showToast("先點月曆上的日期，再點\(kind.label)")
            } else {
                vm.applyQuick(kind, dateKey: key)
            }
        } label: {
            HStack(spacing: AD.chipGap) {
                Circle().fill(tint).frame(width: AD.dot, height: AD.dot)
                Text(kind.label)
                    .font(AD.font(AD.mutedSize))
                    .foregroundStyle(.white)
            }
            .padding(.vertical, AD.chipPadV)
            .padding(.horizontal, AD.chipPadH)
            .background(armed ? tint.opacity(0.3) : AD.surface1, in: Capsule())
            .overlay(Capsule().stroke((armed || current) ? tint : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. 月曆卡（週一開頭）
extension ScheduleTabView {

    private static let mondayFirst = ["一", "二", "三", "四", "五", "六", "日"]

    var calendarCard: some View {
        let firstKey = PayrollEngine.dateKey(year: vm.viewYear, month: vm.viewMonth, day: 1)
        // weekdayIndex：0＝週日。改成週一開頭：週一 0 … 週日 6
        let lead = (PayrollEngine.weekdayIndex(of: firstKey) + 6) % 7
        let daysCount = PayrollEngine.daysInMonth(year: vm.viewYear, month: vm.viewMonth)
        let todayKey = ShiftPayViewModel.todayKey()
        let columns = Array(repeating: GridItem(.flexible(), spacing: AD.gridGap), count: 7)

        return VStack(spacing: AD.s(3)) {
            LazyVGrid(columns: columns, spacing: AD.gridGap) {
                ForEach(Self.mondayFirst, id: \.self) { w in
                    Text(w)
                        .font(AD.font(AD.mutedSize))
                        .foregroundStyle(AD.textMuted)
                }
            }
            LazyVGrid(columns: columns, spacing: AD.gridGap) {
                ForEach(0..<lead, id: \.self) { i in
                    Color.clear.frame(height: AD.cellHeight).id("lead-\(vm.viewYear)-\(vm.viewMonth)-\(i)")
                }
                ForEach(1...daysCount, id: \.self) { day in
                    let key = PayrollEngine.dateKey(year: vm.viewYear, month: vm.viewMonth, day: day)
                    dayCell(day: day, key: key, isToday: key == todayKey, isSelected: key == vm.selectedDateKey)
                }
            }
            .id("\(vm.viewYear)-\(vm.viewMonth)")
        }
        .adCard(padding: AD.calPad)
    }

    private func dayCell(day: Int, key: String, isToday: Bool, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: AD.cellRadius, style: .continuous)
        return Button {
            vm.handleCalendarDayTap(dateKey: key)
        } label: {
            VStack(spacing: AD.lineTop) {
                Text("\(day)")
                    .font(AD.font(AD.mutedSize))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if let sh = vm.state.shifts[key] {
                    // 細線寬＝格子寬的 60%（草稿 width:60%）
                    GeometryReader { geo in
                        Capsule()
                            .fill(lineColor(sh))
                            .frame(width: geo.size.width * 0.6, height: AD.lineHeight)
                            .frame(maxWidth: .infinity)
                    }
                    .frame(height: AD.lineHeight)
                }
            }
            .padding(.top, AD.cellTop)
            .frame(maxWidth: .infinity, minHeight: AD.cellHeight, maxHeight: AD.cellHeight, alignment: .top)
            // 選取：草稿沒有畫，用很淡的底色表示；今天：藍色細框（草稿）
            .background(isSelected ? Color.white.opacity(0.1) : Color.clear, in: shape)
            .overlay(shape.stroke(isToday ? AD.accent : Color.clear, lineWidth: AD.todayStroke))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    /// 細線顏色：早藍、晚橘、整綠；其他班別用班別本身的顏色；請假（不計薪）灰色。
    func lineColor(_ sh: ShiftRecord) -> Color {
        if PayrollEngine.isUnpaidLeave(sh) { return AD.textMuted.opacity(0.6) }
        switch sh.shortLabel {
        case "早": return QuickShift.morning.draftColor
        case "晚": return QuickShift.evening.draftColor
        case "整": return QuickShift.full.draftColor
        default:   return Color(hex: sh.color)
        }
    }
}
