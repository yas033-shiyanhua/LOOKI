import SwiftUI

struct OverlayGuideView: View {
    var settings: OverlaySettings
    var isEditing = false
    var onChanged: ((OverlaySettings) -> Void)?
    var onEnded: ((OverlaySettings) -> Void)?
    var onDragChanged: ((OverlaySettings) -> Void)?
    var onDragEnded: ((OverlaySettings) -> Void)?
    @State private var gestureStartSize: NormalizedSize?
    @State private var gestureSettings: OverlaySettings?
    @State private var isDragging = false
    @State private var isPinching = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * settings.size.width
            let height = proxy.size.height * settings.size.height
            let x = proxy.size.width * settings.position.x
            let y = proxy.size.height * settings.position.y

            guideContainer(width: width, height: height)
                .position(x: x, y: y)
                .gesture(combinedGesture(in: proxy.size))
        }
        .allowsHitTesting(isEditing)
    }

    private func guideContainer(width: CGFloat, height: CGFloat) -> some View {
        let hitWidth = max(width + 72, 96)
        let hitHeight = max(height + 72, 96)
        let isActive = isDragging || isPinching

        return ZStack {
            Rectangle()
                .fill(Color.clear)
                .frame(width: hitWidth, height: hitHeight)

            guideShape(for: settings.type)
                .stroke(
                    Color(.systemGray3).opacity(isActive ? min(settings.opacity + 0.3, 0.9) : settings.opacity),
                    style: StrokeStyle(lineWidth: isActive ? 4 : 3, lineCap: .round, lineJoin: .round, dash: [8, 7])
                )
                .frame(width: width, height: height)
                .rotationEffect(.degrees(settings.rotation))
                .shadow(color: .black.opacity(isActive ? 0.32 : 0.18), radius: isActive ? 4 : 2)
        }
        .frame(width: hitWidth, height: hitHeight)
        .contentShape(Rectangle())
    }

    private func guideShape(for type: OverlayGuideType) -> AnyShape {
        switch type {
        case .fullBody:
            AnyShape(FullBodyGuideShape())
        case .halfBody:
            AnyShape(HalfBodyGuideShape())
        case .head:
            AnyShape(Ellipse())
        }
    }

    private func combinedGesture(in size: CGSize) -> some Gesture {
        editDrag(in: size).simultaneously(with: editMagnification())
    }

    private func editDrag(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard isEditing else { return }
                isDragging = true
                var next = settings
                next.position = clampedPosition(
                    NormalizedPoint(
                        x: value.location.x / max(size.width, 1),
                        y: value.location.y / max(size.height, 1)
                    ),
                    guideSize: next.size
                )
                gestureSettings = next
                onChanged?(next)
                onDragChanged?(next)
            }
            .onEnded { _ in
                let final = gestureSettings ?? settings
                isDragging = false
                onEnded?(final)
                onDragEnded?(final)
                gestureSettings = nil
            }
    }

    private func editMagnification() -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                guard isEditing else { return }
                isPinching = true
                let startSize = gestureStartSize ?? settings.size
                gestureStartSize = startSize

                var next = settings
                next.size = NormalizedSize(
                    width: min(max(startSize.width * value, 0.1), 0.82),
                    height: min(max(startSize.height * value, 0.1), 0.82)
                )
                next.position = clampedPosition(next.position, guideSize: next.size)
                gestureSettings = next
                onChanged?(next)
            }
            .onEnded { _ in
                isPinching = false
                gestureStartSize = nil
                onEnded?(gestureSettings ?? settings)
                gestureSettings = nil
            }
    }

    private func clampedPosition(_ position: NormalizedPoint, guideSize: NormalizedSize) -> NormalizedPoint {
        let halfWidth = min(guideSize.width / 2, 0.45)
        let halfHeight = min(guideSize.height / 2, 0.45)
        return NormalizedPoint(
            x: min(max(position.x, halfWidth), 1 - halfWidth),
            y: min(max(position.y, halfHeight), 1 - halfHeight)
        )
    }
}

struct AnyShape: Shape {
    private let makePath: @Sendable (CGRect) -> Path

    init<S: Shape>(_ shape: S) {
        makePath = { rect in
            shape.path(in: rect)
        }
    }

    func path(in rect: CGRect) -> Path {
        makePath(rect)
    }
}

struct FullBodyGuideShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) * 0.28
        path.addRoundedRect(in: rect.insetBy(dx: rect.width * 0.18, dy: rect.height * 0.04), cornerSize: CGSize(width: radius, height: radius))
        return path
    }
}

struct HalfBodyGuideShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let head = CGRect(x: rect.midX - rect.width * 0.2, y: rect.minY, width: rect.width * 0.4, height: rect.height * 0.32)
        path.addEllipse(in: head)
        let chest = CGRect(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.4, width: rect.width * 0.84, height: rect.height * 0.5)
        path.addRoundedRect(in: chest, cornerSize: CGSize(width: rect.width * 0.32, height: rect.width * 0.32))
        return path
    }
}
