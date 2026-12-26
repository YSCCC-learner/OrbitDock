import SwiftUI
import AppKit

/// 负责管理悬浮球无边框透明窗口与配置面板窗口
final class OrbitWindowController {
    static let shared = OrbitWindowController()

    var ballWindow: OrbitFloatingWindow?
    var configWindow: NSWindow?

    private var dragStartMouse: NSPoint?
    private var dragStartBallCenter: NSPoint?
    private var didDrag: Bool = false

    private init() {}

    func setupAndShow() {
        let store = OrbitStore.shared
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let initialCenter = store.savedBallCenter() ?? NSPoint(x: screenFrame.maxX - 54, y: screenFrame.midY)
        store.ballCenterOnScreen = initialCenter
        store.isNearLeftEdge = initialCenter.x < screenFrame.midX

        let win = OrbitFloatingWindow(
            contentRect: NSRect(x: initialCenter.x - 40, y: initialCenter.y - 40, width: 80, height: 80),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = false
        win.acceptsMouseMovedEvents = true
        win.contentView = NSHostingView(rootView: OrbitBallView())
        self.ballWindow = win
        applyBallWindowLevel()
        win.orderFrontRegardless()
        syncWindowFrameToOrbit()
    }

    func applyBallWindowLevel() {
        guard let win = ballWindow else { return }
        let alwaysOnTop = OrbitStore.shared.ballAlwaysOnTop
        let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        win.level = alwaysOnTop ? .floating : desktopLevel
        win.collectionBehavior = alwaysOnTop
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            : [.canJoinAllSpaces, .stationary, .ignoresCycle]
    }

    /// 根据当前是否有「限时常显 App」或「画布已展开」，计算所需画布尺寸并保持球心纹丝不动
    func currentCanvasLayout() -> (size: NSSize, anchorInCanvas: CGPoint) {
        let store = OrbitStore.shared
        let hasTimed = !store.timedApps.isEmpty
        let canvasExpanded = store.isCanvasExpanded
        let nearLeft = store.isNearLeftEdge

        if canvasExpanded && hasTimed {
            let w: CGFloat = 310
            let h: CGFloat = 350
            let ax: CGFloat = nearLeft ? 48 : (w - 48)
            return (NSSize(width: w, height: h), CGPoint(x: ax, y: h / 2))
        } else if canvasExpanded {
            let w: CGFloat = 250
            let h: CGFloat = 290
            let ax: CGFloat = nearLeft ? 48 : (w - 48)
            return (NSSize(width: w, height: h), CGPoint(x: ax, y: h / 2))
        } else if hasTimed {
            let w: CGFloat = 230
            let h: CGFloat = 270
            let ax: CGFloat = nearLeft ? 48 : (w - 48)
            return (NSSize(width: w, height: h), CGPoint(x: ax, y: h / 2))
        } else {
            return (NSSize(width: 80, height: 80), CGPoint(x: 40, y: 40))
        }
    }

    func syncWindowFrameToOrbit() {
        let layout = currentCanvasLayout()
        applyCanvasFrame(size: layout.size, anchorInCanvas: layout.anchorInCanvas)
    }

    private func applyCanvasFrame(size: NSSize, anchorInCanvas: CGPoint) {
        guard let win = ballWindow else { return }
        let center = OrbitStore.shared.ballCenterOnScreen
        let newOrigin = NSPoint(
            x: center.x - anchorInCanvas.x,
            y: center.y - (size.height - anchorInCanvas.y)
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        win.setFrame(NSRect(origin: newOrigin, size: size), display: true, animate: false)
        CATransaction.commit()
    }

    // MARK: - 悬浮球拖拽

    func handleDragChanged() {
        let store = OrbitStore.shared
        let mouse = NSEvent.mouseLocation
        if dragStartMouse == nil {
            dragStartMouse = mouse
            dragStartBallCenter = store.ballCenterOnScreen
            didDrag = false
            store.isDraggingBall = true
            if store.isPinnedExpanded || store.isCanvasExpanded {
                store.isPinnedExpanded = false
                store.isCanvasExpanded = false
                store.hoverProgress = 0
                syncWindowFrameToOrbit()
            }
            return
        }
        let dx = mouse.x - dragStartMouse!.x
        let dy = mouse.y - dragStartMouse!.y
        if hypot(dx, dy) > 3 {
            didDrag = true
        }
        guard let startCenter = dragStartBallCenter else { return }
        var nextCenter = NSPoint(x: startCenter.x + dx, y: startCenter.y + dy)
        if let screen = ballWindow?.screen ?? NSScreen.main {
            let vf = screen.visibleFrame
            nextCenter.x = min(max(nextCenter.x, vf.minX + 32), vf.maxX - 32)
            nextCenter.y = min(max(nextCenter.y, vf.minY + 32), vf.maxY - 32)
            store.isNearLeftEdge = nextCenter.x < vf.midX
        }
        store.ballCenterOnScreen = nextCenter
        syncWindowFrameToOrbit()
    }

    func handleDragEnded() {
        let store = OrbitStore.shared
        let wasDrag = didDrag
        dragStartMouse = nil
        dragStartBallCenter = nil
        didDrag = false
        store.isDraggingBall = false
        store.markDragEnded()

        if wasDrag {
            store.saveBallCenter(store.ballCenterOnScreen)
        } else {
            toggleConfigPanel()
        }
    }

    // MARK: - 配置管理面板

    func toggleConfigPanel() {
        if let existing = configWindow, existing.isVisible {
            existing.orderOut(nil)
            return
        }
        showConfigPanel()
    }

    func showConfigPanel() {
        if configWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 540),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.title = "OrbitDock · 双层悬浮程序坞"
            win.titlebarAppearsTransparent = true
            win.isReleasedWhenClosed = false
            win.level = .floating
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            win.contentView = NSHostingView(rootView: OrbitConfigView())
            win.center()
            configWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        configWindow?.makeKeyAndOrderFront(nil)
    }
}

class OrbitFloatingWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - 双层半圆弧形悬浮球视图
struct OrbitBallView: View {
    @ObservedObject var store = OrbitStore.shared

