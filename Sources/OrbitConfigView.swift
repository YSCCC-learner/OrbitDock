import SwiftUI
import AppKit

final class OrbitConfigViewModel: ObservableObject {
    @Published var selectedTab: Int = 0 // 0: 限时任务, 1: 常驻App, 2: 系统程序坞设置
    @Published var searchText: String = ""
    @Published var selectedMinutes: Int = 30
    @Published var customMinutesText: String = "45"
    @Published var candidates: [InstalledAppInfo] = []

    func reloadCandidates() {
        candidates = OrbitStore.shared.fetchCandidateApps()
    }

    var filteredCandidates: [InstalledAppInfo] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return candidates }
        return candidates.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }
}

struct OrbitConfigView: View {
    @ObservedObject var store = OrbitStore.shared
    @StateObject private var vm = OrbitConfigViewModel()

    var body: some View {
        VStack(spacing: 12) {
            Picker("", selection: $vm.selectedTab) {
                Text("外圈 · 限时任务").tag(0)
                Text("内圈 · 常驻 App").tag(1)
                Text("程序坞与设置").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.top, 10)

            if vm.selectedTab == 0 {
                timedAppsTab
            } else if vm.selectedTab == 1 {
                pinnedAppsTab
            } else {
                settingsTab
            }
        }
        .frame(width: 420, height: 540)
        .onAppear { vm.reloadCandidates() }
    }

    // MARK: - 标签 1：外圈限时常显任务 App

