import AVFoundation
import SwiftUI
import UIKit

struct CaptureView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let aspectRatio: JourneyAspectRatio
    let overlaySettings: OverlaySettings?
    var isAnchorSetup = false
    var onOverlayChanged: ((OverlaySettings) -> Void)? = nil
    var onCapture: (UIImage) -> Void

    @StateObject private var camera = CameraManager()
    @State private var previewImage: UIImage?
    @State private var activeOverlaySettings = OverlaySettings.standard
    @State private var isGuideEditing = false
    @State private var lastCaptureFrame = CGRect.zero
    @State private var lastViewSize = CGSize.zero
    @State private var zoomGestureStartFactor: CGFloat?
    @State private var isCameraZooming = false

    var body: some View {
        GeometryReader { proxy in
            let captureFrame = captureFrameRect(in: proxy.size)

            ZStack {
                Color.black.ignoresSafeArea()

                if previewImage == nil {
                    previewContent
                        .ignoresSafeArea()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(cameraZoomGesture)
                }

                captureFrameLayer(frame: captureFrame)

                if previewImage == nil {
                    guideLayer(frame: captureFrame)
                }

                VStack(spacing: 0) {
                    topBar
                        .padding(.top, proxy.safeAreaInsets.top + 8)
                        .padding(.horizontal, 16)

                    guideModeBar
                        .padding(.top, 10)
                        .padding(.horizontal, 16)

                    zoomLabel
                        .padding(.top, 8)

                    Spacer()

                    bottomControls(captureFrame: captureFrame, viewSize: proxy.size)
                        .padding(.horizontal, 24)
                        .padding(.bottom, max(proxy.safeAreaInsets.bottom, 12) + 10)
                }
                .ignoresSafeArea(.keyboard)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            activeOverlaySettings = overlaySettings ?? .standard
            isGuideEditing = isAnchorSetup
            if camera.authorizationStatus == .notDetermined {
                camera.requestPermission()
            }
            camera.configure()
        }
        .onDisappear {
            camera.stop()
        }
        .onReceive(camera.$capturedImage) { image in
            guard let image else {
                previewImage = nil
                return
            }
            previewImage = image.cropped(to: lastCaptureFrame, in: lastViewSize, fallbackAspectRatio: aspectRatio)
        }
        .onReceive(camera.$authorizationStatus) { status in
            if status == .authorized {
                camera.configure()
            }
        }
    }

    @ViewBuilder
    private func captureFrameLayer(frame: CGRect) -> some View {
        if let previewImage {
            Image(uiImage: previewImage)
                .resizable()
                .scaledToFill()
                .capturedPhotoPreviewDisplayCorrection()
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .position(x: frame.midX, y: frame.midY)
        } else {
            Color.clear
                .frame(width: frame.width, height: frame.height)
                .overlay {
                    Rectangle()
                        .stroke(.white.opacity(0.38), lineWidth: 1)
                }
                .position(x: frame.midX, y: frame.midY)
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        #if targetEnvironment(simulator)
        SimulatorCameraPlaceholder()
        #else
        if camera.authorizationStatus == .authorized {
            CameraPreview(session: camera.session)
        } else {
            PermissionBlockedView()
        }
        #endif
    }

    private var topBar: some View {
        ZStack {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 42, height: 42)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .accessibilityLabel("Cancel")

                Spacer()

                if previewImage == nil && isGuideEditing {
                    addGuideMenu
                }
            }

            Text(aspectRatio.rawValue)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.black.opacity(0.35), in: Capsule())
        }
    }

    private var addGuideMenu: some View {
        Menu {
            Button {
                addSecondaryGuide(.head)
            } label: {
                Label("Head", systemImage: "oval")
            }

            Button {
                addSecondaryGuide(.halfBody)
            } label: {
                Label("Half Body", systemImage: "person.crop.rectangle")
            }

            Button {
                addSecondaryGuide(.fullBody)
            } label: {
                Label("Full Body", systemImage: "figure.stand")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 42, height: 42)
                .background(.black.opacity(0.35), in: Circle())
        }
        .accessibilityLabel("Add Guide")
    }

    @ViewBuilder
    private var guideModeBar: some View {
        if previewImage == nil {
            if isGuideEditing {
                HStack(spacing: 12) {
                    Text("Drag or pinch to set your guide")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.35), in: Capsule())

                    if !isAnchorSetup {
                        Button("Done") {
                            isGuideEditing = false
                            onOverlayChanged?(activeOverlaySettings)
                        }
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.92), in: Capsule())
                        .foregroundStyle(.black)
                    }
                }
            } else {
                HStack {
                    Spacer()
                    Button("Adjust Guide") {
                        isGuideEditing = true
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.35), in: Capsule())
                    .foregroundStyle(.white)
                }
            }
        }
    }

    private func bottomControls(captureFrame: CGRect, viewSize: CGSize) -> some View {
        HStack {
            if previewImage != nil {
                Button("Retake") {
                    previewImage = nil
                    camera.resetCapture()
                    camera.start()
                }
                .buttonStyle(.bordered)
                .tint(.white)

                Spacer()

                Button {
                    if let previewImage {
                        onOverlayChanged?(activeOverlaySettings)
                        onCapture(previewImage)
                    }
                } label: {
                    Label("Use Photo", systemImage: "checkmark")
                        .font(.headline)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
            } else {
                Spacer()

                Button {
                    lastCaptureFrame = captureFrame
                    lastViewSize = viewSize
                    camera.capturePhoto()
                } label: {
                    Circle()
                        .fill(.white)
                        .frame(width: 80, height: 80)
                        .overlay {
                            Circle()
                                .stroke(.black.opacity(0.25), lineWidth: 3)
                                .padding(7)
                        }
                }
                .accessibilityLabel("Take Photo")

                Spacer()
            }
        }
    }

    private var cameraZoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                guard previewImage == nil else { return }
                let startFactor = zoomGestureStartFactor ?? camera.zoomFactor
                zoomGestureStartFactor = startFactor
                isCameraZooming = true
                camera.setZoomFactor(startFactor * value)
            }
            .onEnded { _ in
                zoomGestureStartFactor = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    isCameraZooming = false
                }
            }
    }

    @ViewBuilder
    private var zoomLabel: some View {
        if previewImage == nil && isCameraZooming {
            Text(formattedZoomFactor)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.black.opacity(0.42), in: Capsule())
                .foregroundStyle(.white)
            .allowsHitTesting(false)
        }
    }

    private var formattedZoomFactor: String {
        let rounded = (camera.zoomFactor * 10).rounded() / 10
        if rounded == rounded.rounded() {
            return "\(Int(rounded))x"
        }
        return String(format: "%.1fx", rounded)
    }

    private func guideLayer(frame: CGRect) -> some View {
        ZStack {
            OverlayGuideView(settings: activeOverlaySettings, isEditing: isGuideEditing) { next in
                activeOverlaySettings = next
            } onEnded: { final in
                activeOverlaySettings = final
                onOverlayChanged?(final)
            }

            ForEach(activeOverlaySettings.secondaryGuides) { guide in
                OverlayGuideView(settings: guide.overlaySettings, isEditing: isGuideEditing) { next in
                    updateSecondaryGuide(guide.id, with: next, shouldSave: false)
                } onEnded: { final in
                    updateSecondaryGuide(guide.id, with: final, shouldSave: true)
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    private func addSecondaryGuide(_ type: OverlayGuideType) {
        let guideCount = activeOverlaySettings.secondaryGuides.count
        let xOffset = Double((guideCount % 3) - 1) * 0.12
        let yOffset = Double((guideCount / 3) % 3 - 1) * 0.09
        let guide = SecondaryGuideSettings(
            type: type,
            position: NormalizedPoint(
                x: min(max(0.5 + xOffset, 0.15), 0.85),
                y: min(max(0.5 + yOffset, 0.15), 0.85)
            ),
            size: defaultSecondaryGuideSize(for: type)
        )

        activeOverlaySettings.secondaryGuides.append(guide)
        onOverlayChanged?(activeOverlaySettings)
    }

    private func defaultSecondaryGuideSize(for type: OverlayGuideType) -> NormalizedSize {
        switch type {
        case .fullBody:
            NormalizedSize(width: 0.16, height: 0.24)
        case .halfBody:
            NormalizedSize(width: 0.22, height: 0.18)
        case .head:
            NormalizedSize(width: 0.18, height: 0.14)
        }
    }

    private func updateSecondaryGuide(_ id: UUID, with settings: OverlaySettings, shouldSave: Bool) {
        guard let index = activeOverlaySettings.secondaryGuides.firstIndex(where: { $0.id == id }) else { return }
        activeOverlaySettings.secondaryGuides[index] = activeOverlaySettings.secondaryGuides[index].updated(from: settings)

        if shouldSave {
            onOverlayChanged?(activeOverlaySettings)
        }
    }

    private func captureFrameRect(in size: CGSize) -> CGRect {
        let fallbackRatio = JourneyAspectRatio.nineSixteen.value ?? (9.0 / 16.0)
        let targetRatio = aspectRatio.value ?? fallbackRatio
        let viewRatio = size.width / max(size.height, 1)
        let frameSize: CGSize

        if viewRatio > targetRatio {
            frameSize = CGSize(width: size.height * targetRatio, height: size.height)
        } else {
            frameSize = CGSize(width: size.width, height: size.width / targetRatio)
        }

        return CGRect(
            x: (size.width - frameSize.width) / 2,
            y: (size.height - frameSize.height) / 2,
            width: frameSize.width,
            height: frameSize.height
        )
    }
}

private struct SimulatorCameraPlaceholder: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.black)

            VStack(spacing: 12) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 42, weight: .semibold))

                Text("Camera preview is available on a real iPhone.")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .foregroundStyle(.white.opacity(0.82))
        }
    }
}

