import Foundation
import SwiftUI
import Observation

@MainActor
@Observable
public final class ShiftPayViewModel {
    public var state: ShiftPayState
    public var viewYear: Int
    public var viewMonth: Int
    public var activeTab: AppTab = .schedule
    public var activeStampId: String? = nil
    /// 排班分頁目前選到的日期（"YYYY-MM-DD"）
    public var selectedDateKey: String = ""
    /// 連續蓋章模式：開啟後點早／晚／整會「拿起」那個章，再一直點月曆日期蓋
    public var continuousStamp: Bool = false

    // Sheet 控制狀態
    public var editingDateKey: String? = nil
    public var showStampManager: Bool = false
    public var showPhotoImportSheet: Bool = false
    public var showStatementPreviewSheet: Bool = false

    // Toast 訊息提示
    public var toastMessage: String? = nil
    public var toastStyle: ToastStyle = .normal

    public enum AppTab: String, CaseIterable {
        case schedule = "schedule"
        case bill     = "bill"
        case tools    = "tools"
        case settings = "settings"
    }

    public enum ToastStyle {
        case normal, success, warning, error
    }

    public init() {
        let loaded = SharedStore.shared.loadState()
        self.state = loaded
        let now = Date()
        let cal = Calendar(identifier: .gregorian)
        self.viewYear = cal.component(.year, from: now)
        self.viewMonth = cal.component(.month, from: now)
        // 一開始不選日期：當日資訊列只在點了日期後出現
        self.selectedDateKey = ""
        #if DEBUG && targetEnvironment(simulator)
        applySimulatorDemoIfRequested()
        #endif
    }

    public var currentMonthComputation: PayrollEngine.MonthComputation {
        PayrollEngine.computeMonth(state: state, year: viewYear, month: viewMonth)
    }

    public var upcomingSummary: PayrollEngine.UpcomingScheduleSummary {
        PayrollEngine.upcomingSchedule(state: state)
    }

    public func save() {
        SharedStore.shared.saveState(state, viewYear: viewYear, viewMonth: viewMonth)
        Task {
            _ = await AlarmNotificationService.shared.syncUpcomingNotifications(state: state)
        }
    }

    public func showToast(_ text: String, style: ToastStyle = .normal) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            self.toastMessage = text
            self.toastStyle = style
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self.toastMessage == text {
                withAnimation {
                    self.toastMessage = nil
                }
            }
        }
    }

    // MARK: - 月份切換
    public func changeMonth(delta: Int) {
        var m = viewMonth + delta
        var y = viewYear
        if m < 1 { m = 12; y -= 1 }
        if m > 12 { m = 1; y += 1 }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            viewYear = y
            viewMonth = m
        }
        syncSelectionToViewMonth()
        HapticsManager.shared.lightTap()
    }

    public func jumpToToday() {
        let now = Date()
        let cal = Calendar(identifier: .gregorian)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            viewYear = cal.component(.year, from: now)
            viewMonth = cal.component(.month, from: now)
        }
        selectedDateKey = ""
        HapticsManager.shared.lightTap()
    }

    // MARK: - 蓋章與點擊日期邏輯
    public func handleCalendarDayTap(dateKey: String) {
        // 沒拿章時，再點一次同一天＝取消選取（當日資訊列收起來）
        if activeStampId == nil && selectedDateKey == dateKey {
            selectedDateKey = ""
            HapticsManager.shared.lightTap()
            return
        }
        selectedDateKey = dateKey
        if let stampId = activeStampId {
            if let kind = QuickShift.from(armedId: stampId) {
                applyQuick(kind, dateKey: dateKey)
            } else {
                applyStamp(dateKey: dateKey, stampId: stampId)
            }
        } else {
            HapticsManager.shared.lightTap()
        }
    }

    public func applyStamp(dateKey: String, stampId: String) {
        if stampId == "clear" {
            guard state.shifts[dateKey] != nil else { return }
            state.shifts.removeValue(forKey: dateKey)
            HapticsManager.shared.lightTap()
            save()
            return
        }

        guard let st = state.stamps.first(where: { $0.id == stampId }) else { return }
        let prev = state.shifts[dateKey]
        state.shifts[dateKey] = ShiftRecord(
            name: st.name,
            color: st.color,
            start: st.start,
            end: st.end,
            breakMin: st.breakMin,
            stampId: st.id,
            otMin: prev?.otMin ?? 0,
            status: prev?.status ?? .normal,
            leaveType: prev?.leaveType ?? .late,
            note: prev?.note ?? ""
        )
        HapticsManager.shared.stampImpact()
        save()
    }

    // MARK: - 匯入班表（照片 AI 辨識、Claude／Muse 送來的班表共用）

    /// 把核對過的班表寫進 state（不存檔，呼叫端最後要 save()，存檔時重排前一晚提醒）。
    /// clearMonthPrefix＝"YYYY-MM"：先清掉那個月的班（整月覆蓋）。同一天原本記的加班、出勤狀態會保留。
    /// 回傳寫入幾天。
    @discardableResult
    public func applyImportedRows(_ rows: [ExtractedShiftRow], clearMonthPrefix: String?, defaultBreakMin: Int, notePrefix: String) -> Int {
        let picked = rows.filter { $0.checked && PayrollEngine.isValidDateKey($0.date) && PayrollEngine.isValidHHMM($0.startTime) && PayrollEngine.isValidHHMM($0.endTime) }

        if let prefix = clearMonthPrefix {
            for k in state.shifts.keys where k.hasPrefix(prefix + "-") {
                state.shifts.removeValue(forKey: k)
            }
        }

        for r in picked {
            let matchedStamp = state.stamps.first { $0.start == r.startTime && $0.end == r.endTime }
            let prev = state.shifts[r.date]
            let isFullDayShift = (r.startTime == "10:30" && r.endTime == "21:00")
            let resolvedBreak = r.breakMin > 0 ? r.breakMin : (matchedStamp?.breakMin ?? (isFullDayShift ? 120 : defaultBreakMin))
            let resolvedName = matchedStamp?.name ?? (!r.shiftLabel.isEmpty ? r.shiftLabel : (isFullDayShift ? "整天班" : "匯入班"))
            state.shifts[r.date] = ShiftRecord(
                name: resolvedName,
                color: matchedStamp?.color ?? (isFullDayShift ? "#FF9F0A" : "#64D2FF"),
                start: r.startTime,
                end: r.endTime,
                breakMin: resolvedBreak,
                stampId: matchedStamp?.id,
                otMin: prev?.otMin ?? 0,
                status: prev?.status ?? .normal,
                leaveType: prev?.leaveType ?? .late,
                note: r.note.isEmpty ? (prev?.note ?? "") : "\(notePrefix)\(r.note)"
            )
        }
        return picked.count
    }

    public func addCustomBreakMinutes(_ mins: Int) {
        let clamped = max(1, min(720, mins))
        if !ShiftPayConstants.defaultBreakMins.contains(clamped) && !state.settings.customBreaks.contains(clamped) {
            state.settings.customBreaks.append(clamped)
            state.settings.customBreaks.sort()
            save()
        }
    }
}
