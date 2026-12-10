import SwiftUI
import Intents

@main
struct U60PhoneApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .onContinueUserActivity("INStartCallIntent") { activity in
                    if let intent = activity.interaction?.intent as? INStartCallIntent,
                       let handle = intent.contacts?.first?.personHandle?.value {
                        store.startOutgoingCall(number: handle)
                    }
                }
        }
    }
}
