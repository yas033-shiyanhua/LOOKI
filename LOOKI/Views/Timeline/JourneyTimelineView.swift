import AVKit
import Photos
import SwiftUI
import UIKit

struct JourneyTimelineView: View {
    @EnvironmentObject private var store: JourneyStore
    let journeyID: UUID
    @State private var captureToDelete: JourneyCapture?
    @State private var showDeleteConfirmation = false

    var body: some View {
        Group {
            if let journey = store.journey(with: journeyID) {
                journeyContent(journey)
            } else {
                if #available(iOS 17.0, *) {
                    ContentUnavailableView("Journey not found", systemImage: "photo.stack")
                } else {
                    // Fallback on earlier versions
                }
            }
        }
    }

    private func journeyContent(_ journey: Journey) -> some View {
        List {
            continueSection(journey)
            timelineSection(journey)
            exportSection(journey)
        }
        .navigationTitle(journey.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    JourneySettingsView(journeyID: journey.id)
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Journey Settings")
            }
        }
        .confirmationDialog("Delete capture?", isPresented: $showDeleteConfirmation) {
            Button("Delete Capture", role: .destructive) {
                if let captureToDelete {
                    try? store.deleteCapture(captureToDelete.id, in: journey.id)
                }
            }
        } message: {
            Text("This removes the photo from this Journey.")
        }
    }

    private func continueSection(_ journey: Journey) -> some View {
        Section {
            NavigationLink {
                CaptureFlowView(journeyID: journey.id, mode: .continueJourney)
            } label: {
                Label("Continue Journey", systemImage: "camera.viewfinder")
                    .font(.headline)
            }
        }
    }

    private func timelineSection(_ journey: Journey) -> some View {
        Section("Timeline") {
            ForEach(journey.sortedCaptures) { capture in
                CaptureTimelineRow(journey: journey, capture: capture)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !capture.isAnchor {
                            Button(role: .destructive) {
                                captureToDelete = capture
                                showDeleteConfirmation = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
            }
        }
    }

    private func exportSection(_ journey: Journey) -> some View {
        let canExport = journey.captures.count >= 2
        let imageURLs = journey.sortedCaptures.compactMap { store.imageURL(for: $0) }
        let footer = canExport ? "Preview speed before saving or sharing." : "Add at least two captures to export a video."

        return Section {
            NavigationLink {
                ExportPreviewView(
                    imageURLs: imageURLs,
                    aspectRatio: journey.aspectRatio,
                    journeyName: journey.name
                )
            } label: {
                Label("Make Video", systemImage: "film")
            }
            .disabled(!canExport)
        } footer: {
            Text(footer)
        }
    }
}

private struct ExportPreviewView: View {
    let imageURLs: [URL]
    let aspectRatio: JourneyAspectRatio
    let journeyName: String

    @State private var selectedSpeed = TimelapseSpeedOption.one
    @State private var customSeconds = 1.5
    @State private var previewURL: URL?
    @State private var player: AVPlayer?
    @State private var isGenerating = false
    @State private var exportMessage: String?
    @State private var showExportOptions = false
    @State private var showShareSheet = false
    @State private var shareURL: URL?
    @State private var currentQuote: Quote?

    private let quoteService = QuoteService()

    private var secondsPerPhoto: Double {
        selectedSpeed == .custom ? customSeconds : selectedSpeed.seconds
    }

    private var estimatedLength: Double {
        Double(imageURLs.count) * secondsPerPhoto
    }

    private var isShowingExportMessage: Binding<Bool> {
        Binding(
            get: { exportMessage != nil },
            set: { if !$0 { exportMessage = nil } }
        )
    }

    var body: some View {
        List {
            Section {
                ZStack {
                    if let player {
                        VideoPlayer(player: player)
                    } else {
                        ContentUnavailableView("Preparing preview", systemImage: "film")
                    }
                }
                .aspectRatio(aspectRatio.value ?? JourneyAspectRatio.threeFour.value ?? 0.75, contentMode: .fit)
                .listRowInsets(EdgeInsets())
            }

            Section("Speed") {
                Picker("Photo Duration", selection: $selectedSpeed) {
                    ForEach(TimelapseSpeedOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }

                if selectedSpeed == .custom {
                    Stepper(value: $customSeconds, in: 0.1...5.0, step: 0.1) {
                        Text("\(formatted(customSeconds)) sec per photo")
                    }
                }

                Text("\(imageURLs.count) photos x \(formatted(secondsPerPhoto)) sec = \(formatted(estimatedLength)) sec video")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if isGenerating, let currentQuote {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\"\(currentQuote.quote)\"")
                            .font(.subheadline)

                        Text(currentQuote.author)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                Button {
                    regeneratePreview()
                } label: {
                    Label(isGenerating ? "Generating Preview..." : "Regenerate Preview", systemImage: "arrow.clockwise")
                }
                .disabled(isGenerating)

                Button {
                    showExportOptions = true
                } label: {
                    Label("Download / Share", systemImage: "square.and.arrow.up")
                        .font(.headline)
                }
                .disabled(previewURL == nil || isGenerating)
            }
        }
        .navigationTitle("Export Preview")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: previewGenerationID) {
            await generatePreview()
        }
        .task(id: isGenerating) {
            await rotateQuotesWhileGenerating()
        }
        .alert("Timelapse", isPresented: isShowingExportMessage) {
            Button("OK") { exportMessage = nil }
        } message: {
            Text(exportMessage ?? "")
        }
        .confirmationDialog("Download / Share", isPresented: $showExportOptions) {
            Button("Save to Photos") {
                if let previewURL {
                    saveExportedVideoToPhotos(previewURL)
                }
            }

            Button("Share") {
                shareURL = previewURL
                showShareSheet = true
            }

            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareURL {
                ShareSheet(items: [shareURL])
            }
        }
    }

    private var previewGenerationID: String {
        "\(selectedSpeed.rawValue)-\(customSeconds)"
    }

    private func regeneratePreview() {
        Task {
            await generatePreview()
        }
    }

    @MainActor
    private func generatePreview() async {
        guard imageURLs.count >= 2 else { return }
        isGenerating = true
        player?.pause()
        currentQuote = quoteService.randomExportLoadingQuote()

        do {
            let outputURL = try await TimelapseExporter().export(
                imageURLs: imageURLs,
                aspectRatio: aspectRatio,
                journeyName: journeyName,
                secondsPerPhoto: secondsPerPhoto
            )
            previewURL = outputURL
            player = AVPlayer(url: outputURL)
            isGenerating = false
        } catch {
            exportMessage = "LOOKI could not generate this preview."
            isGenerating = false
        }
    }

    @MainActor
    private func rotateQuotesWhileGenerating() async {
        guard isGenerating else { return }

        while isGenerating && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard isGenerating, !Task.isCancelled else { return }
            currentQuote = quoteService.randomExportLoadingQuote(excluding: currentQuote)
        }
    }

    private func saveExportedVideoToPhotos(_ url: URL) {
        Task {
            do {
                try await saveVideoToPhotos(url)
                await MainActor.run {
                    exportMessage = "Saved to Photos."
                }
            } catch {
                await MainActor.run {
                    exportMessage = "LOOKI could not save this video to Photos."
                }
            }
        }
    }

    private func saveVideoToPhotos(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw CocoaError(.userCancelled)
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }

    private func formatted(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1)))
    }
}