private struct PermissionBlockedView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera")
                .font(.largeTitle)
            Text("Camera access is needed")
                .font(.headline)
            Text("Enable camera access in Settings to capture a Journey.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}

enum CaptureFlowMode {
    case continueJourney
    case replaceCapture(UUID)
}

struct CaptureFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: JourneyStore
    let journeyID: UUID
    let mode: CaptureFlowMode

    var body: some View {
        if let journey = store.journey(with: journeyID) {
            CaptureView(
                title: journey.name,
                aspectRatio: journey.aspectRatio,
                overlaySettings: journey.overlaySettings,
                isAnchorSetup: journey.captures.isEmpty,
                onOverlayChanged: { overlay in
                    try? store.updateOverlay(overlay, for: journeyID)
                },
                onCapture: { image in
                    do {
                        switch mode {
                        case .continueJourney:
                            try store.addCapture(to: journeyID, image: image)
                        case .replaceCapture(let captureID):
                            try store.replaceCapture(captureID, in: journeyID, with: image)
                        }
                        dismiss()
                    } catch {
                        store.lastError = "LOOKI could not save that capture."
                    }
                }
            )
        } else {
            Text("Journey not found")
        }
    }
}

private extension UIImage {
    func cropped(to captureFrame: CGRect, in viewSize: CGSize, fallbackAspectRatio: JourneyAspectRatio) -> UIImage {
        let source = normalizedUpOrientation()
        guard let cgImage = source.cgImage else { return self }

        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        let sourceSize = CGSize(width: imageWidth, height: imageHeight)

        let cropRect: CGRect
        if captureFrame.isEmpty || viewSize == .zero {
            cropRect = source.centerCropRect(to: fallbackAspectRatio)
        } else {
            cropRect = source.aspectFillCropRect(
                sourceSize: sourceSize,
                viewSize: viewSize,
                visibleFrame: captureFrame
            )
        }

        guard let croppedCGImage = cgImage.cropping(to: cropRect.integral) else { return self }
        return UIImage(cgImage: croppedCGImage, scale: source.scale, orientation: .up)
    }

