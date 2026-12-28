import AVFoundation
import AppKit
import QuartzCore

@MainActor final class DragonApp: NSObject, NSApplicationDelegate {
    private let locator = DockLocator()
    private var tracking: Timer?
    private var trackingInterval = 0.0
    private var anchored = false
    private var lastReading: Placement?
    private var statusText = "正在定位废纸篓"
    #if TESTING
        var suppliedPosition: (() -> Placement?)?
        var suppliedDrag: Bool?
    #endif
    private let defaults = UserDefaults.standard
    private var stage: Stage!
    private var art: NSPanel!
    private var target: NSPanel!
    private var status: NSStatusItem!
    private var player: AVAudioPlayer?
    private var clock: Timer?
    private var lastTick: TimeInterval = 0
    private var started: TimeInterval?
    private var hideText: DispatchWorkItem?
    private var ready = false
    private var openness: CGFloat = 0
    private(set) var position = Placement(center: .zero, side: 62)
    private(set) var waiting = false
    var demoOnly: Bool { defaults.bool(forKey: "demo") }
    var busy: Bool { waiting || started != nil }

    private func panel(_ view: NSView, acceptsDrop: Bool) -> NSPanel {
        let p = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        p.title = acceptsDrop ? "奶龙废纸篓" : "奶龙动画"
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.isOpaque = false
        p.hasShadow = false
        p.backgroundColor = .clear
        p.animationBehavior = .none
        p.ignoresMouseEvents = !acceptsDrop
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + (acceptsDrop ? 1 : 2))
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.contentView = view
        return p
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let url = Bundle.main.resourceURL else {
                throw CocoaError(.fileNoSuchFile)
            }
            stage = Stage(scene: try Scene(url: url))
            player = try AVAudioPlayer(contentsOf: url.appendingPathComponent("Laugh.wav"))
            player?.prepareToPlay()
            let view = DropZone(frame: .zero)
            view.owner = self
            target = panel(view, acceptsDrop: true)
            art = panel(stage, acceptsDrop: false)
            status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            status.button?.image = NSImage(systemSymbolName: "trash.circle", accessibilityDescription: "奶龙废纸篓")
            status.button?.toolTip = "奶龙废纸篓"
            status.menu = makeMenu()
            NotificationCenter.default.addObserver(
                self, selector: #selector(screenChanged),
                name: NSApplication.didChangeScreenParametersNotification, object: nil)
            let events = NSWorkspace.shared.notificationCenter
            for name in [
                NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification,
            ] {
                events.addObserver(self, selector: #selector(screenChanged), name: name, object: nil)
            }
            follow()
            #if !TESTING
                if !AXIsProcessTrusted() { DispatchQueue.main.async { self.connect() } }
            #endif
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "奶龙废纸篓未能加载"
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !AXIsProcessTrusted() { connect() } else if anchored { preview() } else { screenChanged() }
        return false
    }

