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

    /// 換月後，選取日如果不在這個月，就跳到這個月（本月選今天，其他月選 1 號）。
    func syncSelectionToViewMonth() {
        let prefix = PayrollEngine.ymPrefix(year: viewYear, month: viewMonth) + "-"
        if selectedDateKey.hasPrefix(prefix) { return }
        let today = Self.todayKey()
        selectedDateKey = today.hasPrefix(prefix) ? today : PayrollEngine.dateKey(year: viewYear, month: viewMonth, day: 1)
    }
}
