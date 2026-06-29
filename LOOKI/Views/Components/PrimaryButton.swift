import SwiftUI

struct PrimaryButton: View {
    var title: String
    var systemImage: String?
    var isDisabled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage ?? "arrow.right")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
        }
        .buttonStyle(.borderedProminent)
        .tint(.black)
        .disabled(isDisabled)
    }
}