    @objc private func connect() {
        guard !AXIsProcessTrusted() else {
            screenChanged()
            return
        }
        let alert = NSAlert()
        alert.messageText = "让奶龙跟着废纸篓移动"
        alert.informativeText =
            "macOS 需要“辅助功能”权限才能读取废纸篓的位置。奶龙只查询程序坞项目的类型、位置和大小，找不到废纸篓时会自动隐藏。\n\n请在“系统设置 → 隐私与安全性 → 辅助功能”中打开“奶龙废纸篓”。授权后自动生效。"
        alert.addButton(withTitle: "继续")
        alert.addButton(withTitle: "稍后")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            if defaults.bool(forKey: "requested") {
                if let url = URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                {
                    NSWorkspace.shared.open(url)
                }
            }
            defaults.set(true, forKey: "requested")
        }
    }
    @objc private func screenChanged() {
        locator.invalidate()
        lastReading = nil
        follow()
    }

    private func poll(every interval: TimeInterval) {
        guard trackingInterval != interval else { return }
        trackingInterval = interval
        tracking?.invalidate()
        let timer = Timer(
            timeInterval: interval, target: self, selector: #selector(follow), userInfo: nil, repeats: true)
        timer.tolerance = interval * 0.12
        RunLoop.main.add(timer, forMode: .common)
        tracking = timer
    }

    private func readPosition() -> Placement? {
        #if TESTING
            if let suppliedPosition { return suppliedPosition() }
        #endif
        return locator.current()
    }

    func verified() -> Bool {
        guard anchored, readPosition() == position else {
            hideOverlay()
            return false
        }
        return true
    }

    private func hideOverlay() {
        guard anchored else { return }
        anchored = false
        target.ignoresMouseEvents = true
        target.orderOut(nil)
        art.orderOut(nil)
        if ready { anticipate(false) }
    }

    private func updateStatus(_ text: String) {
        guard text != statusText else { return }
        statusText = text
        status.button?.toolTip = "奶龙废纸篓 · " + text
        status.menu = makeMenu()
    }

    @objc func follow() {
        guard let found = readPosition() else {
            lastReading = nil
            hideOverlay()
            let allowed = AXIsProcessTrusted()
            updateStatus(allowed ? "等待程序坞出现" : "等待辅助功能权限")
            poll(every: allowed ? 0.24 : 0.75)
            return
        }

        var pressed = NSEvent.pressedMouseButtons & 1 != 0
        #if TESTING
            if let suppliedDrag { pressed = suppliedDrag }
        #endif
        // Retain native single clicks and the real Dock context menu. Enable our receiver only
        // while the mouse is down. It cannot receive an ordinary mouse-down on an idle tile.
        let inRange = found.center.box(370).contains(NSEvent.mouseLocation)
        #if TESTING
            let near = suppliedDrag != nil || inRange
        #else
            let near = inRange
        #endif
        poll(every: (pressed || near || found != lastReading) ? 1.0 / 45 : 1.0 / 12)
        guard found == lastReading else {
            lastReading = found
            hideOverlay()
            return
        }
        if !anchored || position != found {
            position = found
            layout()
            anchored = true
            art.orderFrontRegardless()
            updateStatus("已跟随系统废纸篓")
        }
        let enable = (pressed && near) || ready || demoOnly
        if enable && !target.isVisible {
            target.ignoresMouseEvents = false
            target.orderFrontRegardless()
        } else if !enable && target.isVisible {
            target.ignoresMouseEvents = true
            target.orderOut(nil)
        }
    }

    private func layout() {
        let center = position.center
        let rect = CGRect(x: center.x - 207, y: center.y - 258, width: 414, height: 526)
        art.setFrame(rect, display: false)
        stage.anchor = CGPoint(x: 207, y: 258)
        stage.side = position.side
        stage.docked = true
        stage.height = limit(position.side * 3.35, 172, 211)
        if let screen = Placement.onScreen(center) {
            let visible = screen.visibleFrame
            stage.screenEdges = CGRect(
                x: screen.frame.minX - rect.minX, y: screen.frame.minY - rect.minY,
                width: screen.frame.width, height: visible.maxY - screen.frame.minY)
        }
        setHitArea()
        stage.needsDisplay = true
    }
    private func setHitArea() {
        var hit = position.center.box(position.side).integral
        if ready { hit.size.height += (stage.height - position.side) * 0.57 }
        target.setFrame(hit, display: true)
    }

    private func hint(_ label: String?, for duration: Double? = nil) {
        hideText?.cancel()
        stage.label = label
        stage.needsDisplay = true
        if let duration {
            let work = DispatchWorkItem { [weak self] in
                self?.stage.label = nil
                self?.stage.needsDisplay = true
            }
            hideText = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
    }

    func anticipate(_ value: Bool) {
        guard !busy, value != ready else { return }
        ready = value
        setHitArea()
        hint(value ? (demoOnly ? "松开试播 · 文件保留" : "松开移到废纸篓") : nil)
        startClock()
    }

    func receive(_ items: [URL], at point: CGPoint) {
        guard !busy, let file = items.first else { return }
        let picture = NSWorkspace.shared.icon(forFile: file.path)
        var bounds = CGRect(x: 0, y: 0, width: 128, height: 128)
        let icon = picture.cgImage(forProposedRect: &bounds, context: nil, hints: nil)
        let start = art.convertPoint(fromScreen: point)
        if demoOnly {
            play(icon: icon, from: start)
            return
        }
        waiting = true
        ready = false
        setHitArea()
        hint("正在移到废纸篓…")
        FileDrop.recycle(items) { [weak self] count, error in
            guard let self else { return }
            self.waiting = false
            if count == items.count {
                self.play(icon: icon, from: start)
            } else {
                self.startClock()
                self.hint(nil)
                let dialog = NSAlert()
                dialog.messageText = count == 0 ? "文件没有移到废纸篓" : "已移入 \(count) 项，另有 \(items.count-count) 项未移入"
                dialog.informativeText = error ?? "请在访达中查看文件位置。"
                dialog.addButton(withTitle: "好")
                NSApp.activate(ignoringOtherApps: true)
                dialog.runModal()
            }
        }
    }
    @objc func preview() {
        guard !busy, !ready, anchored else { return }
        let dir: CGFloat = stage.leftSide ? 1 : -1
        let start = stage.anchor.plus(dir * stage.height * 0.48, stage.height * 0.61)
        play(icon: nil, from: start)
    }
    private func play(icon: CGImage?, from start: CGPoint) {
        ready = false
        setHitArea()
        hint(nil)
        stage.action = Action(open: openness, elapsed: 0, startPoint: start, icon: icon)
        openness = 0
        if !defaults.bool(forKey: "muted") {
            player?.currentTime = 0
            player?.play()
        }
        started = CACurrentMediaTime()
        startClock()
        stage.needsDisplay = true
    }
    private func startClock() {
        guard clock == nil else { return }
        lastTick = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }
    @objc private func tick() {
        let now = CACurrentMediaTime()
        defer {
            lastTick = now
            stage.needsDisplay = true
        }
        if let start = started {
            let t = now - start
            if t < Action.duration {
                stage.action.elapsed = t
                return
            }
            started = nil
            stage.action = Action()
        } else {
            let step = (now - lastTick) / 0.165
            let goal: CGFloat = (ready || waiting) ? 1 : 0
            openness = limit(openness + (goal > 0 ? step : -step))
            stage.action = Action(open: openness)
            if openness != goal { return }
        }
        clock?.invalidate()
        clock = nil
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: statusText, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        func add(_ label: String, _ action: Selector, _ checked: Bool = false) {
            let item = menu.addItem(withTitle: label, action: action, keyEquivalent: "")
            item.target = self
            item.state = checked ? .on : .off
        }
        if !AXIsProcessTrusted() { add("连接系统废纸篓…", #selector(connect)) }
        if anchored { add("试播吞文件", #selector(preview)) }
        add("打开系统废纸篓", #selector(openTrash))
        menu.addItem(.separator())
        add("播放原声", #selector(toggleSound), !defaults.bool(forKey: "muted"))
        add("只演示，不移动文件", #selector(toggleDemo), demoOnly)
        add("重新定位废纸篓", #selector(screenChanged))
        menu.addItem(.separator())
        add("退出奶龙废纸篓", #selector(quit))
        return menu
    }
    @objc private func toggleSound() {
        let quiet = !defaults.bool(forKey: "muted")
        defaults.set(quiet, forKey: "muted")
        player?.setVolume(quiet ? 0 : 1, fadeDuration: 0.12)
        status.menu = makeMenu()
    }
    @objc private func toggleDemo() {
        defaults.set(!demoOnly, forKey: "demo")
        status.menu = makeMenu()
        follow()
        if !busy { hint(demoOnly ? "只试播 · 不移动文件" : "拖入文件将移到废纸篓", for: 3) }
    }
    @objc func openTrash() {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        if !NSWorkspace.shared.open(url) { hint("请在访达中打开废纸篓", for: 3) }
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
