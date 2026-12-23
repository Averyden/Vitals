import AppKit
import MetalKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    // held strongly or the item vanishes
    private var statusItem: NSStatusItem!
    private var blobView: BlobView?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let stats = StatsEngine()
        stats.start()

        let item = NSStatusBar.system.statusItem(withLength: 30)
        statusItem = item

        guard let button = item.button else { fatalError("status item has no button") }
        button.title = ""

        let view = BlobView(frame: NSRect(x: 0, y: 0, width: 30, height: NSStatusBar.system.thickness),
                            stats: stats)
        view.autoresizingMask = [.width, .height]
        button.addSubview(view)
        view.draw() // first frame sometimes doesn't land on its own
        blobView = view

        let menu = NSMenu()
        let pause = NSMenuItem(title: "Pause", action: #selector(togglePause(_:)), keyEquivalent: "")
        pause.target = self
        menu.addItem(pause)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Vitals", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu

        if ProcessInfo.processInfo.environment["VITALS_BIG"] != nil {
            openBigDebugWindow(stats)
        }
    }

    private func openBigDebugWindow(_ stats: StatsEngine) {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 600, height: 600),
                              styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
        window.title = "Vitals — debug"
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        let view = BlobView(frame: NSRect(x: 0, y: 0, width: 600, height: 600), stats: stats)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func togglePause(_ sender: NSMenuItem) {
        blobView?.userPaused.toggle()
        sender.state = sender.state == .on ? .off : .on
    }

    @objc private func quit(_ sender: NSMenuItem) {
        NSApp.terminate(nil)
    }
}
