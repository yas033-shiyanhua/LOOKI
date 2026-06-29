import SwiftUI

struct RootView: View {
    @AppStorage("hasCompletedWelcome") private var hasCompletedWelcome = false
    @AppStorage("hasSeenPermissionExplanation") private var hasSeenPermissionExplanation = false

    var body: some View {
        Group {
            if !hasCompletedWelcome {
                WelcomeView {
                    hasCompletedWelcome = true
                }
            } else if !hasSeenPermissionExplanation {
                PermissionExplanationView {
                    hasSeenPermissionExplanation = true
                }
            } else {
                HomeView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
