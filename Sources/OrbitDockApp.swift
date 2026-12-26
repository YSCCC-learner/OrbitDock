import SwiftUI
import AppKit

final class OrbitAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 作为菜单栏常驻悬浮工具，不占用原生 Dock 图标栏
        NSApp.setActivationPolicy(.accessory)
        if let appIcon = NSImage(named: "AppIcon") {
            NSApp.applicationIconImage = appIcon
        }
        setupStatusBarMenu()
        OrbitWindowController.shared.setupAndShow()
    }

    private func setupStatusBarMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "circle.hexagongrid.fill", accessibilityDescription: "OrbitDock")
        }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "打开 OrbitDock 配置面板", action: #selector(openConfig), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "彻底隐藏系统程序坞", action: #selector(hideDock), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "恢复系统默认程序坞", action: #selector(restoreDock), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出 OrbitDock", action: #selector(quitApp), keyEquivalent: "q"))
        item.menu = menu
        self.statusItem = item
    }

    @objc private func openConfig() {
        OrbitWindowController.shared.showConfigPanel()
    }

    @objc private func hideDock() {
        OrbitStore.shared.hideSystemDockCompletely()
    }

    @objc private func restoreDock() {
        OrbitStore.shared.restoreSystemDock()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
struct OrbitDockApp: App {
    @NSApplicationDelegateAdaptor(OrbitAppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