    private func aspectFillCropRect(sourceSize: CGSize, viewSize: CGSize, visibleFrame: CGRect) -> CGRect {
        let scale = max(viewSize.width / sourceSize.width, viewSize.height / sourceSize.height)
        let displayedSize = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        let displayedOrigin = CGPoint(
            x: (viewSize.width - displayedSize.width) / 2,
            y: (viewSize.height - displayedSize.height) / 2
        )

        let cropRect = CGRect(
            x: (visibleFrame.minX - displayedOrigin.x) / scale,
            y: (visibleFrame.minY - displayedOrigin.y) / scale,
            width: visibleFrame.width / scale,
            height: visibleFrame.height / scale
        )

        return cropRect.intersection(CGRect(origin: .zero, size: sourceSize))
    }

    private func centerCropRect(to aspectRatio: JourneyAspectRatio) -> CGRect {
        guard let targetRatio = aspectRatio.value ?? JourneyAspectRatio.threeFour.value,
              let cgImage else { return .zero }

        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        let imageRatio = imageWidth / imageHeight
        let cropSize: CGSize

        if imageRatio > targetRatio {
            cropSize = CGSize(width: imageHeight * targetRatio, height: imageHeight)
        } else {
            cropSize = CGSize(width: imageWidth, height: imageWidth / targetRatio)
        }

        let cropOrigin = CGPoint(
            x: (imageWidth - cropSize.width) / 2,
            y: (imageHeight - cropSize.height) / 2
        )
        return CGRect(origin: cropOrigin, size: cropSize)
    }
}
