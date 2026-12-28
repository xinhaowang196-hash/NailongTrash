import AppKit

// Separate visible artwork from the drop zone. The larger, transparent animation window always
// passes clicks to the desktop. Only the small tile (and the open mouth while hovering) is a target.
final class Stage: NSView {
    let scene: Scene
    var anchor = CGPoint.zero
    var side: CGFloat = 60
    var height: CGFloat = 194
    var action = Action()
    var label: String?
    var screenEdges = CGRect.zero
    var docked = false
    var leftSide: Bool { anchor.x - screenEdges.minX < height * 0.73 }

    init(scene: Scene) {
        self.scene = scene
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        let active = min(action.amount, 1)
        let extra = height * 0.35
        let dx = limit(anchor.x, screenEdges.minX + extra, screenEdges.maxX - extra) - anchor.x
        let dy = min(0, screenEdges.maxY - anchor.y - height)
        let center = anchor.plus(dx * active, dy * active)
        scene.draw(context, center: center, size: side, action: action, height: height, inDock: docked, base: anchor)
        if let label {
            let text = NSAttributedString(
                string: label,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white,
                ])
            let dim = text.size()
            let width = ceil(dim.width) + 24
            let mid = limit(center.x, screenEdges.minX + width / 2 + 8, screenEdges.maxX - width / 2 - 8)
            var y = center.y + side / 2 + 11 + active * (height - side)
            if y + 32 > screenEdges.maxY { y = center.y - side / 2 - 38 }
            let box = CGRect(x: (mid - width / 2).rounded(), y: y.rounded(), width: width, height: 29)
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: color(0x000611, 0.23))
            context.paint(
                CGPath(roundedRect: box, cornerWidth: 14.5, cornerHeight: 14.5, transform: nil), color(0x0D1C2F, 0.92))
            context.restoreGState()
            text.draw(at: CGPoint(x: box.midX - dim.width / 2, y: box.midY - dim.height / 2 + 0.5))
        }
    }
}

final class DropZone: NSView {
    weak var owner: DragonApp?
    private var session: Int?
    private var accepted: [URL]?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        // Give an otherwise transparent NSPanel a hit-testable surface.
        NSColor(white: 1, alpha: 0.009).setFill()
        dirtyRect.fill(using: .copy)
    }

    // Demo mode keeps the receiver in front of Trash even before a drag begins.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with event: NSEvent) {
        if owner?.demoOnly == true { owner?.openTrash() }
    }

    private func operation(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let app = owner, !app.busy, let files = accepted, !files.isEmpty else { return [] }
        let mask = sender.draggingSourceOperationMask
        if app.demoOnly, mask.contains(.copy) { return .copy }
        if mask.contains(.generic) { return .generic }
        if !app.demoOnly, mask.contains(.move) { return .move }
        return []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let app = owner, !app.busy, app.verified() else { return [] }
        session = sender.draggingSequenceNumber
        accepted = FileDrop.read(sender.draggingPasteboard)
        let op = operation(sender)
        if !op.isEmpty { app.anticipate(true) }
        return op
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let op = operation(sender)
        if session == sender.draggingSequenceNumber { owner?.anticipate(!op.isEmpty) }
        return op
    }

    private func resetDrag() {
        session = nil
        accepted = nil
        owner?.anticipate(false)
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { resetDrag() }
    override func draggingEnded(_ sender: NSDraggingInfo) { resetDrag() }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        sender.animatesToDestination = false
        return session == sender.draggingSequenceNumber && !operation(sender).isEmpty
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let app = owner, let window, app.verified(), session == sender.draggingSequenceNumber,
            !operation(sender).isEmpty, let files = FileDrop.read(sender.draggingPasteboard),
            files == accepted
        else {
            resetDrag()
            return false
        }
        let point = window.convertPoint(toScreen: sender.draggingLocation)
        guard window.frame.contains(point) else {
            resetDrag()
            return false
        }
        session = nil
        accepted = nil
        app.receive(files, at: point)
        return true
    }
}
