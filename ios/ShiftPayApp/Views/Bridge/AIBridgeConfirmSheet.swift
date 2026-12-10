import SwiftUI

/// 「AI 送來的班表」：Claude／Muse 送來的每一批都要在這裡勾選、按確認才寫進班表。
struct AIBridgeConfirmSheet: View {
    @Bindable var vm: ShiftPayViewModel
    @Environment(\.dismiss) private var dismiss
    private var bridge: AIBridgeSync { AIBridgeSync.shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if bridge.pending.isEmpty {
                        Text("沒有等你確認的班表了 👍")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        Text("下面是 Claude／Muse 幫你整理的班表，還沒寫進去。勾掉不要的天，再按確認。")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                        ForEach(bridge.pending) { batch in
                            AIBridgeBatchCard(vm: vm, batch: batch)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(hex: "#1C1C1E").ignoresSafeArea())
            .navigationTitle("🤖 AI 送來的班表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }
}

private struct AIBridgeBatchCard: View {
    @Bindable var vm: ShiftPayViewModel
    let batch: AIBridgeBatch

    @State private var unchecked: Set<String> = []
    @State private var clearMonth = true
    @State private var confirmDiscard = false

    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    private func dayLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        let md = parts.count == 3 ? "\(Int(parts[1]) ?? 0)/\(Int(parts[2]) ?? 0)" : key
        return "\(md)（\(Self.weekdays[PayrollEngine.weekdayIndex(of: key) % 7])）"
    }

    private func existingText(_ key: String) -> String {
        guard let s = vm.state.shifts[key] else { return "原本沒班" }
        return "原本 \(s.start)–\(s.end) \(s.name)"
    }

    /// 整月覆蓋時，那個月會被清掉、這批又沒列到的天
    private var monthDaysToClear: [String] {
        guard let m = batch.replaceMonth else { return [] }
        let incoming = Set(batch.shifts.filter { !unchecked.contains($0.date) }.map(\.date))
        return vm.state.shifts.keys.filter { $0.hasPrefix(m + "-") && !incoming.contains($0) }.sorted()
    }

    private var checkedCount: Int {
        batch.shifts.filter { !unchecked.contains($0.date) }.count
            + batch.deletes.filter { !unchecked.contains("del:" + $0) }.count
            + ((batch.replaceMonth != nil && clearMonth) ? monthDaysToClear.count : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(batch.sourceName)
                    .font(.system(size: 11, weight: .heavy))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.purple.opacity(0.25), in: Capsule())
                    .foregroundStyle(Color(hex: "#BF5AF2"))
                Text(batch.summary ?? "班表")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Spacer()
                Text(batch.createdDate.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            }

            if let m = batch.replaceMonth, !monthDaysToClear.isEmpty {
                Toggle(isOn: $clearMonth) {
                    Text("整月以這批為準：清掉 \(m) 另外 \(monthDaysToClear.count) 天的班（\(monthDaysToClear.map(dayLabel).joined(separator: "、"))）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: "#FF9F0A"))
                }
                .tint(Color(hex: "#FF9F0A"))
            }

            ForEach(batch.shifts, id: \.date) { s in
                row(id: s.date,
                    title: "\(dayLabel(s.date))  \(s.start)–\(s.end)" + ((s.breakMin ?? 0) > 0 ? "  休\(s.breakMin!)分" : ""),
                    detail: [s.label, s.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "・"),
                    existing: existingText(s.date),
                    destructive: false)
            }
            ForEach(batch.deletes, id: \.self) { d in
                row(id: "del:" + d,
                    title: "清掉 \(dayLabel(d)) 的班",
                    detail: "",
                    existing: existingText(d),
                    destructive: true)
            }

            HStack(spacing: 10) {
                Button {
                    confirmDiscard = true
                } label: {
                    Text("整批不要")
                        .font(.system(size: 14, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                }
                Button {
                    apply()
                } label: {
                    Text("✅ 確認寫入 \(checkedCount) 項")
                        .font(.system(size: 14, weight: .heavy))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(checkedCount > 0 ? Color(hex: "#30D158") : .gray.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.black)
                }
                .disabled(checkedCount == 0)
            }
        }
        .padding(14)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
        .confirmationDialog("不要這批班表？", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("整批不要", role: .destructive) {
                AIBridgeSync.shared.finish(batch.id)
                AIBridgeSync.shared.uploadSnapshotQuietly(state: vm.state)
                vm.showToast("已略過 \(batch.sourceName) 送來的班表")
            }
        } message: {
            Text("班表不會有任何改變。")
        }
    }

    private func row(id: String, title: String, detail: String, existing: String, destructive: Bool) -> some View {
        let on = !unchecked.contains(id)
        return Button {
            if on { unchecked.insert(id) } else { unchecked.remove(id) }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .foregroundStyle(on ? Color(hex: destructive ? "#FF453A" : "#0A84FF") : .white.opacity(0.4))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(destructive ? Color(hex: "#FF453A") : .white)
                    if !detail.isEmpty {
                        Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                    }
                    Text(existing).font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
                }
                Spacer()
            }
            .padding(8)
            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func apply() {
        let rows = batch.shifts.map {
            ExtractedShiftRow(date: $0.date, startTime: $0.start, endTime: $0.end, breakMin: $0.breakMin ?? 0,
                              shiftLabel: $0.label ?? "", note: $0.note ?? "", checked: !unchecked.contains($0.date))
        }
        let deletes = batch.deletes.filter { !unchecked.contains("del:" + $0) }
        // 整月覆蓋：只清掉那個月「這批沒列到」的天，列到的天照常覆寫（保留原本記的加班）
        let cleared = (batch.replaceMonth != nil && clearMonth) ? monthDaysToClear : []
        for d in cleared + deletes { vm.state.shifts.removeValue(forKey: d) }
        let written = vm.applyImportedRows(rows, clearMonthPrefix: nil, defaultBreakMin: 0, notePrefix: "\(batch.sourceName)：")
        vm.save()   // 存檔＋照舊重排起床鬧鐘／提醒
        AIBridgeSync.shared.finish(batch.id)
        AIBridgeSync.shared.uploadSnapshotQuietly(state: vm.state)
        HapticsManager.shared.success()
        var parts: [String] = []
        if written > 0 { parts.append("寫入 \(written) 天") }
        if !(cleared + deletes).isEmpty { parts.append("清掉 \((cleared + deletes).count) 天") }
        vm.showToast("🎉 已\(parts.joined(separator: "、"))班表", style: .success)
    }
}
