import SwiftUI

/// 排班分頁（A 卡片月曆）：上面月曆，每天用小色塊標班別；下面是選到那天的班別卡片。
struct ScheduleTabView: View {
    @Bindable var vm: ShiftPayViewModel

    var body: some View {
        let comp = vm.currentMonthComputation
        ScrollView {
            VStack(spacing: SP.gap) {
                calendarCard(comp: comp)
                    .horizontalMonthSwipe(vm: vm)
                selectedDayCard(comp: comp)
            }
            .padding(.horizontal, SP.pad)
            .padding(.bottom, 110)
        }
    }
}