    private var timedAppsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 当前生效中的限时 App
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("当前外圈常显（\(store.timedApps.count)）")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    if !store.timedApps.isEmpty {
                        Button("全部收起") { store.clearAllTimedApps() }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundColor(.red)
                    }
                }

                if store.timedApps.isEmpty {
                    Text("暂无限时任务 App。在下方选好时长并点任意软件，它就会围绕悬浮球常驻显示，到期自动收起。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.04))
                        .cornerRadius(8)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(store.timedApps.enumerated()), id: \.element.id) { idx, item in
                                HStack(spacing: 6) {
                                    Image(nsImage: store.icon(for: item.appPath))
                                        .resizable()
                                        .frame(width: 22, height: 22)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.name)
                                            .font(.system(size: 11, weight: .semibold))
                                            .lineLimit(1)
                                        Text(item.isUnlimited ? "∞ 无限" : "剩 \(store.formatRemainingShort(item.remainingSeconds))")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(.orange)
                                    }
                                    if !item.isUnlimited {
                                        Button("+15m") {
                                            store.extendTimedApp(id: item.id, extraMinutes: 15)
                                        }
                                        .font(.system(size: 9, weight: .semibold))
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }

                                    Button(action: { store.moveTimedApp(id: item.id, direction: -1) }) {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 10, weight: .semibold))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == 0)

                                    Button(action: { store.moveTimedApp(id: item.id, direction: 1) }) {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10, weight: .semibold))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == store.timedApps.count - 1)

                                    Button(action: { store.removeTimedApp(id: item.id) }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(10)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)

            // 限时时长选择条
            VStack(alignment: .leading, spacing: 6) {
                Text("添加限时时长")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                HStack(spacing: 5) {
                    ForEach([(15, "15分"), (30, "30分"), (60, "1小时"), (120, "2小时"), (0, "无限")], id: \.0) { mins, label in
                        Button(action: { vm.selectedMinutes = mins }) {
                            Text(label)
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(vm.selectedMinutes == mins ? Color.orange : Color.primary.opacity(0.08))
                                .foregroundColor(vm.selectedMinutes == mins ? .white : .primary)
                                .cornerRadius(7)
                        }
                        .buttonStyle(.plain)
                    }

                    TextField("分", text: $vm.customMinutesText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 40)
                        .onSubmit {
                            if let v = Int(vm.customMinutesText), v > 0 { vm.selectedMinutes = v }
                        }
                    Button("自定义") {
                        if let v = Int(vm.customMinutesText), v > 0 { vm.selectedMinutes = v }
                    }
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)

            Divider().padding(.horizontal, 14)

            // 搜索 & 添加应用列表
            HStack(spacing: 8) {
                TextField("搜索本机 App（运行中的排最前）...", text: $vm.searchText)
                    .textFieldStyle(.roundedBorder)
                Button("自选 App") {
                    store.pickAppFromFinder(forTimedMinutes: vm.selectedMinutes)
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 14)

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(vm.filteredCandidates) { info in
                        let alreadyTimed = store.timedApps.contains(where: { $0.appPath == info.appPath })
                        HStack(spacing: 10) {
                            Image(nsImage: store.icon(for: info.appPath))
                                .resizable()
                                .frame(width: 26, height: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(info.name)
                                        .font(.system(size: 12, weight: .medium))
                                    if info.isRunning {
                                        Text("运行中")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundColor(.green)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.green.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(info.appPath)
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            let actionLabel: String = {
                                if vm.selectedMinutes == 0 {
                                    return alreadyTimed ? "设为无限" : "+ 无限常显"
                                }
                                return alreadyTimed ? "重置 \(vm.selectedMinutes)分" : "+ 限时 \(vm.selectedMinutes)分"
                            }()
                            Button(actionLabel) {
                                store.addTimedApp(from: info, minutes: vm.selectedMinutes)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(alreadyTimed ? .blue : .orange)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.035))
                        .cornerRadius(8)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        }
    }

    // MARK: - 标签 2：内圈常驻 App（悬停 0.3 秒展开）

    private var pinnedAppsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("已设常驻 App（\(store.pinnedApps.count)）· 悬停 \(String(format: "%.1f", store.hoverDelaySeconds))s 展开")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button("从访达添加") {
                        store.pickAppFromFinder(forTimedMinutes: nil)
                    }
                    .controlSize(.small)
                }

                if store.pinnedApps.isEmpty {
                    Text("还没有常驻 App，从下方点击添加即可。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(Array(store.pinnedApps.enumerated()), id: \.element.id) { idx, item in
                                HStack(spacing: 8) {
                                    Image(nsImage: store.icon(for: item.appPath))
                                        .resizable()
                                        .frame(width: 22, height: 22)
                                    Text(item.name)
                                        .font(.system(size: 12, weight: .medium))
                                    Spacer()
                                    Button(action: { store.movePinnedApp(id: item.id, direction: -1) }) {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == 0)

                                    Button(action: { store.movePinnedApp(id: item.id, direction: 1) }) {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(idx == store.pinnedApps.count - 1)

                                    Button(action: { store.removePinnedApp(id: item.id) }) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.blue.opacity(0.08))
                                .cornerRadius(7)
                            }
                        }
                    }
                    .frame(maxHeight: 150)
                }
            }
            .padding(.horizontal, 14)

            Divider().padding(.horizontal, 14)

            TextField("搜索并添加常驻 App...", text: $vm.searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 14)

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(vm.filteredCandidates) { info in
                        let isPinned = store.pinnedApps.contains(where: { $0.appPath == info.appPath })
                        HStack(spacing: 10) {
                            Image(nsImage: store.icon(for: info.appPath))
                                .resizable()
                                .frame(width: 24, height: 24)
                            Text(info.name)
                                .font(.system(size: 12, weight: .medium))
                            Spacer()
                            if isPinned {
                                Text("已常驻")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            } else {
                                Button("加入常驻") {
                                    store.addPinnedApp(from: info)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.035))
                        .cornerRadius(8)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        }
    }

    // MARK: - 标签 3：系统程序坞隐藏 / 恢复 & 悬停延迟设置

    private var settingsTab: some View {
        VStack(spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("悬浮球显示层级")
                    .font(.system(size: 13, weight: .bold))
                Picker("", selection: $store.ballAlwaysOnTop) {
                    Text("在所有 App 之上").tag(true)
                    Text("仅在桌面层").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(store.ballAlwaysOnTop ? "悬浮球与双层 App 轨道始终浮在所有应用之上，随时一键切换。" : "悬浮球贴在桌面层，仅在桌面显示，不遮挡其他应用窗口。")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color.primary.opacity(0.045))
            .cornerRadius(10)

            VStack(alignment: .leading, spacing: 8) {
                Text("悬停展开常驻 App 延迟")
                    .font(.system(size: 13, weight: .bold))
                HStack {
                    Slider(value: $store.hoverDelaySeconds, in: 0.1...1.0, step: 0.1)
                    Text(String(format: "%.1f 秒", store.hoverDelaySeconds))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .frame(width: 48, alignment: .trailing)
                }

                Divider().padding(.vertical, 2)

                HStack(spacing: 10) {
                    Text("读秒圆圈颜色")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    ForEach(["#0A84FF", "#FFB800", "#34C759", "#AF52DE", "#FF3B30", "#1C1C1E"], id: \.self) { hex in
                        let isSelected = store.ringColorHex.uppercased() == hex
                        Circle()
                            .fill(OrbitStore.color(fromHex: hex))
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary, lineWidth: isSelected ? 2 : 0)
                                    .padding(-2.5)
                            )
                            .onTapGesture {
                                store.ringColorHex = hex
                            }
                    }
                    ColorPicker(
                        "",
                        selection: Binding(
                            get: { store.ringColor },
                            set: { store.setRingColor($0) }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .frame(width: 24)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.045))
            .cornerRadius(10)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("未读消息角标（微信 / Telegram / 邮件等）")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Text(store.hasAccessibilityPermission ? "已开启" : "未授权")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(store.hasAccessibilityPermission ? .green : .orange)
                }
                Text("通过 macOS 辅助功能实时同步程序坞红点数字；即使隐藏系统程序坞，也能在悬浮球图标上直接看到未读消息数。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !store.hasAccessibilityPermission {
                    Button("前往系统设置开启辅助功能权限") {
                        store.requestAccessibilityPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.045))
            .cornerRadius(10)

            VStack(alignment: .leading, spacing: 8) {
                Text("macOS 原生程序坞（Dock）控制")
                    .font(.system(size: 13, weight: .bold))
                Text("系统不允许卸载 Dock 进程，但可以将其彻底隐藏并把弹出延迟调至极大，鼠标滑到底部也不会误弹出，随时可一键无损恢复。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button("彻底隐藏系统程序坞") {
                        store.hideSystemDockCompletely()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                    Button("恢复默认程序坞") {
                        store.restoreSystemDock()
                    }
                    .buttonStyle(.bordered)
                }

                if !store.dockStatusMessage.isEmpty {
                    Text(store.dockStatusMessage)
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.045))
            .cornerRadius(10)
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
            }

            HStack {
                Text("OrbitDock · 全桌面悬浮直达切换")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("退出 OrbitDock") {
                    NSApp.terminate(nil)
                }
                .foregroundColor(.red)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }
}