    var body: some View {
        let layout = OrbitWindowController.shared.currentCanvasLayout()
        let canvasW = layout.size.width
        let canvasH = layout.size.height
        let anchor = layout.anchorInCanvas
        let hasTimed = !store.timedApps.isEmpty
        let dir: CGFloat = store.isNearLeftEdge ? 1.0 : -1.0

        // 内圈（悬停 0.3s 展开常驻 App）半径；外圈（限时任务 App 常驻）半径
        let pinnedRadius: CGFloat = hasTimed ? 84 : 92
        let timedRadius: CGFloat = store.isPinnedExpanded ? 152 : 88

        ZStack {
            // 1. 外圈 · 限时常显任务 App（使用 .offset 保持各自精准 60×68 热区，绝不互相遮挡悬停事件）
            if hasTimed {
                ForEach(Array(store.timedApps.enumerated()), id: \.element.id) { idx, item in
                    let pos = arcPosition(
                        index: idx,
                        count: store.timedApps.count,
                        center: anchor,
                        radius: timedRadius,
                        direction: dir,
                        maxHalfAngleDeg: store.timedApps.count <= 3 ? 52 : 76
                    )
                    TimedAppOrbNode(item: item)
                        .offset(x: pos.x - canvasW / 2, y: pos.y - canvasH / 2)
                        .animation(.spring(response: 0.34, dampingFraction: 0.74), value: store.isPinnedExpanded)
                        .animation(.spring(response: 0.34, dampingFraction: 0.74), value: store.timedApps.count)
                }
            }

            // 2. 内圈 · 常驻 App（使用 .offset 保持各自精准 56×56 热区，每个图标都能独立响应悬停放大）
            ForEach(Array(store.pinnedApps.enumerated()), id: \.element.id) { idx, item in
                let targetPos = arcPosition(
                    index: idx,
                    count: store.pinnedApps.count,
                    center: anchor,
                    radius: pinnedRadius,
                    direction: dir,
                    maxHalfAngleDeg: store.pinnedApps.count <= 3 ? 52 : 78
                )
                let currentPos = store.isPinnedExpanded ? targetPos : anchor
                PinnedAppOrbNode(item: item)
                    .scaleEffect(store.isPinnedExpanded ? 1.0 : 0.15)
                    .opacity(store.isPinnedExpanded ? 1.0 : 0.0)
                    .offset(x: currentPos.x - canvasW / 2, y: currentPos.y - canvasH / 2)
                    .animation(
                        store.isPinnedExpanded
                            ? .spring(response: 0.32, dampingFraction: 0.70).delay(Double(idx) * 0.025)
                            : .easeIn(duration: 0.16),
                        value: store.isPinnedExpanded
                    )
                    .allowsHitTesting(store.isPinnedExpanded)
            }

            // 悬停 App 名称小标签
            if let tip = store.hoveredAppName {
                Text(tip)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.78))
                    .clipShape(Capsule())
                    .offset(x: anchor.x - canvasW / 2, y: max(18, anchor.y - 44) - canvasH / 2)
                    .allowsHitTesting(false)
            }

