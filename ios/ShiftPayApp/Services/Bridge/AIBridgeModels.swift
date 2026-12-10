import Foundation

/// Claude／Muse 送來的一天班（Worker 已經檢查過格式：date YYYY-MM-DD、start/end HH:mm）。
public struct AIBridgeShift: Codable, Equatable, Sendable {
    public var date: String
    public var start: String
    public var end: String
    public var breakMin: Int?
    public var label: String?
    public var note: String?
}

/// 一批 AI 送來的班表，收進 App 後放著等使用者按確認。
public struct AIBridgeBatch: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var source: String          // claude／muse
    public var createdAt: Double       // 毫秒
    public var summary: String?
    public var shifts: [AIBridgeShift]
    public var deletes: [String]
    public var replaceMonth: String?   // YYYY-MM

    public var sourceName: String {
        switch source {
        case "claude": return "Claude"
        case "muse": return "Muse"
        default: return "AI"
        }
    }

    public var createdDate: Date { Date(timeIntervalSince1970: createdAt / 1000) }

    /// 這批牽涉的日期（快照的 awaitingConfirm 用）。
    public var dates: [String] { (shifts.map(\.date) + deletes).sorted() }

    enum CodingKeys: String, CodingKey { case id, source, createdAt, summary, shifts, deletes, replaceMonth }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "ai"
        createdAt = try c.decodeIfPresent(Double.self, forKey: .createdAt) ?? Date().timeIntervalSince1970 * 1000
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        // 格式不對的天丟掉（App 端再檢查一次，不完全相信伺服器）
        shifts = (try c.decodeIfPresent([AIBridgeShift].self, forKey: .shifts) ?? []).filter {
            PayrollEngine.isValidDateKey($0.date) && PayrollEngine.isValidHHMM($0.start) && PayrollEngine.isValidHHMM($0.end)
        }
        deletes = (try c.decodeIfPresent([String].self, forKey: .deletes) ?? []).filter { PayrollEngine.isValidDateKey($0) }
        let rm = try c.decodeIfPresent(String.self, forKey: .replaceMonth)
        replaceMonth = (rm?.range(of: #"^\d{4}-(0[1-9]|1[0-2])$"#, options: .regularExpression) != nil) ? rm : nil
    }
}

struct AIBridgeInboxResponse: Decodable {
    var batches: [AIBridgeBatch]
}

/// 收進來、還沒按確認的批次，存在本機 Documents（不進 App Group）。
enum AIBridgePendingStore {
    private static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ai_bridge_pending.json")
    }

    static func load() -> [AIBridgeBatch] {
        guard let d = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([AIBridgeBatch].self, from: d)) ?? []
    }

    static func save(_ batches: [AIBridgeBatch]) {
        if batches.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        if let d = try? JSONEncoder().encode(batches) {
            try? d.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}

/// 上傳給 Worker 的唯讀快照：AI 看得到的東西。沒有任何 API 金鑰。
struct AIBridgeSnapshot: Encodable {
    struct Stamp: Encodable { var id, name, start, end: String; var breakMin: Int }
    struct Shift: Encodable {
        var date, name, start, end: String
        var breakMin, otMin: Int
        var status: String
        var note: String?
    }
    struct Month: Encodable {
        var month: String
        var totalPay, normalPay, otPay, bonus: Int
        var bonusOk: Bool
        var normalHours: String
        var otMinutes, shiftDays, leaveCount: Int
        var paydayHint: String
    }
    struct Awaiting: Encodable { var source: String; var summary: String?; var dates: [String] }

    var generatedAt: String
    var today: String
    var employeeName: String
    var codeHints: String
    var hourlyWage: Double
    var otMultiplier: Double
    var stamps: [Stamp]
    var shiftsFrom: String
    var shiftsTo: String
    var shifts: [Shift]
    var months: [Month]
    var awaitingConfirm: [Awaiting]

    static func build(state: ShiftPayState, pending: [AIBridgeBatch], now: Date = Date()) -> AIBridgeSnapshot {
        let cal = Calendar.current
        func key(_ d: Date) -> String {
            PayrollEngine.dateKey(year: cal.component(.year, from: d), month: cal.component(.month, from: d), day: cal.component(.day, from: d))
        }
        let today = key(now)
        let from = key(cal.date(byAdding: .day, value: -62, to: now) ?? now)
        let to = key(cal.date(byAdding: .day, value: 120, to: now) ?? now)

        let shifts = state.shifts.keys.filter { $0 >= from && $0 <= to }.sorted().compactMap { k -> Shift? in
            guard let s = state.shifts[k] else { return nil }
            let note = s.note.trimmingCharacters(in: .whitespacesAndNewlines)
            return Shift(date: k, name: s.name, start: s.start, end: s.end, breakMin: s.breakMin, otMin: s.otMin,
                         status: s.status.rawValue, note: note.isEmpty ? nil : String(note.prefix(100)))
        }

        var months: [Month] = []
        for offset in [-1, 0, 1] {
            guard let d = cal.date(byAdding: .month, value: offset, to: now) else { continue }
            let y = cal.component(.year, from: d), m = cal.component(.month, from: d)
            let c = PayrollEngine.computeMonth(state: state, year: y, month: m, now: now)
            months.append(Month(
                month: PayrollEngine.ymPrefix(year: y, month: m),
                totalPay: c.total, normalPay: c.normalPay, otPay: c.otPay, bonus: c.bonus, bonusOk: c.bonusOk,
                normalHours: PayrollEngine.formatHours(c.normalMinTotal), otMinutes: c.otMinTotal,
                shiftDays: c.rows.count, leaveCount: c.leaveCount, paydayHint: c.paydayHint
            ))
        }

        return AIBridgeSnapshot(
            generatedAt: ISO8601DateFormatter().string(from: now),
            today: today,
            employeeName: state.settings.myName,
            codeHints: String(state.settings.codeHints.prefix(1000)),
            hourlyWage: state.settings.hourlyWage,
            otMultiplier: state.settings.otMultiplier,
            stamps: state.stamps.map { Stamp(id: $0.id, name: $0.name, start: $0.start, end: $0.end, breakMin: $0.breakMin) },
            shiftsFrom: from,
            shiftsTo: to,
            shifts: shifts,
            months: months,
            awaitingConfirm: pending.map { Awaiting(source: $0.source, summary: $0.summary, dates: $0.dates) }
        )
    }
}
