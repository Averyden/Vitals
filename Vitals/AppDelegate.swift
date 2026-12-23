//
//  AppDelegate.swift
//  Vitals
//
//  Created by Avery on 24/12/2026.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    // held strongly or the item vanishes
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: 30)
        statusItem = item

        guard let button = item.button else { fatalError("status item has no button") }
        button.title = "♥"

        let menu = NSMenu()
        let pause = NSMenuItem(title: "Pause", action: #selector(togglePause(_:)), keyEquivalent: "")
        pause.target = self
        menu.addItem(pause)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Vitals", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
    }

    @objc private func togglePause(_ sender: NSMenuItem) {
        sender.state = sender.state == .on ? .off : .on
    }

    @objc private func quit(_ sender: NSMenuItem) {
        NSApp.terminate(nil)
    }
}
