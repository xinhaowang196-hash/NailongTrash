import AppKit
import ApplicationServices

struct Placement: Equatable {
    let center: CGPoint
    let side: CGFloat

    static func onScreen(_ point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }

    // AX locations are in desktop points with the origin at the top left of the primary display.
    static func resolve(axRect: CGRect, top: CGFloat, screens: [CGRect]) -> Placement? {
        guard axRect.width.isFinite, axRect.height.isFinite, axRect.midX.isFinite, axRect.midY.isFinite,
            (15...280).contains(axRect.width), (15...280).contains(axRect.height)
        else { return nil }
        let point = CGPoint(x: axRect.midX.rounded(), y: (top - axRect.midY).rounded())
        let side = (min(axRect.width, axRect.height) * 0.97).rounded()
        // A hidden or sliding Dock may report a rectangle outside the live screen. Never guess.
        guard screens.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(point.box(side)) }) else { return nil }
        return Placement(center: point, side: side)
    }
}

@MainActor final class DockLocator {
    private var cached: AXUIElement?
    private var nextLookup: TimeInterval = 0

    func invalidate() {
        cached = nil
        nextLookup = 0
    }
    private func children(of item: AXUIElement) -> [AXUIElement] {
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, kAXChildrenAttribute as CFString, &list) == .success else {
            return []
        }
        return list as? [AXUIElement] ?? []
    }

    private func locate() -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return nil
        }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.08)
        for list in children(of: app) {
            AXUIElementSetMessagingTimeout(list, 0.08)
            for item in children(of: list).reversed() {
                var subrole: CFTypeRef?
                AXUIElementSetMessagingTimeout(item, 0.08)
                guard AXUIElementCopyAttributeValue(item, kAXSubroleAttribute as CFString, &subrole) == .success,
                    subrole as? String == kAXTrashDockItemSubrole
                else { continue }
                return item
            }
        }
        return nil
    }

    private func frame(_ element: AXUIElement) -> CGRect? {
        let keys = [kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute] as CFArray
        var reply: CFArray?
        var values: [AnyObject] = []
        if AXUIElementCopyMultipleAttributeValues(element, keys, [], &reply) == .success,
            let all = reply as? [AnyObject], all.count == 3, all[0] as? String != nil,
            CFGetTypeID(all[1]) == AXValueGetTypeID(), CFGetTypeID(all[2]) == AXValueGetTypeID()
        {
            values = all
        } else {
            for key in [kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute] {
                var value: CFTypeRef?
                guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success, let value else {
                    return nil
                }
                values.append(value)
            }
        }
        guard values[0] as? String == kAXTrashDockItemSubrole,
            CFGetTypeID(values[1]) == AXValueGetTypeID(), CFGetTypeID(values[2]) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(values[1] as! AXValue, .cgPoint, &origin),
            AXValueGetValue(values[2] as! AXValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func current() -> Placement? {
        if cached == nil {
            let now = ProcessInfo.processInfo.systemUptime
            guard now >= nextLookup, AXIsProcessTrusted() else { return nil }
            nextLookup = now + 0.35
            cached = locate()
        }
        guard let item = cached, let rect = frame(item), let main = NSScreen.screens.first else {
            cached = nil
            return nil
        }
        return Placement.resolve(axRect: rect, top: main.frame.maxY, screens: NSScreen.screens.map(\.frame))
    }
}
