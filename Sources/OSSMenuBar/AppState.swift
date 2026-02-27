import Foundation

@MainActor
final class AppState {
    static let shared = AppState()

    let viewModel: MenuBarViewModel

    private init() {
        viewModel = MenuBarViewModel()
    }
}
