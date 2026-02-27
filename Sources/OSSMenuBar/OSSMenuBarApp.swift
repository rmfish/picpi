import AppKit
import SwiftUI

@main
struct PicPiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        Settings {
            SettingsView(viewModel: AppState.shared.viewModel)
                .frame(width: 500, height: 420)
        }
    }
}
