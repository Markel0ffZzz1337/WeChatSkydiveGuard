import AppKit
import SwiftUI

@main @MainActor
final class Guard: NSObject, NSApplicationDelegate, NSMenuDelegate, ObservableObject {
    #if FIXTURES
    static let chatID = "org.wechatskydiveguard.fixture.wechat"
    static let skyID = "org.wechatskydiveguard.fixture.skydive"
    #else
    static let chatID = "com.tencent.xinWeChat"
    static let skyID = "com.openai.sky.dive"
    #endif

    private var policy = SwitchPolicy()
    private var timer: Timer?
    private var button: NSStatusItem!
    private var window: NSWindow?
    private var notice: NSPanel?
    private var skyRevision: UInt = 0
    private var hideSince: TimeInterval?
    private var lastHide: TimeInterval = -.infinity
    private var busy = false
    private var reportedFailure = false
    private var clock: Double { ProcessInfo.processInfo.systemUptime }
    @Published private(set) var status = "正在检查应用状态"
    @Published private(set) var instruction = ""
    @Published private(set) var switching = false
    private let headline = NSMenuItem()
    private let detail = NSMenuItem()
    private let prepareItem = NSMenuItem()
    private let chatItem = NSMenuItem()

    static func main() {
        let app = NSApplication.shared
        let delegate = Guard()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willLaunchApplicationNotification,
                     NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(observed), name: name, object: nil)
        }
        // Backstop for missed launch or activation events. Keep watching during menu tracking.
        let t = Timer(timeInterval: 0.5, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        t.tolerance = 0.08
        RunLoop.main.add(t, forMode: .common)
        timer = t
        refresh()
        #if FIXTURES
        let simulated = DistributedNotificationCenter.default()
        simulated.addObserver(self, selector: #selector(fixtureCommand), name: .init("org.wechatskydiveguard.fixture.chat"), object: nil)
        simulated.addObserver(self, selector: #selector(fixtureCommand), name: .init("org.wechatskydiveguard.fixture.prepare"), object: nil)
        #else
        if CommandLine.arguments.contains("--window") { showWindow() }
        #endif
    }

    #if FIXTURES
    @objc private func fixtureCommand(_ event: Notification) {
        if event.name.rawValue.hasSuffix(".chat") { chat() } else { prepare() }
    }
    #endif

    @objc private func observed(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            guard [Self.chatID, Self.skyID].contains(app.bundleIdentifier) else { return }
            if app.bundleIdentifier == Self.skyID {
                if [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
                    NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didUnhideApplicationNotification].contains(notification.name) {
                    skyRevision &+= 1
                }
                if notification.name == NSWorkspace.willLaunchApplicationNotification {
                    policy.willLaunchSky(now: clock)
                }
            }
            if app.bundleIdentifier == Self.chatID && notification.name == NSWorkspace.didUnhideApplicationNotification {
                lastHide = -.infinity
            }
        }
        refresh()
        // NSRunningApplication updates isHidden between main run loop turns.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.refresh() }
    }

    private func apps(_ id: String) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { !$0.isTerminated }
    }

    private func presence(_ id: String) -> Presence {
        let matches = apps(id)
        return Presence(running: !matches.isEmpty, visible: matches.contains { !$0.isHidden })
    }

    @objc private func refresh() {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let now = clock, sky = presence(Self.skyID), chat = presence(Self.chatID)
        let protect = policy.shouldHideChat(sky: sky, now: now)
        if protect && chat.visible {
            if hideSince == nil { hideSince = now }
            if now - lastHide > 0.15 {
                lastHide = now
                apps(Self.chatID).filter { !$0.isHidden }.forEach { _ = $0.hide() }
            }
            let failed = now - (hideSince ?? now) > 1.5
            update(failed ? "微信未隐藏" : "正在隐藏微信", failed ? "请停止 Skydive 任务，手动隐藏微信" : "请等微信窗口消失后再开始操作",
                   icon: failed ? "exclamationmark.shield.fill" : "shield")
            if failed && !reportedFailure {
                reportedFailure = true
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.reportedFailure else { return }
                    self.warn("未能隐藏微信", "请先停止 Skydive 的任务，再手动隐藏微信窗口。")
                }
            }
        } else {
            hideSince = nil
            lastHide = -.infinity
            reportedFailure = false
            if protect && !sky.running {
                update("等待 Skydive 启动", "请使用 ChatGPT 边栏或原有快捷键打开", icon: "shield.lefthalf.filled")
            } else if protect {
                update(chat.running ? "微信已隐藏 · 两个应用都在运行" : "Skydive 运行中 · 微信未运行",
                       "使用微信前，先在 Skydive 中停止任务", icon: "checkmark.shield.fill")
            } else if policy.handedOff {
                update(chat.running ? "Skydive 已隐藏 · 微信模式" : "Skydive 已隐藏 · 微信未运行", "再次使用 Skydive 前，请先隐藏微信", icon: "bubble.left.and.bubble.right")
            } else {
                update(chat.running ? "微信运行中 · Skydive 未运行" : "等待应用启动",
                       "先隐藏微信，再用原快捷键打开 Skydive", icon: "shield")
            }
        }
    }

    private func update(_ title: String, _ text: String, icon: String) {
        guard status != title || instruction != text else { return }
        status = title
        instruction = text
        headline.title = title
        detail.title = text
        button.button?.toolTip = "微信共存助手 · " + title
        button.button?.image = NSImage(systemSymbolName: icon, accessibilityDescription: "微信共存助手")
    }

    private func buildMenu() {
        button = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        func add(_ item: NSMenuItem, _ title: String, _ action: Selector, _ symbol: String) {
            item.title = title
            item.target = self
            item.action = action
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        headline.isEnabled = false
        detail.isEnabled = false
        menu.addItem(headline)
        menu.addItem(detail)
        menu.addItem(.separator())
        add(prepareItem, "准备使用 Skydive", #selector(prepare), "eye.slash")
        add(chatItem, "切到微信…", #selector(chat), "bubble.left")
        add(NSMenuItem(), "草稿与分享…", #selector(showWindow), "square.and.pencil")
        menu.addItem(.separator())
        add(NSMenuItem(), "退出共存助手", #selector(quit), "power")
        button.menu = menu
        let main = NSMenu()
        let edit = NSMenu(title: "编辑")
        let root = NSMenuItem()
        root.submenu = edit
        main.addItem(root)
        for (name, action, key) in [("撤销", "undo:", "z"), ("重做", "redo:", "Z"),
                                    ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
                                    ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

    func menuWillOpen(_ menu: NSMenu) {
        refresh()
        prepareItem.isEnabled = !switching
        chatItem.isEnabled = !switching
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    @objc func showWindow() {
        if window == nil {
            let view = NSHostingController(rootView: Desk(guardApp: self))
            let panel = NSWindow(contentViewController: view)
            panel.title = "微信共存助手"
            panel.styleMask = [.titled, .closable, .miniaturizable]
            panel.isReleasedWhenClosed = false
            panel.center()
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func warn(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "知道了")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showReadyNotice() {
        guard window?.isVisible != true, let screen = NSScreen.main else { return }
        notice?.orderOut(nil)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 335, height: 64),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView:
            Label("准备就绪，请用原快捷键打开 Skydive", systemImage: "checkmark.shield")
                .font(.headline).padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)))
        panel.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.midX - 167, y: screen.visibleFrame.maxY - 16))
        panel.orderFrontRegardless()
        notice = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak panel] in panel?.orderOut(nil) }
    }

    /// Confirm a stable interval rather than relying on hide() returning true.
    private func hidden(_ id: String, while valid: @MainActor () -> Bool = { true }) async -> Bool {
        var quietSamples = 0
        for _ in 0..<35 {
            guard valid() else { return false }
            let visible = apps(id).filter { !$0.isHidden }
            if visible.isEmpty {
                quietSamples += 1
                if quietSamples >= 5 { return true }
            } else {
                quietSamples = 0
                visible.forEach { _ = $0.hide() }
            }
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
        return false
    }

    @objc func prepare() {
        guard !switching else { return }
        switching = true
        policy.prepare(now: clock)
        refresh()
        Task {
            defer { switching = false; refresh() }
            guard await hidden(Self.chatID) else { return }
            // Do not launch the embedded helper out of context. Use ChatGPT's own shortcut.
            if let sky = apps(Self.skyID).first {
                sky.unhide()
                sky.activate(options: [])
            } else {
                showReadyNotice()
            }
        }
    }

    @objc func chat() {
        guard !switching else { return }
        switching = true
        // A confirmation applies only to the Skydive session the user saw.
        let confirmed = Set(apps(Self.skyID).map { $0.processIdentifier })
        let revision = skyRevision
        #if !FIXTURES
        if !confirmed.isEmpty {
            let alert = NSAlert()
            alert.messageText = "已在 Skydive 中停止任务吗？"
            alert.informativeText = "隐藏窗口不会停止任务或保证屏幕共享已结束。请先点 Skydive 的「停止」。两个应用会继续运行，微信仍可能要求重新登录。"
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "已停止，切到微信")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertSecondButtonReturn else { switching = false; return }
        }
        #endif
        Task {
            defer { switching = false; refresh() }
            @MainActor func unchanged() -> Bool {
                revision == skyRevision && confirmed == Set(apps(Self.skyID).map { $0.processIdentifier })
            }
            guard await hidden(Self.skyID, while: unchanged), unchanged(),
                  policy.allowChat(sky: presence(Self.skyID), now: clock) else {
                warn("未切换到微信", "Skydive 仍可见或运行状态有变化。请检查任务状态后重试。")
                return
            }
            let wechat = apps(Self.chatID).first
            #if FIXTURES
            guard wechat?.bundleURL != nil else { return }
            #endif
            // Use a normal reopen event so a closed main window can come back, too.
            guard let url = wechat?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.chatID) else {
                warn("未找到微信", "请确认已安装 Mac 版微信。")
                return
            }
            do {
                let target = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
                if unchanged(), !presence(Self.skyID).visible {
                    if target.isHidden { target.unhide() }
                    target.activate(options: [])
                }
            } catch { warn("微信未启动", error.localizedDescription) }
        }
    }
}
