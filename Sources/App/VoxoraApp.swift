import SwiftUI
import Intents

@main
struct VoxoraApp: App {
    @State private var store = VoxoraStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .preferredColorScheme(store.themePreference.colorScheme)
                .onOpenURL { url in
                    store.handleExternalURL(url)
                }
                .onContinueUserActivity("INStartCallIntent") { activity in
                    if let intent = activity.interaction?.intent as? INStartCallIntent,
                       let handle = intent.contacts?.first?.personHandle?.value {
                        store.handleTrustedSystemCallIntent(number: handle)
                    }
                }
                .onContinueUserActivity("com.voxora.client.call") { activity in
                    if let number = activity.userInfo?["number"] as? String {
                        store.handleTrustedSystemCallIntent(number: number)
                    }
                }
        }
    }
}
