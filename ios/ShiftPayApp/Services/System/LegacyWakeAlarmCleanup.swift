import Foundation
#if canImport(AlarmKit)
import AlarmKit
#endif

/// 打工薪水帳不再自己響起床鬧鐘（之後交給起床 App）。
/// 舊版（v3.0.6～v3.1.x）用 AlarmKit 排過系統鬧鐘，那些鬧鐘不會因為更新 App 就消失，
/// 所以每次開 App 都把本 App 排過、還沒響的鬧鐘取消掉，免得更新後還是照舊響。
@MainActor
public enum LegacyWakeAlarmCleanup {
    public static func cancelAll() {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let manager = AlarmManager.shared
            guard let existing = try? manager.alarms else { return }
            for alarm in existing where alarm.state != .alerting {
                try? manager.cancel(id: alarm.id)
            }
        }
        #endif
    }
}