            // 3. 中心悬浮球（使用 .offset 保持精准 66×66 热区，禁止坐标隐式动画杜绝闪现）
            coreBallView
                .offset(x: anchor.x - canvasW / 2, y: anchor.y - canvasH / 2)
                .transaction { $0.animation = nil }
        }
        .frame(width: canvasW, height: canvasH)
    }

    private var coreBallView: some View {
        ZStack {
            // 白底黑色极简球体
            Circle()
                .fill(Color.white)
                .frame(width: 50, height: 50)
                .shadow(color: Color.black.opacity(0.18), radius: 5, x: 0, y: 2)

            Circle()
                .stroke(
                    store.isDraggingBall ? Color.blue.opacity(0.75) : Color.black.opacity(0.14),
                    lineWidth: store.isDraggingBall ? 2.0 : 1.2
                )
                .frame(width: 50, height: 50)

            // 0.3 秒悬停蓄力环（默认蓝色，支持自定义颜色）
            if store.hoverProgress > 0 && !store.isDraggingBall {
                Circle()
                    .trim(from: 0, to: store.hoverProgress)
                    .stroke(
                        store.ringColor,
                        style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 56, height: 56)
                    .transaction { $0.animation = nil }
            }

            Image(systemName: store.isPinnedExpanded ? "circle.hexagongrid.fill" : "square.grid.2x2.fill")
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(.black)

            // 若有正在进行的任务限时 App，右上角显示暖黄色数量角标
            if !store.timedApps.isEmpty {
                Text("\(store.timedApps.count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                    .frame(width: 17, height: 17)
                    .background(Color(red: 1.0, green: 0.80, blue: 0.22))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.2))
                    .offset(x: 18, y: -18)
            }

            // 若微信 / Telegram / 邮件等有未读消息，中心球左上角显示红点提醒
            if store.hasAnyUnreadBadge {
                Circle()
                    .fill(Color(red: 1.0, green: 0.23, blue: 0.19))
                    .frame(width: 11, height: 11)
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                    .offset(x: -17, y: -17)
            }
        }
        .frame(width: 66, height: 66)
        .scaleEffect(store.isDraggingBall ? 0.92 : 1.0)
        .contentShape(Circle())
        .onHover { h in
            store.handleCoreHover(h)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in OrbitWindowController.shared.handleDragChanged() }
                .onEnded { _ in OrbitWindowController.shared.handleDragEnded() }
        )
        .help("悬停 0.3 秒展开常驻 App · 轻点打开管理面板 · 按住拖动")
    }

    /// 计算半圆弧上每个节点的坐标
    private func arcPosition(
        index: Int,
        count: Int,
        center: CGPoint,
        radius: CGFloat,
        direction: CGFloat,
        maxHalfAngleDeg: CGFloat
    ) -> CGPoint {
        guard count > 1 else {
            return CGPoint(x: center.x + direction * radius, y: center.y)
        }
        let stepDeg = (maxHalfAngleDeg * 2) / CGFloat(count - 1)
        let angleDeg = -maxHalfAngleDeg + stepDeg * CGFloat(index)
        let rad = angleDeg * .pi / 180.0
        let x = center.x + direction * cos(rad) * radius
        let y = center.y + sin(rad) * radius
        return CGPoint(x: x, y: y)
    }
}

final class OrbNodeHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

struct UnreadBadgeView: View {
    let text: String

    var body: some View {
        let display = text.count > 3 ? "99+" : text
        Text(display)
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .foregroundColor(.white)
            .padding(.horizontal, display.count == 1 ? 0 : 4)
            .frame(minWidth: 16, minHeight: 16)
            .background(Color(red: 1.0, green: 0.23, blue: 0.19))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white, lineWidth: 1.3))
            .shadow(color: Color.black.opacity(0.22), radius: 2, x: 0, y: 1)
    }
}

// MARK: - 内圈常驻 App 节点
struct PinnedAppOrbNode: View {
    @ObservedObject var store = OrbitStore.shared
    @StateObject private var hoverState = OrbNodeHoverState()
    let item: PinnedAppItem

