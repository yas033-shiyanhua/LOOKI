import SwiftUI

struct PermissionExplanationView: View {
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer()

            Image(systemName: "camera.viewfinder")
                .font(.system(size: 54, weight: .semibold))
                .symbolRenderingMode(.hierarchical)

            Text("LOOKI needs camera access")
                .font(.title.bold())

            Text("Your photos stay on this iPhone. Camera access is only used to capture anchors and follow-up photos for your Journeys.")
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            PrimaryButton(title: "Continue", systemImage: "checkmark", action: onContinue)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onAppear {
            ReminderScheduler().requestAuthorization()
        }
    }
}
