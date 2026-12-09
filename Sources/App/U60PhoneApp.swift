import SwiftUI

@main
struct U60PhoneApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
        }
    }
}