    var body: some View {
        let running = store.isRunning(bundleID: item.bundleIdentifier)
        let unreadBadge = store.badge(for: item.appPath, name: item.name)
        let isHovered = hoverState.isHovered
        ZStack(alignment: .bottom) {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Circle().stroke(
                            isHovered ? Color.white.opacity(0.95) : Color.white.opacity(0.45),
                            lineWidth: isHovered ? 1.8 : 1.0
                        )
                    )
                    .shadow(
                        color: Color.black.opacity(isHovered ? 0.34 : 0.22),
                        radius: isHovered ? 9 : 5,
                        x: 0,
                        y: isHovered ? 4 : 2
                    )

                Image(nsImage: store.icon(for: item.appPath))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 30, height: 30)

                if let badge = unreadBadge {
                    UnreadBadgeView(text: badge)
                        .offset(x: 16, y: -16)
                }
            }
            .scaleEffect(isHovered ? 1.26 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.60), value: isHovered)

            if running {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6, height: 6)
                    .overlay(Circle().stroke(Color.white, lineWidth: 1))
                    .offset(y: 4)
            }
        }
        .frame(width: 56, height: 56)
        .contentShape(Circle())
        .onHover { h in
            hoverState.isHovered = h
            if store.isPinnedExpanded {
                store.hoveredAppName = h ? item.name : (store.hoveredAppName == item.name ? nil : store.hoveredAppName)
                store.handleOrbitAreaHover(h)
            }
        }
        .onTapGesture {
            store.activateOrLaunch(bundleID: item.bundleIdentifier, appPath: item.appPath)
        }
    }
}

// MARK: - 外圈限时常显任务 App 节点（带暖金倒计时进度环 + 剩余时间）
struct TimedAppOrbNode: View {
    @ObservedObject var store = OrbitStore.shared
    @StateObject private var hoverState = OrbNodeHoverState()
    let item: TimedAppItem

    var body: some View {
        let running = store.isRunning(bundleID: item.bundleIdentifier)
        let unreadBadge = store.badge(for: item.appPath, name: item.name)
        let progress = item.progress
        let isHovered = hoverState.isHovered

        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(isHovered ? 1.0 : 0.92))
                    .frame(width: 46, height: 46)
                    .shadow(
                        color: Color.black.opacity(isHovered ? 0.32 : 0.22),
                        radius: isHovered ? 9 : 5,
                        x: 0,
                        y: isHovered ? 4 : 2
                    )

                // 剩余时间轨道环
                Circle()
                    .stroke(Color.orange.opacity(0.18), lineWidth: 3)
                    .frame(width: 48, height: 48)

                Circle()
                    .trim(from: 0, to: CGFloat(progress))
                    .stroke(
                        LinearGradient(
                            colors: [Color(red: 1.0, green: 0.84, blue: 0.25), Color(red: 0.96, green: 0.56, blue: 0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 48, height: 48)

                Image(nsImage: store.icon(for: item.appPath))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 30, height: 30)

                if let badge = unreadBadge {
                    UnreadBadgeView(text: badge)
                        .offset(x: 17, y: -17)
                }

                if running {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1))
                        .offset(x: 16, y: 16)
                }
            }
            .scaleEffect(isHovered ? 1.24 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.60), value: isHovered)

            Text(item.isUnlimited ? "∞" : store.formatRemainingShort(item.remainingSeconds))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(.black)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color(red: 1.0, green: 0.86, blue: 0.35))
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.15), radius: 2, x: 0, y: 1)
        }
        .frame(width: 60, height: 68)
        .contentShape(Rectangle())
        .onHover { h in
            hoverState.isHovered = h
            let label = item.isUnlimited ? "\(item.name) · 无限常显" : "\(item.name) · 剩 \(store.formatRemainingShort(item.remainingSeconds))"
            store.hoveredAppName = h ? label : (store.hoveredAppName == label ? nil : store.hoveredAppName)
            store.handleOrbitAreaHover(h)
        }
        .onTapGesture {
            store.activateOrLaunch(bundleID: item.bundleIdentifier, appPath: item.appPath)
        }
        .contextMenu {
            if !item.isUnlimited {
                Button("设为无限常显") {
                    store.setUnlimitedTimedApp(id: item.id)
                }
            }
            Button("延长 15 分钟") {
                store.extendTimedApp(id: item.id, extraMinutes: 15)
            }
            Button("延长 30 分钟") {
                store.extendTimedApp(id: item.id, extraMinutes: 30)
            }
            Divider()
            Button("提前移出外圈") {
                store.removeTimedApp(id: item.id)
            }
        }
    }
}
