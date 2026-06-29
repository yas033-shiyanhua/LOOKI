import SwiftUI

struct WelcomeView: View {
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Spacer()

            VStack(alignment: .leading, spacing: 14) {
                Text("LOOKI")
                    .font(.system(size: 52, weight: .bold, design: .rounded))

                Text("Recreate the same shot over time.")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 18) {
                Label("Create a Journey", systemImage: "plus.circle")
                Label("Use a guide", systemImage: "square.on.circle")
                Label("Capture the same frame later", systemImage: "camera.viewfinder")
            }
            .font(.headline)
            .foregroundStyle(.primary)

            Spacer()

            PrimaryButton(title: "Start", systemImage: "arrow.right", action: onContinue)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color(.systemBackground))
    }
}
