import SwiftUI
import UIKit

struct PhotoImageView: View {
    let image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(Color(.secondarySystemBackground))
                    .overlay {
                        Image(systemName: "photo")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .clipped()
    }
}

extension View {
    func capturedPhotoPreviewDisplayCorrection() -> some View {
        rotationEffect(.degrees(180))
    }
}
