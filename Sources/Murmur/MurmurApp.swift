import SwiftUI

@main
struct MurmurApp: App {
    @State private var controller = DictationController()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(controller: controller)
        } label: {
            Image(nsImage: controller.menuBarIcon)
        }
        .menuBarExtraStyle(.window)
    }
}
