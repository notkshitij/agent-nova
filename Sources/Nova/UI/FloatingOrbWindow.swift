import AppKit
import SwiftUI

private final class DragSurface: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

@MainActor
final class FloatingOrbWindow {
    private let panel: NSPanel
    private let bubble: NSPanel
    let feedback = CommandFeedback()

    private static func makePanel(_ size: NSSize) -> NSPanel {
        let window = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.isFloatingPanel = true
        window.level = .floating
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return window
    }

    init(appState _: AppState) {
        panel = Self.makePanel(FloatingOrbView.panelSize)
        panel.contentView = NSHostingView(rootView: FloatingOrbView())
        panel.contentView?.addSubview(DragSurface(frame: NSRect(x: 10,y: 10,width: 76,height: 76)))
        bubble = Self.makePanel(NSSize(width: 414, height: 178))
        bubble.ignoresMouseEvents = true
        bubble.contentView = NSHostingView(rootView: CommandOverlay(feedback: feedback))
        if !panel.setFrameUsingName("NovaOrbPosition"), let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - 48, y: frame.minY + 36))
        }
        panel.setFrameAutosaveName("NovaOrbPosition")
        panel.addChildWindow(bubble, ordered: .above)
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.placeBubble() }
        }
    }

    private func placeBubble() {
        guard let screen = panel.screen ?? NSScreen.main else { return }
        let bounds = screen.visibleFrame
        let rect = panel.frame
        let x = max(bounds.minX, min(rect.midX - 207, bounds.maxX - 414))
        let y = rect.maxY + 178 <= bounds.maxY ? rect.maxY : rect.minY - 178
        bubble.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func show() {
        if !NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSPoint(x: panel.frame.midX, y: panel.frame.midY)) }),
           let screen = NSScreen.main { panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - 48, y: screen.visibleFrame.minY + 36)) }
        placeBubble()
        panel.orderFrontRegardless()
        bubble.orderFrontRegardless()
    }

    func hide() {
        feedback.clear()
        bubble.orderOut(nil)
        panel.orderOut(nil)
    }
}
