import Foundation
import UIKit

@MainActor
final class CreateJourneyDraft: ObservableObject {
    enum Step {
        case kind
        case name
        case template
        case ratio
        case anchor
        case overlay
    }

    @Published var step: Step = .kind
    @Published var kind: JourneyKind = .photo
    @Published var name = ""
    @Published var template: JourneyTemplate = .custom
    @Published var aspectRatio: JourneyAspectRatio = .threeFour
    @Published var anchorImage: UIImage?
    @Published var overlaySettings: OverlaySettings = .standard

    var canContinueFromName: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
