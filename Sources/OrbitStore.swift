import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import ApplicationServices

final class OrbitStore: ObservableObject {
    static let shared = OrbitStore()

    @Published var pinnedApps: [PinnedAppItem] = []
    @Published var timedApps: [TimedAppItem] = []
    @Published var runningBundleIDs: Set<String> = []
    @Published var appBadges: [String: String] = [:]
    @Published var hasAccessibilityPermission: Bool = AXIsProcessTrusted()
    @Published var now: Date = Date()

    // 悬停与展开状态
    @Published var hoverDelaySeconds: Double = UserDefaults.standard.object(forKey: "OrbitDock_HoverDelay") as? Double ?? 0.3 {
        didSet { UserDefaults.standard.set(hoverDelaySeconds, forKey: "OrbitDock_HoverDelay") }
    }
    @Published var ballAlwaysOnTop: Bool = UserDefaults.standard.object(forKey: "OrbitDock_BallAlwaysOnTop") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(ballAlwaysOnTop, forKey: "OrbitDock_BallAlwaysOnTop")
            OrbitWindowController.shared.applyBallWindowLevel()
        }
    }
    @Published var ringColorHex: String = UserDefaults.standard.string(forKey: "OrbitDock_RingColorHex") ?? "#0A84FF" {
        didSet {
            UserDefaults.standard.set(ringColorHex, forKey: "OrbitDock_RingColorHex")
        }
    }

    var ringColor: Color {
        Self.color(fromHex: ringColorHex)
    }

    func setRingColor(_ color: Color) {
        if let nsColor = NSColor(color).usingColorSpace(.sRGB) {
            let r = Int(round(nsColor.redComponent * 255))
            let g = Int(round(nsColor.greenComponent * 255))
            let b = Int(round(nsColor.blueComponent * 255))
            ringColorHex = String(format: "#%02X%02X%02X", r, g, b)
        }
    }

    static func color(fromHex hex: String) -> Color {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            return .blue
        }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
    @Published var isCanvasExpanded: Bool = false
    @Published var isPinnedExpanded: Bool = false
    @Published var hoverProgress: CGFloat = 0
    @Published var isNearLeftEdge: Bool = false
    @Published var isDraggingBall: Bool = false
    @Published var draggingTimedAppId: UUID? = nil
    @Published var draggingTimedAngleDeg: CGFloat? = nil
    @Published var draggingPinnedAppId: UUID? = nil
    @Published var draggingPinnedAngleDeg: CGFloat? = nil
    @Published var hoveredAppName: String? = nil
    @Published var dockStatusMessage: String = ""

    // 窗口锚点（球心在屏幕上的绝对坐标）
    @Published var ballCenterOnScreen: NSPoint = .zero

    private let pinnedKey = "OrbitDock_PinnedAppsV1"
    private let timedKey = "OrbitDock_TimedAppsV1"
    private let ballCenterXKey = "OrbitDock_BallCenterX"
    private let ballCenterYKey = "OrbitDock_BallCenterY"

    private var tickTimer: AnyCancellable?
    private var badgeTimer: AnyCancellable?
    private var hoverTimer: Timer?
    private var hoverStartTime: Date?
    private var collapseWork: DispatchWorkItem?
    private var dragCooldownUntil: Date = .distantPast
    private var iconCache: [String: NSImage] = [:]

    private init() {
        loadData()
        refreshRunningApps()
        setupWorkspaceObservers()
        startTicker()
        startBadgePolling()
    }

    deinit {
        hoverTimer?.invalidate()
        collapseWork?.cancel()
    }

    // MARK: - 图标与运行状态

    func icon(for appPath: String) -> NSImage {
        if let cached = iconCache[appPath] {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: appPath)
        img.size = NSSize(width: 64, height: 64)
        iconCache[appPath] = img
        return img
    }

    func isRunning(bundleID: String) -> Bool {
        !bundleID.isEmpty && runningBundleIDs.contains(bundleID)
    }

    // MARK: - 未读消息角标读取（微信 / Telegram / QQ / 邮件等）

    func badge(for appPath: String, name: String) -> String? {
        let normalizedPath = URL(fileURLWithPath: appPath).standardizedFileURL.path
        if let b = appBadges[normalizedPath], !b.isEmpty {
            return b
        }
        if let b = appBadges[name.lowercased()], !b.isEmpty {
            return b
        }
        return nil
    }

    var hasAnyUnreadBadge: Bool {
        for item in pinnedApps {
            if badge(for: item.appPath, name: item.name) != nil { return true }
        }
        for item in timedApps {
            if badge(for: item.appPath, name: item.name) != nil { return true }
        }
        return false
    }

    func requestAccessibilityPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(opts)
        hasAccessibilityPermission = trusted
        if !trusted, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        } else {
            refreshDockBadges()
        }
    }

    private func startBadgePolling() {
        refreshDockBadges()
        badgeTimer = Timer.publish(every: 2.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.refreshDockBadges()
            }
    }

    func refreshDockBadges() {
        let trusted = AXIsProcessTrusted()
        if hasAccessibilityPermission != trusted {
            hasAccessibilityPermission = trusted
        }
        guard trusted else {
            if !appBadges.isEmpty { appBadges = [:] }
            return
        }
        guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return
        }

        let dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dockElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return
        }

        var nextBadges: [String: String] = [:]

        for child in children {
            var roleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXRoleAttribute as CFString, &roleRef)
            guard (roleRef as? String) == (kAXListRole as String) else { continue }

            var dockItemsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(child, kAXChildrenAttribute as CFString, &dockItemsRef) == .success,
                  let dockItems = dockItemsRef as? [AXUIElement] else { continue }

            for item in dockItems {
                var statusRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &statusRef) == .success,
                      let rawLabel = statusRef as? String else { continue }
                let label = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !label.isEmpty else { continue }

                var urlRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &urlRef) == .success,
                   let appURL = urlRef as? URL {
                    nextBadges[appURL.standardizedFileURL.path] = label
                }

                var titleRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleRef) == .success,
                   let title = titleRef as? String, !title.isEmpty {
                    nextBadges[title.lowercased()] = label
                }
            }
        }

        if appBadges != nextBadges {
            appBadges = nextBadges
        }
    }

    func refreshRunningApps() {
        let ids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { $0.bundleIdentifier }
        runningBundleIDs = Set(ids)
    }

    private func setupWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification
        ] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refreshRunningApps()
            }
        }
    }

    private func startTicker() {
        tickTimer = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in
                guard let self = self else { return }
                self.now = date
                let beforeCount = self.timedApps.count
                if self.timedApps.contains(where: { !$0.isUnlimited && $0.expiresAt <= date }) {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        self.timedApps.removeAll { !$0.isUnlimited && $0.expiresAt <= date }
                    }
                    if self.timedApps.count != beforeCount {
                        self.saveData()
                        OrbitWindowController.shared.syncWindowFrameToOrbit()
                    }
                }
            }
    }

    // MARK: - 一键跨桌面直达切换 / 启动 App

    func activateOrLaunch(bundleID: String, appPath: String) {
        // 1. 优先尝试直接激活已经运行的应用（自动跨桌面切换）
        if !bundleID.isEmpty,
           let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            if running.isHidden {
                running.unhide()
            }
            running.activate(options: .activateAllWindows)
            // 同时通过 openApplication 触发 macOS 跨桌面跳转到主窗口（特别是全屏 Space 或最小化窗口）
            let url = URL(fileURLWithPath: appPath)
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
        } else {
            // 2. 未运行则直接启动
            let url = URL(fileURLWithPath: appPath)
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
        }

        // 点击常驻 App 后优雅收起内层
        if isPinnedExpanded {
            collapsePinnedLayer()
        }
    }

    // MARK: - 常驻 App 管理

    func addPinnedApp(from info: InstalledAppInfo) {
        guard !pinnedApps.contains(where: { $0.appPath == info.appPath }) else { return }
        pinnedApps.append(
            PinnedAppItem(bundleIdentifier: info.bundleIdentifier, name: info.name, appPath: info.appPath)
        )
        saveData()
    }

    func removePinnedApp(id: UUID) {
        pinnedApps.removeAll { $0.id == id }
        saveData()
    }

    func movePinnedApp(id: UUID, direction: Int) {
        guard let idx = pinnedApps.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < pinnedApps.count else { return }
        pinnedApps.swapAt(idx, target)
        saveData()
    }

    func setPinnedAppAngle(id: UUID, angleDeg: Double) {
        guard let idx = pinnedApps.firstIndex(where: { $0.id == id }) else { return }
        pinnedApps[idx].customAngleDeg = min(max(angleDeg, -78.0), 78.0)
    }

    func movePinnedApp(id: UUID, toIndex targetIndex: Int) {
        guard let idx = pinnedApps.firstIndex(where: { $0.id == id }) else { return }
        let clamped = min(max(targetIndex, 0), pinnedApps.count - 1)
        guard idx != clamped else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
            let moved = pinnedApps.remove(at: idx)
            pinnedApps.insert(moved, at: clamped)
        }
    }

    func persistAfterPinnedDrag() {
        draggingPinnedAppId = nil
        draggingPinnedAngleDeg = nil
        saveData()
    }

    func pickAppFromFinder(forTimedMinutes minutes: Int? = nil) {
        let panel = NSOpenPanel()
        panel.title = minutes == nil ? "选择要加入「常驻 App」的软件" : "选择要加入「限时任务」的软件"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)

        if panel.runModal() == .OK {
            for url in panel.urls {
                let info = appInfo(from: url)
                if let mins = minutes {
                    addTimedApp(from: info, minutes: mins)
                } else {
                    addPinnedApp(from: info)
                }
            }
        }
    }

    // MARK: - 限时常显任务 App 管理

    func addTimedApp(from info: InstalledAppInfo, minutes: Int) {
        let unlimited = minutes <= 0
        let secs = unlimited ? 0 : TimeInterval(max(1, minutes) * 60)
        let expiry = unlimited ? Date.distantFuture : Date().addingTimeInterval(secs)
        if let idx = timedApps.firstIndex(where: { $0.appPath == info.appPath }) {
            timedApps[idx].durationSeconds = secs
            timedApps[idx].expiresAt = expiry
            timedApps[idx].isUnlimited = unlimited
        } else {
            timedApps.append(
                TimedAppItem(
                    bundleIdentifier: info.bundleIdentifier,
                    name: info.name,
                    appPath: info.appPath,
                    durationSeconds: secs,
                    expiresAt: expiry,
                    isUnlimited: unlimited
                )
            )
        }
        saveData()
        OrbitWindowController.shared.syncWindowFrameToOrbit()
    }

    func setUnlimitedTimedApp(id: UUID) {
        guard let idx = timedApps.firstIndex(where: { $0.id == id }) else { return }
        timedApps[idx].isUnlimited = true
        timedApps[idx].expiresAt = Date.distantFuture
        timedApps[idx].durationSeconds = 0
        saveData()
    }

    func extendTimedApp(id: UUID, extraMinutes: Int) {
        guard let idx = timedApps.firstIndex(where: { $0.id == id }) else { return }
        let extra = TimeInterval(extraMinutes * 60)
        if timedApps[idx].isUnlimited {
            timedApps[idx].isUnlimited = false
            timedApps[idx].durationSeconds = extra
            timedApps[idx].expiresAt = Date().addingTimeInterval(extra)
        } else {
            timedApps[idx].expiresAt = max(Date(), timedApps[idx].expiresAt).addingTimeInterval(extra)
            timedApps[idx].durationSeconds = max(timedApps[idx].durationSeconds, timedApps[idx].remainingSeconds)
        }
        saveData()
    }

    func moveTimedApp(id: UUID, direction: Int) {
        guard let idx = timedApps.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < timedApps.count else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.72)) {
            timedApps.swapAt(idx, target)
        }
        saveData()
    }

    func setTimedAppAngle(id: UUID, angleDeg: Double) {
        guard let idx = timedApps.firstIndex(where: { $0.id == id }) else { return }
        timedApps[idx].customAngleDeg = min(max(angleDeg, -76.0), 76.0)
    }

    func moveTimedApp(id: UUID, toIndex targetIndex: Int) {
        guard let idx = timedApps.firstIndex(where: { $0.id == id }) else { return }
        let clamped = min(max(targetIndex, 0), timedApps.count - 1)
        guard idx != clamped else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
            let moved = timedApps.remove(at: idx)
            timedApps.insert(moved, at: clamped)
        }
    }

    func persistAfterTimedDrag() {
        draggingTimedAppId = nil
        draggingTimedAngleDeg = nil
        saveData()
    }

    func removeTimedApp(id: UUID) {
        withAnimation(.easeInOut(duration: 0.2)) {
            timedApps.removeAll { $0.id == id }
        }
        saveData()
        OrbitWindowController.shared.syncWindowFrameToOrbit()
    }

    func clearAllTimedApps() {
        withAnimation(.easeInOut(duration: 0.2)) {
            timedApps.removeAll()
        }
        saveData()
        OrbitWindowController.shared.syncWindowFrameToOrbit()
    }

    func formatRemainingShort(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        if s >= 3600 {
            let h = s / 3600
            let m = (s % 3600) / 60
            return m > 0 ? "\(h)h\(m)m" : "\(h)h"
        } else if s >= 60 {
            return "\(s / 60)m"
        } else {
            return "\(s)s"
        }
    }

    // MARK: - 扫描本机与正在运行的 App

    func fetchCandidateApps() -> [InstalledAppInfo] {
        var byPath: [String: InstalledAppInfo] = [:]

        // 1. 正在运行的常规 App（排在最前）
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let url = app.bundleURL else { continue }
            let path = url.path
            if url.lastPathComponent == "OrbitDock.app" { continue }
            let info = InstalledAppInfo(
                bundleIdentifier: app.bundleIdentifier ?? "",
                name: app.localizedName ?? url.deletingPathExtension().lastPathComponent,
                appPath: path,
                isRunning: true
            )
            byPath[path] = info
        }

        // 2. 扫描 /Applications 与 /System/Applications
        let searchDirs = ["/Applications", "/System/Applications"]
        let fm = FileManager.default
        for dir in searchDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                if item == "OrbitDock.app" { continue }
                let fullPath = (dir as NSString).appendingPathComponent(item)
                if byPath[fullPath] != nil { continue }
                let url = URL(fileURLWithPath: fullPath)
                byPath[fullPath] = appInfo(from: url)
            }
        }

        return byPath.values.sorted { lhs, rhs in
            if lhs.isRunning != rhs.isRunning { return lhs.isRunning }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func appInfo(from url: URL) -> InstalledAppInfo {
        let bundle = Bundle(url: url)
        let bid = bundle?.bundleIdentifier ?? ""
        let displayName = FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "")
        return InstalledAppInfo(
            bundleIdentifier: bid,
            name: displayName,
            appPath: url.path,
            isRunning: isRunning(bundleID: bid)
        )
    }

    // MARK: - 0.3 秒悬停展开 / 收起控制

    func handleCoreHover(_ hovering: Bool) {
        if isDraggingBall { return }
        if hovering {
            if Date() < dragCooldownUntil { return }
            cancelCollapse()
            if !isPinnedExpanded {
                startHoverCharge()
            }
        } else {
            stopHoverCharge()
            if isPinnedExpanded {
                scheduleCollapse()
            }
        }
    }

    func handleOrbitAreaHover(_ hovering: Bool) {
        if hovering {
            cancelCollapse()
        } else if isPinnedExpanded {
            scheduleCollapse()
        }
    }

    private func startHoverCharge() {
        stopHoverCharge()
        let delay = max(0.08, hoverDelaySeconds)
        hoverStartTime = Date()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self = self, let start = self.hoverStartTime, !self.isDraggingBall else {
                t.invalidate()
                return
            }
            let elapsed = Date().timeIntervalSince(start)
            let p = min(1.0, CGFloat(elapsed / delay))
            self.hoverProgress = p
            if p >= 1.0 {
                t.invalidate()
                self.hoverTimer = nil
                self.hoverStartTime = nil
                self.expandPinnedLayer()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    private func stopHoverCharge() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        hoverStartTime = nil
        if !isPinnedExpanded {
            hoverProgress = 0
        }
    }

    func expandPinnedLayer() {
        guard !isPinnedExpanded && !isCanvasExpanded else { return }
        cancelCollapse()
        hoverProgress = 1.0
        // 第一步：在同一个 CATransaction 中无动画切换画布尺寸并强制布局，确保球心纹丝不动
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        isCanvasExpanded = true
        OrbitWindowController.shared.syncWindowFrameToOrbit()
        OrbitWindowController.shared.ballWindow?.contentView?.layoutSubtreeIfNeeded()
        CATransaction.commit()

        // 第二步：下一帧再触发内圈常驻 App 的弹簧弹出动画
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isCanvasExpanded else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                self.isPinnedExpanded = true
            }
        }
    }

    func scheduleCollapse() {
        if draggingPinnedAppId != nil { return }
        collapseWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.collapsePinnedLayer()
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    func cancelCollapse() {
        collapseWork?.cancel()
        collapseWork = nil
    }

    func collapsePinnedLayer() {
        collapseWork?.cancel()
        collapseWork = nil
        stopHoverCharge()
        hoveredAppName = nil
        guard isPinnedExpanded || isCanvasExpanded else { return }

        withAnimation(.easeInOut(duration: 0.18)) {
            isPinnedExpanded = false
            hoverProgress = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) { [weak self] in
            guard let self = self, !self.isPinnedExpanded, self.isCanvasExpanded else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.isCanvasExpanded = false
            OrbitWindowController.shared.syncWindowFrameToOrbit()
            OrbitWindowController.shared.ballWindow?.contentView?.layoutSubtreeIfNeeded()
            CATransaction.commit()
        }
    }

    func markDragEnded() {
        dragCooldownUntil = Date().addingTimeInterval(0.35)
    }

    // MARK: - 系统程序坞（Dock）一键隐藏 / 恢复

    func hideSystemDockCompletely() {
        runShell("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "true"])
        runShell("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-delay", "-float", "1000"])
        runShell("/usr/bin/killall", ["Dock"])
        dockStatusMessage = "已彻底隐藏系统程序坞（随时可一键恢复）"
    }

    func restoreSystemDock() {
        runShell("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-delay"])
        runShell("/usr/bin/defaults", ["write", "com.apple.dock", "autohide", "-bool", "false"])
        runShell("/usr/bin/killall", ["Dock"])
        dockStatusMessage = "已恢复 macOS 默认程序坞"
    }

    private func runShell(_ path: String, _ args: [String]) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        try? proc.run()
        proc.waitUntilExit()
    }

    // MARK: - 持久化

    func saveBallCenter(_ center: NSPoint) {
        ballCenterOnScreen = center
        UserDefaults.standard.set(Double(center.x), forKey: ballCenterXKey)
        UserDefaults.standard.set(Double(center.y), forKey: ballCenterYKey)
    }

    func savedBallCenter() -> NSPoint? {
        guard UserDefaults.standard.object(forKey: ballCenterXKey) != nil,
              UserDefaults.standard.object(forKey: ballCenterYKey) != nil else {
            return nil
        }
        return NSPoint(
            x: UserDefaults.standard.double(forKey: ballCenterXKey),
            y: UserDefaults.standard.double(forKey: ballCenterYKey)
        )
    }

    private func saveData() {
        if let d1 = try? JSONEncoder().encode(pinnedApps) {
            UserDefaults.standard.set(d1, forKey: pinnedKey)
        }
        if let d2 = try? JSONEncoder().encode(timedApps) {
            UserDefaults.standard.set(d2, forKey: timedKey)
        }
    }

    private func loadData() {
        if let d1 = UserDefaults.standard.data(forKey: pinnedKey),
           let decoded = try? JSONDecoder().decode([PinnedAppItem].self, from: d1) {
            pinnedApps = decoded
        } else {
            // 首次启动预置常用系统 App，开箱即用
            let defaults = [
                "/System/Library/CoreServices/Finder.app",
                "/Applications/Safari.app",
                "/System/Applications/Notes.app",
                "/System/Applications/Reminders.app",
                "/Applications/Focused.app"
            ]
            pinnedApps = defaults.compactMap { path in
                guard FileManager.default.fileExists(atPath: path) else { return nil }
                let info = appInfo(from: URL(fileURLWithPath: path))
                return PinnedAppItem(bundleIdentifier: info.bundleIdentifier, name: info.name, appPath: info.appPath)
            }
            saveData()
        }

        if let d2 = UserDefaults.standard.data(forKey: timedKey),
           let decoded = try? JSONDecoder().decode([TimedAppItem].self, from: d2) {
            timedApps = decoded.filter { !$0.isExpired }
        }
    }
}
