import AVFoundation
import AppKit

@MainActor final class Drop: NSObject, @preconcurrency NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    var draggingDestinationWindow: NSWindow?
    var draggingSourceOperationMask: NSDragOperation = .every
    var draggingLocation = NSPoint(x: 27, y: 23)
    var draggedImageLocation = NSPoint.zero
    var draggedImage: NSImage?
    var draggingSource: Any?
    var draggingSequenceNumber = 1
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight = .none
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options enumOpts: NSDraggingItemEnumerationOptions, for view: NSView?,
        classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}

@main struct Smoke {
    static func check(_ condition: Bool, _ note: String) {
        if !condition {
            print("FAIL", note)
            exit(1)
        }
        print("OK", note)
    }
    static func pump(_ seconds: Double) {
        let limit = Date(timeIntervalSinceNow: seconds)
        while Date() < limit { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.015)) }
    }
    @MainActor static func main() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let folder = Bundle.main.resourceURL!
        let scene = try Scene(url: folder)
        check((0...113).allSatisfy { scene.sprite($0) != nil }, "all transparent frames")
        let laugh = try AVAudioPlayer(contentsOf: folder.appendingPathComponent("Laugh.wav"))
        check(abs(laugh.duration - 3) < 0.00001, "3s audio")
        check(Action(elapsed: 3).index == Action().index, "loop rests on same pose")
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent("dragon-check-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: false)
        let one = storage.appendingPathComponent("奶龙拖放测试-" + UUID().uuidString.prefix(8) + ".txt")
        try Data("Only this disposable file is used to test recycling.".utf8).write(
            to: one, options: .withoutOverwriting)
        check(FileDrop.localItems([one, one])?.count == 1, "accept and deduplicate a local file")
        check(FileDrop.localItems([storage, one])?.count == 1, "parent before child")
        check(FileDrop.localItems([one, URL(fileURLWithPath: "/")]) == nil, "reject complete unsafe batch")
        check(FileDrop.localItems([URL(string: "https://example.org/a")!]) == nil, "reject network URL")
        check(FileDrop.localItems([FileManager.default.homeDirectoryForCurrentUser]) == nil, "protect home folder")
        check(FileDrop.localItems([Bundle.main.bundleURL]) == nil, "protect running app")
        UserDefaults.standard.register(defaults: ["muted": true, "demo": false])
        let delegate = DragonApp()
        let screen = NSScreen.screens.first!.frame
        let bottom = CGRect(x: screen.maxX - 125, y: screen.height - 64, width: 58, height: 58)
        var current = Placement.resolve(axRect: bottom, top: screen.maxY, screens: [screen])
        check(current?.center.y == 35, "top-left to bottom-left coordinates")
        check(
            Placement.resolve(axRect: bottom.offsetBy(dx: 0, dy: 70), top: screen.maxY, screens: [screen]) == nil,
            "hidden Dock rejected")
        delegate.suppliedPosition = { current }
        delegate.suppliedDrag = true
        application.delegate = delegate
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        pump(0.12)
        let hit = application.windows.compactMap { $0.contentView as? DropZone }.first!
        let art = application.windows.compactMap { $0.contentView as? Stage }.first!
        print("tile", hit.window!.frame, "canvas", art.window!.frame)
        let anchor = art.window!.convertPoint(toScreen: art.anchor)
        check(abs(anchor.x - hit.window!.frame.midX) < 1 && abs(anchor.y - hit.window!.frame.midY) < 1, "tile aligned")
        check(!hit.window!.ignoresMouseEvents && art.window!.ignoresMouseEvents, "only tile captures pointer")
        delegate.suppliedDrag = false
        delegate.follow()
        check(!hit.window!.isVisible && art.window!.isVisible, "ordinary click reaches system Dock")
        current = Placement.resolve(axRect: bottom.offsetBy(dx: -62, dy: 0), top: screen.maxY, screens: [screen])
        delegate.follow()
        check(!art.window!.isVisible && !hit.window!.isVisible, "hide while moving")
        delegate.suppliedDrag = true
        delegate.follow()
        check(art.window!.isVisible && abs(hit.window!.frame.midX - current!.center.x) < 1, "follow changed icon count")
        UserDefaults.standard.register(defaults: ["demo": true])
        let drop = Drop()
        drop.draggingDestinationWindow = hit.window
        drop.draggingPasteboard.writeObjects([one as NSURL])
        check(FileDrop.read(drop.draggingPasteboard)?.count == 1, "file URL pasteboard")
        check(hit.draggingEntered(drop) == .copy, "preview mode")
        current = nil
        check(
            !hit.performDragOperation(drop) && !art.window!.isVisible
                && FileManager.default.fileExists(atPath: one.path), "cancel when target disappears before drop")
        delegate.follow()
        current = Placement.resolve(axRect: bottom, top: screen.maxY, screens: [screen])
        delegate.follow()
        delegate.follow()
        check(hit.draggingEntered(drop) == .copy, "accept after reappearance")
        pump(0.22)
        check(art.action.open > 0.95, "ready")
        hit.draggingExited(drop)
        pump(0.22)
        check(art.action.open == 0 && FileManager.default.fileExists(atPath: one.path), "exit leaves file alone")
        _ = hit.draggingEntered(drop)
        check(hit.prepareForDragOperation(drop) && hit.performDragOperation(drop), "preview drop")
        pump(0.38)
        check(art.action.index > 6 && art.action.icon != nil, "actual file icon in animation")
        check(hit.draggingEntered(drop).isEmpty, "a second drag cannot cut the laugh off")
        pump(2.79)
        check(!delegate.busy && FileManager.default.fileExists(atPath: one.path), "preview finished with intact file")
        if CommandLine.arguments.contains("--test-recycle") {
            UserDefaults.standard.register(defaults: ["demo": false])
            check(!delegate.demoOnly && hit.draggingEntered(drop) == .generic, "live drop authorized")
            check(hit.prepareForDragOperation(drop) && hit.performDragOperation(drop), "test-file drop")
            for _ in 0..<120 where delegate.waiting { pump(0.05) }
            check(
                !FileManager.default.fileExists(atPath: one.path) && !delegate.waiting && delegate.busy,
                "Finder recycled only the generated file")
            pump(3.1)
            check(!delegate.busy, "completed")
        }
        drop.draggingPasteboard.releaseGlobally()
        print("PASS")
    }
}