private enum TimelapseSpeedOption: String, CaseIterable, Identifiable {
    case pointTwo
    case pointFive
    case one
    case two
    case custom

    var id: String { rawValue }

    var seconds: Double {
        switch self {
        case .pointTwo:
            0.2
        case .pointFive:
            0.5
        case .one:
            1.0
        case .two:
            2.0
        case .custom:
            1.0
        }
    }

    var title: String {
        switch self {
        case .pointTwo:
            "0.2 sec per photo"
        case .pointFive:
            "0.5 sec per photo"
        case .one:
            "1 sec per photo"
        case .two:
            "2 sec per photo"
        case .custom:
            "Custom"
        }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct CaptureTimelineRow: View {
    @EnvironmentObject private var store: JourneyStore
    let journey: Journey
    let capture: JourneyCapture

    var body: some View {
        HStack(spacing: 14) {
            PhotoImageView(image: store.image(for: capture))
                .capturedPhotoPreviewDisplayCorrection()
                .frame(width: 72, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(capture.isAnchor ? "Anchor" : capture.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.headline)
                    if capture.isAnchor {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(capture.date.formatted(date: .omitted, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                NavigationLink {
                    CaptureFlowView(journeyID: journey.id, mode: .replaceCapture(capture.id))
                } label: {
                    Label("Retake", systemImage: "arrow.triangle.2.circlepath.camera")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}
