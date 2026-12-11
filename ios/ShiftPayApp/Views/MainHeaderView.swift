import SwiftUI

extension MainRootView {

    /// 最上面一列：App 名稱＋匯入班表。
    var topHeaderBar: some View {
        HStack {
            Text("打工薪水帳")
                .font(.sp(.title, .semibold))
                .foregroundStyle(.white)
            Spacer()
            Button {
                HapticsManager.shared.lightTap()
                vm.showPhotoImportSheet = true
            } label: {
                Label("匯入班表", systemImage: "camera.viewfinder")
                    .font(.sp(.body, .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(SP.accent, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
    }

    /// 排班、帳單共用的月份切換列。
    var sharedMonthSwitcher: some View {
        HStack(spacing: 10) {
            Button { vm.changeMonth(delta: -1) } label: {
                Image(systemName: "chevron.left")
                    .font(.sp(.body, .semibold))
                    .frame(width: 36, height: 36)
                    .background(SP.field, in: Circle())
                    .foregroundStyle(.white)
            }
            Spacer()
            HStack(spacing: 8) {
                Text("\(String(vm.viewYear)) 年 \(vm.viewMonth) 月")
                    .font(.sp(.title, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Button { vm.jumpToToday() } label: {
                    Text("今天")
                        .font(.sp(.caption, .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(SP.field, in: Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            Spacer()
            Button { vm.changeMonth(delta: 1) } label: {
                Image(systemName: "chevron.right")
                    .font(.sp(.body, .semibold))
                    .frame(width: 36, height: 36)
                    .background(SP.field, in: Circle())
                    .foregroundStyle(.white)
            }
        }
        .contentShape(Rectangle())
        .horizontalMonthSwipe(vm: vm)
    }
}

public extension View {
    func horizontalMonthSwipe(vm: ShiftPayViewModel) -> some View {
        self.simultaneousGesture(
            DragGesture(minimumDistance: 28, coordinateSpace: .local)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) * 1.35, abs(dx) > 42 else { return }
                    if dx < 0 {
                        vm.changeMonth(delta: 1)
                    } else {
                        vm.changeMonth(delta: -1)
                    }
                }
        )
    }
}
