# OrbitDock

**A Dual-Orbit Floating Dock for macOS** — built with native SwiftUI for effortless cross-Space app switching.

[English](#english) | [中文说明](#中文说明)

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple)](https://github.com/YSCCC-learner/OrbitDock/releases)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-blue?logo=swift)](https://github.com/YSCCC-learner/OrbitDock)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

> **Download**: Grab the ready-to-run `OrbitDock-macOS.dmg` from [GitHub Releases](https://github.com/YSCCC-learner/OrbitDock/releases/latest).

<p align="center">
  <img src="assets/demo.gif" width="320" alt="OrbitDock Dual-Orbit Floating Dock Demo" />
</p>

---

## English

### Why OrbitDock?
Traditional macOS Docks waste screen space and don't adapt to what you're currently working on — and swiping across multiple Desktops / Spaces to find an app breaks flow.

**OrbitDock** replaces or complements your Dock with a minimalist **two-ring floating orb**:

- **Inner Orbit · Pinned Apps (0.3s Hover Expand)**
  - Rests as a clean, minimalist white-and-black floating orb at any screen edge.
  - Hover for **0.3s** (customizable `0.1s – 1.0s` with customizable countdown ring color) to spring-open your pinned apps in a smooth radial arc, complete with running-state indicators and per-icon hover magnification.
- **Outer Orbit · Timed / Unlimited Task Ring (Always Visible)**
  - Starting a focused session? Pin 2–5 task-specific apps (e.g., Xcode, Browser, Notes) to the **outer arc** for `15m / 30m / 1h / 2h / Custom` — or **`∞` Unlimited**.
  - They stay **immediately visible and one-click accessible** with a subtle countdown progress ring, and automatically retract when time expires so your desktop stays clutter-free.
  - When you hover to expand the inner pinned ring, the outer task ring smoothly shifts outward with zero overlap.
- **Direct Mouse Drag Reordering & Free Arc Positioning (Both Rings)**
  - Press and drag any **inner-ring** or **outer-ring** app icon directly along the arc to reorder items live with smooth spring animations (the inner ring stays open while dragging so it never collapses mid-drag).
  - When only **1 app** sits on a ring, drag it freely to any preferred angle along the arc and OrbitDock remembers its exact position.
  - Outer-ring apps can also be reordered via left/right buttons in the config panel or **"Move Up / Move Down"** from the icon's right-click menu.
- **Instant Cross-Space Switching**
  - Click any orb icon to jump straight to that app's window across macOS Spaces / full-screen apps (or launch it if not running).
- **Live Unread Message Badges**
  - Displays real-time red unread counts (e.g., WeChat, Telegram, Mail, QQ) on app icons and a subtle red indicator dot on the center orb — even when the native macOS Dock is completely hidden.
- **Inward-Aligned Hover Tooltip**
  - App name tooltips automatically align inward relative to the left/right screen edge so long app names never get clipped.
- **Window Level & System Dock Controls**
  - Choose between **Always Above All Apps** or **Desktop Layer Only**.
  - One-click **Hide System Dock Completely** (disables accidental hover triggers) and one-click **Restore Default Dock** anytime.

### Quick Start
1. Download `OrbitDock-macOS.dmg` from [Releases](https://github.com/YSCCC-learner/OrbitDock/releases/latest) and drag `OrbitDock.app` to `Applications`.
   *(First launch with ad-hoc signature: if macOS prompts, open **System Settings → Privacy & Security** and click **Open Anyway**.)*
2. Or build from source on macOS 14+:
   ```bash
   chmod +x build.sh
   ./build.sh
   open OrbitDock.app
   ```

### Companion Apps
- [**Focused**](https://github.com/YSCCC-learner/Focused) — A 100% standalone native macOS / iOS / iPadOS productivity suite featuring a floating radial Todo orb, Focus Sticky Bar (pin 1–3 todos), local-notification Reminders, wall-clock Routine Countdowns, and Expense Tracking.
- [**Focused Web (PWA)**](https://github.com/YSCCC-learner/FocusedWeb) — Permanent cross-platform web/PWA version for iPhone, iPad, Windows, Mac, and Android with built-in free sync-code cloud sync ([Open Live App](https://ysccc-learner.github.io/FocusedWeb/)).

---

## 中文说明

**macOS 双层轨道悬浮球程序坞** —— 为多桌面心流切换而设计的极简原生 SwiftUI 工具。

告别传统程序坞的拥挤与切桌面找不到 App 的烦恼：把软件分成 **「内圈常驻层」** 与 **「外圈限时/无限任务层」**，全桌面悬浮、一键跨桌面直达！

### 核心特性
- **内圈 · 常驻 App（0.3 秒悬停展开）**：平时收起成白底黑字极简悬浮球；鼠标放上 **0.3 秒**（支持 `0.1s – 1.0s` 及读秒圆圈颜色自定义）弹簧弹出常用 App，支持每个图标独立悬停放大与绿色运行指示点。
- **外圈 · 限时 / 无限常显任务 App（半圆弧常驻）**：做任务时挑选当前高频切换的软件，设好限时（`15分 / 30分 / 1小时 / 2小时 / 自定义`）或 **`无限`（∞）**，直接露在外面一点秒切，时间一到自动收起；右键图标可快速续时、设为无限、调整顺序或移出。
- **内外圈鼠标直接拖拽调序 & 自由弧线定位**：
  - **轻点**任意图标一键直达/启动 App，**按住鼠标沿弧线拖动**即可实时调整顺序（拖动时其他图标带弹簧动画平滑让位，内圈拖动期间保持展开不误收起）；
  - 当内圈或外圈只有 **1 个 App** 时，可沿弧线自由拖到喜欢的高度/角度并自动记住位置；
  - 外圈 App 同时保留了配置面板左右按钮调序与右键 **「上移一位 / 下移一位」**。
- **一键跨桌面直达**：点击任意图标自动跨多桌面/全屏 Space 切到目标窗口，未运行则直接启动。
- **未读消息红点角标**：实时同步微信、Telegram、QQ、邮件等消息类软件的未读红点数字，并在中心悬浮球左上角显示红点提醒，隐藏系统程序坞也不会漏消息。
- **悬停名称防裁切**：悬浮名称标签根据靠左/靠右边缘自动向内侧对齐，长应用名不再被窗口边缘截断。
- **显示层级自选 & 一键隐藏系统程序坞**：支持 **「在所有 App 之上」** / **「仅在桌面层」** 自由切换，并内置 **彻底隐藏 / 一键恢复** macOS 原生程序坞。

### 下载与编译
- 直接前往 [Releases 页面](https://github.com/YSCCC-learner/OrbitDock/releases/latest) 下载 `OrbitDock-macOS.dmg`，拖入「应用程序」即可使用（首次打开如提示未验证开发者，在 **系统设置 → 隐私与安全性** 点一次「仍要打开」）。
- 或本地源码一键编译：
  ```bash
  chmod +x build.sh && ./build.sh && open OrbitDock.app
  ```

### 姊妹工具推荐
- [**Focused**](https://github.com/YSCCC-learner/Focused) — 100% 独立的原生 macOS / iOS / iPadOS 效率套件：悬浮球待办 + 专注常驻迷你便签 + 星尘完成动画 + 独立提醒 + 本机周期倒计时 + 支出统计，零系统隐私权限弹窗！
- [**Focused Web (PWA)**](https://github.com/YSCCC-learner/FocusedWeb) — 永久免续签全平台网页版（[立即打开](https://ysccc-learner.github.io/FocusedWeb/)），支持 iPhone / iPad / Windows / Mac / Android 填同步码免费实时同步。
