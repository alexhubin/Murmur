import AppKit
import SwiftUI

/// Borderless floating panel at the bottom center of the screen that shows
/// the dictation pill (waveform while recording, progress while processing).
/// Non-activating and click-through, so it never steals focus from the app
/// being dictated into.
final class DictationOverlay {
    private var panel: NSPanel?

    func attach(to controller: DictationController) {
        guard panel == nil else { return }

        let size = NSSize(width: 260, height: 76)
        let hosting = NSHostingView(rootView: OverlayView(controller: controller))
        hosting.frame = NSRect(origin: .zero, size: size)

        let panel = NSPanel(
            contentRect: hosting.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.alphaValue = 0
        self.panel = panel
    }

    func setVisible(_ visible: Bool) {
        guard let panel else { return }
        if visible {
            position(panel)
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        } else {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().alphaValue = 0
            }, completionHandler: {
                // AppKit calls this on the main thread; the closure just
                // isn't annotated as such.
                MainActor.assumeIsolated {
                    if panel.alphaValue == 0 {
                        panel.orderOut(nil)
                    }
                }
            })
        }
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(
            x: frame.midX - panel.frame.width / 2,
            y: frame.minY + 28
        ))
    }
}
