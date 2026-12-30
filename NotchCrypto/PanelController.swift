import AppKit
import SwiftUI
import Combine

final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the visual size + AppKit frame for the notch panel.
/// The window is larger than the visible panel (transparent margin) so the
/// SwiftUI drop shadow is not clipped.
@MainActor
final class PanelGeometry: ObservableObject {
    @Published var visualSize: NSSize = NSSize(width: 380, height: 36)
    var screen: NSScreen?
    var hasNotch: Bool = false
    var notchWidth: CGFloat = 0
    var notchHeight: CGFloat = 0
    weak var panel: NSPanel?

    // Transparent room for the shadow: sides + bottom, none at top (flush).
    let margin: CGFloat = 22

    var expandedSize: NSSize {
        let w = min(700, (screen?.frame.width ?? 1200) - 48)
        let h = min(588, (screen?.frame.height ?? 800) - 60)
        return NSSize(width: w, height: h)
    }

    var collapsedSize: NSSize {
        if hasNotch {
            return NSSize(width: notchWidth + 212, height: max(notchHeight, 32))
        }
        return NSSize(width: 372, height: 38)
    }

    func detectScreen() {
        let notchScreens = NSScreen.screens.filter { $0.safeAreaInsets.top > 0 }
        let target = notchScreens.first ?? NSScreen.main ?? NSScreen.screens.first
        screen = target
        if let target, target.safeAreaInsets.top > 0 {
            hasNotch = true
            notchHeight = target.safeAreaInsets.top
            notchWidth = target.frame.width - target.safeAreaInsets.left - target.safeAreaInsets.right
        } else {
            hasNotch = false
            notchWidth = 0
            notchHeight = 0
        }
    }

    func visualRect(expanded: Bool) -> NSRect {
        let size = expanded ? expandedSize : collapsedSize
        guard let screen else { return NSRect(x: 0, y: 0, width: size.width, height: size.height) }
        let centerX = screen.frame.midX
        let x = centerX - size.width / 2
        let y = screen.frame.maxY - size.height
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    func windowRect(expanded: Bool) -> NSRect {
        let v = visualRect(expanded: expanded)
        return NSRect(x: v.minX - margin, y: v.minY - margin,
                      width: v.width + margin * 2, height: v.height + margin)
    }

    func resize(expanded: Bool, animated: Bool = true) {
        visualSize = expanded ? expandedSize : collapsedSize
        guard let panel else { return }
        let rect = windowRect(expanded: expanded)
        if animated {
            panel.setFrame(rect, display: true, animate: true)
        } else {
            panel.setFrame(rect, display: true, animate: false)
        }
    }

    func applyInitial(expanded: Bool) {
        visualSize = expanded ? expandedSize : collapsedSize
        guard let panel else { return }
        panel.setFrame(windowRect(expanded: expanded), display: true, animate: false)
    }
}

@MainActor
final class PanelController {
    let state: NotchState
    let geometry = PanelGeometry()
    private var panel: KeyablePanel?
    private var cancellables = Set<AnyCancellable>()
    private var eventMonitors: [Any] = []

    init(state: NotchState) {
        self.state = state
        geometry.detectScreen()
    }

    func show() {
        guard panel == nil else { panel?.orderFrontRegardless(); return }

        let rect = geometry.windowRect(expanded: state.isExpanded)
        let p = KeyablePanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        p.title = "NotchCrypto"
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = false
        p.appearance = state.appTheme.nsAppearance
        // Keep the panel appearance in step with Settings → Appearance so
        // dynamic colours (and system controls) flip between light/dark.
        state.$appTheme
            .sink { [weak p] theme in p?.appearance = theme.nsAppearance }
            .store(in: &cancellables)

        let hosting = NSHostingView(rootView: RootView(geometry: geometry).environmentObject(state))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.autoresizingMask = [.width, .height]
        p.contentView = hosting
        geometry.panel = p
        panel = p

        geometry.applyInitial(expanded: state.isExpanded)
        p.orderFrontRegardless()

        installEventMonitors()
        observeScreens()
    }

    func toggle() {
        show()
        state.toggleExpanded()
    }

    func collapse() { state.collapse() }

    // MARK: Events

    private func installEventMonitors() {
        // Click-away collapse (local clicks while panel/app is key)
        let localClick = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            let loc = panel.convertPoint(fromScreen: event.locationInWindow) // not used for containment
            _ = loc
            if let win = event.window, win != panel {
                Task { @MainActor in self.state.collapse() }
            }
            return event
        }
        // Global clicks in other apps -> collapse if expanded
        let globalClick = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // Small delay so a click on the menu-bar extra still toggles cleanly
                try? await Task.sleep(nanoseconds: 120_000_000)
                self.state.collapse()
            }
        }
        // Esc to collapse (when panel is key)
        let localKey = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                Task { @MainActor in self?.state.collapse() }
                return nil
            }
            return event
        }
        eventMonitors = [localClick, globalClick, localKey].compactMap { $0 }
    }

    private func observeScreens() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.geometry.detectScreen()
                self.geometry.resize(expanded: self.state.isExpanded, animated: false)
            }
        }
    }
}
