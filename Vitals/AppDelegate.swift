import AppKit
import MetalKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    // held strongly or the item vanishes
    private var statusItem: NSStatusItem!
    private var stats: StatsEngine!
    private var blobView: BlobView?
    private var dashboard: DashboardPopoverController?
    private var menu = NSMenu()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let engine = StatsEngine()
        engine.start()
        stats = engine

        // status item hugs the blob; the blob itself is scaled by the blobScale setting
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item

        guard let button = item.button else { fatalError("status item has no button") }
        button.title = ""

        let view = BlobView(frame: NSRect(x: 0, y: 0, width: 30, height: NSStatusBar.system.thickness),
                            stats: engine)
        view.autoresizingMask = [.width, .height]
        button.addSubview(view)
        view.draw() // first frame sometimes doesn't land on its own
        blobView = view

        let dash = DashboardPopoverController(stats: engine)
        dashboard = dash

        // the menu is only attached during a right click; an attached menu
        // swallows the button action and the popover would never see left clicks
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.target = self
        button.action = #selector(clicked(_:))

        let pause = NSMenuItem(title: "Pause", action: #selector(togglePause(_:)), keyEquivalent: "")
        pause.target = self
        menu.addItem(pause)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Vitals", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        menu.delegate = self

        if ProcessInfo.processInfo.environment["VITALS_BIG"] != nil {
            openBigDebugWindow(engine)
        }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            statusItem.menu = menu
            sender.performClick(nil)
            statusItem.menu = nil
        } else if let dash = dashboard {
            if dash.popover.isShown {
                dash.popover.performClose(nil)
                return
            }
            // accessory apps need this for the popover to become key / dismiss on outside click
            NSApp.activate(ignoringOtherApps: true)
            dash.show(anchor: sender)
        }
    }

    private func openBigDebugWindow(_ engine: StatsEngine) {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 600, height: 600),
                              styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
        window.title = "Vitals — debug"
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        let view = BlobView(frame: NSRect(x: 0, y: 0, width: 600, height: 600), stats: engine)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func togglePause(_ sender: NSMenuItem) {
        stats.paused.toggle()
        sender.title = stats.paused ? "Resume" : "Pause"
        sender.state = stats.paused ? .on : .off
    }

    @objc private func quit(_ sender: NSMenuItem) {
        NSApp.terminate(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let pause = menu.item(at: 0) else { return }
        pause.title = stats.paused ? "Resume" : "Pause"
        pause.state = stats.paused ? .on : .off
    }
}
