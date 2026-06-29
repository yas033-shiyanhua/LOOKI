import SwiftUI

@main
struct LOOKIApp: App {
    @StateObject private var journeyStore = JourneyStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(journeyStore)
        }
    }
}
