import SwiftUI

struct RatioFrame<Content: View>: View {
    let ratio: JourneyAspectRatio
    @ViewBuilder var content: Content

    var body: some View {
        Group {
            if let value = ratio.value {
                content.aspectRatio(value, contentMode: .fit)
            } else {
                content.aspectRatio(3.0 / 4.0, contentMode: .fit)
            }
        }
    }
}
