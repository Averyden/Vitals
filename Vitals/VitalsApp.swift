//
//  VitalsApp.swift
//  Vitals
//
//  Created by Avery on 24/12/2026.
//

import SwiftUI

@main
struct VitalsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // The real UI lives in the status item (see AppDelegate).
        // A Settings scene keeps SwiftUI happy without ever opening a window.
        Settings { EmptyView() }
    }
}
