import Foundation
import SwiftUI

/// 快速蓋章：早／晚／整三顆，平日、假日自動套對的班別時間。
/// 底下仍是原本的 5 個班別印章（資料不變），這裡只負責「這一天該用哪一個」。
public enum QuickShift: String, CaseIterable, Identifiable, Sendable {
    case morning, evening, full

    public var id: String { rawValue }

    var label: String {
        switch self {
        case .morning: return "早"
        case .evening: return "晚"
        case .full:    return "整"
        }
    }

    var symbol: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .evening: return "moon.fill"
        case .full:    return "sun.max.fill"
        }
    }

    /// 連續蓋章時，放在 activeStampId 裡的值
    var armedId: String { "quick:" + rawValue }

    static func from(armedId: String?) -> QuickShift? {
        guard let armedId, armedId.hasPrefix("quick:") else { return nil }
        return QuickShift(rawValue: String(armedId.dropFirst("quick:".count)))
    }
}

extension ShiftPayViewModel {

    /// 週六、週日算假日（App 沒有國定假日資料）。
    func isHoliday(dateKey: String) -> Bool {
        let w = PayrollEngine.weekdayIndex(of: dateKey)
        return w == 0 || w == 6
    }

    /// 這一天的「早／晚／整」對應哪個班別印章。找不到回傳 nil。
    func quickStamp(_ kind: QuickShift, dateKey: String) -> ShiftStamp? {
        let holiday = isHoliday(dateKey: dateKey)
        let keyword: String
        let fallbackId: String
        switch kind {
        case .morning: keyword = "早"; fallbackId = holiday ? "s5" : "s4"
        case .evening: keyword = "晚"; fallbackId = holiday ? "s3" : "s2"
        case .full:    keyword = "整"; fallbackId = "s1"
        }
        let byName = state.stamps.filter { $0.name.contains(keyword) }
        if kind != .full {
            let dayWord = holiday ? "假日" : "平日"
            if let hit = byName.first(where: { $0.name.contains(dayWord) }) { return hit }
        }
        return state.stamps.first(where: { $0.id == fallbackId }) ?? byName.first
    }

    /// 在指定日期蓋「早／晚／整」。
    func applyQuick(_ kind: QuickShift, dateKey: String) {
        guard let stamp = quickStamp(kind, dateKey: dateKey) else {
            showToast("找不到「\(kind.label)」對應的班別，請到設定檢查班別", style: .warning)
            return
        }
        applyStamp(dateKey: dateKey, stampId: stamp.id)
    }

    /// 這一天目前的班別是不是「早／晚／整」其中哪一個（用來亮起按鈕）。
    func currentQuickKind(dateKey: String) -> QuickShift? {
        guard let sh = state.shifts[dateKey], let sid = sh.stampId else { return nil }
        return QuickShift.allCases.first { quickStamp($0, dateKey: dateKey)?.id == sid }
    }

    // MARK: - 選取日期

    static func todayKey() -> String {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        return PayrollEngine.dateKey(
            year: cal.component(.year, from: now),
            month: cal.component(.month, from: now),
            day: cal.component(.day, from: now)
        )
    }

    /// 換月後，選取日如果不在這個月，就取消選取（當日資訊列收起來）。
    func syncSelectionToViewMonth() {
        let prefix = PayrollEngine.ymPrefix(year: viewYear, month: viewMonth) + "-"
        if selectedDateKey.hasPrefix(prefix) { return }
        selectedDateKey = ""
    }
}

#if DEBUG && targetEnvironment(simulator)
// MARK: - 模擬器截圖用示範資料（只在 Debug＋模擬器，正式版 IPA 不含）
// SHIFTPAY_DEMO=1（或 empty）：本月 5、9、12、16、20 號整天班，13 號晚班（跟草稿一樣），只放記憶體不存檔。
// SHIFTPAY_SELECT=12：選取本月 12 號，讓當日資訊列出現。
extension ShiftPayViewModel {
    func applySimulatorDemoIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard let demo = env["SHIFTPAY_DEMO"], demo == "1" || demo == "empty" else { return }
        state.settings.reminders.prevDayEnabled = false  // 不跳通知權限視窗，截圖才乾淨
        let prefix = PayrollEngine.ymPrefix(year: viewYear, month: viewMonth) + "-"
        for k in state.shifts.keys where k.hasPrefix(prefix) { state.shifts.removeValue(forKey: k) }
        // SHIFTPAY_DEMO=empty：清掉所有班（看「接下來還沒排班」）
        if demo == "empty" { state.shifts.removeAll() }
        let sample: [Int: QuickShift] = demo == "empty" ? [:] : [5: .full, 9: .full, 12: .full, 13: .evening, 16: .full, 20: .full]
        for (day, kind) in sample {
            let key = PayrollEngine.dateKey(year: viewYear, month: viewMonth, day: day)
            guard let st = quickStamp(kind, dateKey: key) else { continue }
            state.shifts[key] = ShiftRecord(name: st.name, color: st.color, start: st.start, end: st.end,
                                            breakMin: st.breakMin, stampId: st.id, otMin: 0,
                                            status: .normal, leaveType: .late, note: "")
        }
        if let d = env["SHIFTPAY_SELECT"].flatMap(Int.init) {
            selectedDateKey = PayrollEngine.dateKey(year: viewYear, month: viewMonth, day: d)
        }
        // SHIFTPAY_MONTH_OFFSET=1：看下個月（「下一個班」仍顯示真正的下一班）
        if let off = env["SHIFTPAY_MONTH_OFFSET"].flatMap(Int.init), off != 0 {
            var m = viewMonth + off, y = viewYear
            while m > 12 { m -= 12; y += 1 }
            while m < 1 { m += 12; y -= 1 }
            viewYear = y; viewMonth = m
        }
        // SHIFTPAY_EDIT=12：直接打開那天的編輯畫面
        if let d = env["SHIFTPAY_EDIT"].flatMap(Int.init) {
            editingDateKey = PayrollEngine.dateKey(year: viewYear, month: viewMonth, day: d)
        }
        // SHIFTPAY_ARM=full：開連續蓋章並拿起「整」（看下方提示條）
        if let kind = env["SHIFTPAY_ARM"].flatMap(QuickShift.init(rawValue:)) {
            continuousStamp = true
            activeStampId = kind.armedId
        }
    }
}
#endif
