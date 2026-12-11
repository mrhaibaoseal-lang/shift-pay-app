import Foundation
import UserNotifications

/// 前一晚提醒（一般通知）。
/// 起床鬧鐘已經移除：打工薪水帳不再自己響鈴，改成在「鬧鐘」分頁顯示每班幾點起床。
@MainActor
public final class AlarmNotificationService: NSObject, UNUserNotificationCenterDelegate {
    public static let shared = AlarmNotificationService()

    private override init() {
        super.init()
        configureNotificationCategories()
    }

    /// App 在前景時也顯示通知橫幅。
    public func configureNotificationCategories() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // 舊版的「我已起床／貪睡」按鈕類別不再使用
        center.setNotificationCategories([])
    }

    public func requestPermission() async -> Bool {
        configureNotificationCategories()
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    public func checkAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    /// 重排未來 14 天的「前一晚提醒」。
    /// 同時把舊版排的起床鬧鐘（系統鬧鐘、連環通知）全部清掉。
    @discardableResult
    public func syncUpcomingNotifications(state: ShiftPayState) async -> Int {
        configureNotificationCategories()
        LegacyWakeAlarmCleanup.cancelAll()

        let center = UNUserNotificationCenter.current()
        let rem = state.settings.reminders

        var status = await checkAuthorizationStatus()
        if status == .notDetermined && rem.prevDayEnabled {
            _ = await requestPermission()
            status = await checkAuthorizationStatus()
        }
        let allowed = status == .authorized || status == .provisional
        guard allowed else { return 0 }

        // 清掉所有排好的通知（含舊版起床連環通知），再重排前一晚提醒
        center.removeAllPendingNotificationRequests()
        guard rem.prevDayEnabled else { return 0 }

        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)
        let leadMin = max(5, rem.wakeLeadMin)
        let prevParts = rem.prevDayTime.split(separator: ":").compactMap { Int($0) }
        let prevHour = prevParts.count == 2 ? prevParts[0] : 21
        let prevMinute = prevParts.count == 2 ? prevParts[1] : 0

        var scheduledCount = 0
        for offset in 0..<14 {
            guard let shiftDate = cal.date(byAdding: .day, value: offset, to: startOfToday),
                  let prevDayDate = cal.date(byAdding: .day, value: -1, to: shiftDate) else { continue }
            let m = cal.component(.month, from: shiftDate)
            let d = cal.component(.day, from: shiftDate)
            let key = PayrollEngine.dateKey(year: cal.component(.year, from: shiftDate), month: m, day: d)

            guard let sh = state.shifts[key], !PayrollEngine.isUnpaidLeave(sh) else { continue }
            let wakeHHMM = PayrollEngine.calculateWakeTime(shiftStart: sh.start, leadMinutes: leadMin)

            var prevComp = cal.dateComponents([.year, .month, .day], from: prevDayDate)
            prevComp.hour = prevHour
            prevComp.minute = prevMinute
            guard let fireDate = cal.date(from: prevComp), fireDate > now else { continue }

            let content = UNMutableNotificationContent()
            content.title = "明天有班（\(m)/\(d)）"
            content.body = "\(sh.name) \(sh.start)-\(sh.end)，建議 \(wakeHHMM) 起床（上班前 \(leadMin) 分鐘）"
            content.sound = .default
            content.interruptionLevel = .timeSensitive

            let req = UNNotificationRequest(
                identifier: "shiftpay.prev.\(key)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: prevComp, repeats: false)
            )
            try? await center.add(req)
            scheduledCount += 1
        }
        return scheduledCount
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}
