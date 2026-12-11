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
                // 排班分頁有自己的標題列（照 A 卡片月曆草稿），其他分頁不變
                if vm.activeTab != .schedule {
                    topHeaderBar
                        .padding(.horizontal, SP.pad)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                }

                if vm.activeTab == .bill {
                    sharedMonthSwitcher
                        .padding(.horizontal, SP.pad)
                        .padding(.bottom, 12)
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
        .onOpenURL { url in
            handleDeepLink(url)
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
            // 清掉舊版排的起床鬧鐘，只重排前一晚提醒
            AlarmNotificationService.shared.configureNotificationCategories()
            Task {
                _ = await AlarmNotificationService.shared.syncUpcomingNotifications(state: vm.state)
            }
        }
    }
}

extension MainRootView {
    /// 深連結只負責「打開到哪裡」：不帶資料、不寫入、不確認、不刪除。
    /// shiftpay://pending → 先拉一次收件匣（同回前景那條流程），再打開 AI 班表確認卡。
    /// 其他網址或格式不對：什麼都不做，停在原本畫面。
    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "shiftpay" else { return }
        let route = (url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))).lowercased()
        guard route == "pending" else { return }

        vm.activeTab = .schedule
        if vm.showPhotoImportSheet {
            // 正在匯入手寫班表，不把它關掉，免得弄丟
            vm.showToast("AI 送來的班表在下方提示，匯入完再點")
            Task { await AIBridgeSync.shared.sync(state: vm.state, force: true) }
            return
        }
        vm.editingDateKey = nil
        vm.showStampManager = false
        Task {
            await AIBridgeSync.shared.sync(state: vm.state, force: true)
            showAIBridgeConfirm = true
        }
    }

    /// AI 送來的班表還沒確認時，浮在下方的提示。
    var aiBridgePendingBanner: some View {
        Button {
            showAIBridgeConfirm = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                Text("AI 送來 \(bridge.pendingDayCount) 天班表，點這裡確認")
                    .font(.sp(.body, .semibold))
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
