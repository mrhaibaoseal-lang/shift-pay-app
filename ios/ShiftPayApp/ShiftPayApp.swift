import SwiftUI

@main
struct ShiftPayApp: App {
    @State private var viewModel = ShiftPayViewModel()

    var body: some Scene {
        WindowGroup {
            MainRootView(vm: viewModel)
                .preferredColorScheme(.dark)
        }
    }
}

struct MainRootView: View {
    @Bindable var vm: ShiftPayViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showAIBridgeConfirm = false
    private var bridge: AIBridgeSync { AIBridgeSync.shared }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
                .onTapGesture {
                    KeyboardDismissManager.dismiss()
                }

            VStack(spacing: 0) {
                topHeaderBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                if vm.activeTab == .schedule || vm.activeTab == .bill {
                    sharedMonthSwitcher
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }

                TabContentContainer(vm: vm)
            }

            if vm.activeStampId != nil && vm.activeTab == .schedule {
                stampModeFloatingBar
                    .padding(.bottom, 78)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if !bridge.pending.isEmpty && vm.activeStampId == nil {
                aiBridgePendingBanner
                    .padding(.bottom, 78)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            liquidGlassTabBar

            if let toast = vm.toastMessage {
                toastOverlay(text: toast, style: vm.toastStyle)
                    .padding(.bottom, 128)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .sheet(item: Binding(
            get: { vm.editingDateKey.map { EditingDateWrapper(dateKey: $0) } },
            set: { vm.editingDateKey = $0?.dateKey }
        )) { item in
            DayEditorSheet(vm: vm, dateKey: item.dateKey)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $vm.showStampManager) {
            StampManagerSheet(vm: vm)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAIBridgeConfirm) {
            AIBridgeConfirmSheet(vm: vm)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: scenePhase) { _, phase in
            // 回到前景：收 Claude／Muse 送來的班表（放著等你確認），再更新給 AI 看的唯讀快照
            if phase == .active {
                Task { await AIBridgeSync.shared.sync(state: vm.state) }
            }
        }
        .sheet(isPresented: $vm.showPhotoImportSheet) {
            PhotoImportSheet(vm: vm)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .dismissKeyboardOnTap()
        .onAppear {
            SharedStore.shared.mirrorStateToAppGroup(vm.state)
            Task { await AIBridgeSync.shared.sync(state: vm.state) }
            AlarmNotificationService.shared.configureNotificationCategories()
            if vm.state.settings.reminders.autoScheduleNotifications {
                Task {
                    _ = await AlarmNotificationService.shared.syncUpcomingNotifications(state: vm.state)
                }
            }
        }
    }
}

extension MainRootView {
    /// AI 送來的班表還沒確認時，浮在下方的提示。
    var aiBridgePendingBanner: some View {
        Button {
            showAIBridgeConfirm = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                Text("AI 送來 \(bridge.pendingDayCount) 天班表，點這裡確認")
                    .font(.system(size: 13, weight: .bold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(hex: "#BF5AF2").opacity(0.9), in: Capsule())
            .foregroundStyle(.white)
        }
    }
}

struct EditingDateWrapper: Identifiable {
    let dateKey: String
    var id: String { dateKey }
}
