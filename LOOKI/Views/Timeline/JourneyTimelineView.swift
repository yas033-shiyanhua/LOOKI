import AVKit
import CoreLocation
import Photos
import SwiftUI
import UniformTypeIdentifiers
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
            if journey.kind == .photo {
                saveVideoSection(journey)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            if journey.kind == .photo {
                NavigationLink {
                    CaptureFlowView(journeyID: journey.id, mode: .continueJourney)
                } label: {
                    Label("Continue Journey", systemImage: "camera.viewfinder")
                        .font(.headline)
                }
            } else {
                NavigationLink {
                    if journey.kind == .video {
                        VideoCaptureFlowView(journeyID: journey.id)
                    } else {
                        VoiceJourneyCaptureView(journeyID: journey.id)
                    }
                } label: {
                    Label(journey.kind == .video ? "Record Video" : "Record Voice", systemImage: journey.kind.symbolName)
                        .font(.headline)
                }
            }
        }
    }

    private func timelineSection(_ journey: Journey) -> some View {
        Section("Timeline") {
            if journey.sortedCaptures.isEmpty {
                Text("Nothing saved yet.")
                    .foregroundStyle(.secondary)
            } else {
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
    }

    private func saveVideoSection(_ journey: Journey) -> some View {
        let canExport = journey.captures.count >= 2
        let imageURLs = journey.sortedCaptures.compactMap { store.imageURL(for: $0) }
        let originalSoundURLs = journey.sortedCaptures.map { store.originalSoundURL(for: $0) }
        let footer = canExport ? "Preview before saving or sharing." : "Add at least two photos to make a video."

        return Section {
            NavigationLink {
                SaveVideoPreviewView(
                    imageURLs: imageURLs,
                    captureDates: journey.sortedCaptures.map(\.date),
                    originalSoundURLs: originalSoundURLs,
                    aspectRatio: journey.aspectRatio,
                    journeyName: journey.name
                )
            } label: {
                Label("Save Video", systemImage: "film")
            }
            .disabled(!canExport)
        } footer: {
            Text(footer)
        }
    }
}

private struct SaveVideoPreviewView: View {
    let imageURLs: [URL]
    let captureDates: [Date]
    let originalSoundURLs: [URL?]
    let aspectRatio: JourneyAspectRatio
    let journeyName: String

    @StateObject private var locationProvider = TimestampLocationProvider()
    @StateObject private var voiceRecorder = VoiceRecorder()
    @State private var selectedSpeed = TimelapseSpeedOption.one
    @State private var customSeconds = 1.5
    @State private var musicURL: URL?
    @State private var musicFileName = ""
    @State private var showMusicImporter = false
    @State private var timestampText = ""
    @State private var timestampSize = 1.0
    @State private var timestampPinchStartSize = 1.0
    @State private var timestampPosition = CGPoint(x: 0.86, y: 0.92)
    @State private var timestampDragStartPosition = CGPoint(x: 0.86, y: 0.92)
    @State private var timestampFont = TimestampFontOption.rounded
    @State private var includeLocationInTimestamp = false
    @State private var previewURL: URL?
    @State private var player: AVPlayer?
    @State private var isGenerating = false
    @State private var saveMessage: String?
    @State private var showShareSheet = false
    @State private var shareURL: URL?
    @State private var currentQuote: Quote?
    @State private var includeMusic = false
    @State private var includeVoice = false
    @State private var includeCaptions = false
    @State private var includeTimestamp = false
    @State private var includeOriginalSound = false

    private let quoteService = QuoteService()

    private var secondsPerPhoto: Double {
        selectedSpeed == .custom ? customSeconds : selectedSpeed.seconds
    }

    private var estimatedLength: Double {
        Double(imageURLs.count) * secondsPerPhoto
    }

    private var autoCaptionText: String {
        guard let firstDate = captureDates.first, let lastDate = captureDates.last else {
            return "\(journeyName), \(imageURLs.count) photos."
        }

        if Calendar.current.isDate(firstDate, inSameDayAs: lastDate) {
            return "\(journeyName), \(imageURLs.count) photos from \(firstDate.formatted(date: .abbreviated, time: .omitted))."
        }

        return "\(journeyName), \(imageURLs.count) photos from \(firstDate.formatted(date: .abbreviated, time: .omitted)) to \(lastDate.formatted(date: .abbreviated, time: .omitted))."
    }

    private var isShowingSaveMessage: Binding<Bool> {
        Binding(
            get: { saveMessage != nil },
            set: { if !$0 { saveMessage = nil } }
        )
    }

    var body: some View {
        List {
            Section("Preview") {
                GeometryReader { geometry in
                    ZStack {
                        if let player {
                            VideoPlayer(player: player)
                        } else {
                            ContentUnavailableView("Preparing preview", systemImage: "film")
                        }

                        if includeTimestamp, let previewTimestampText {
                            TimestampWatermarkOverlay(
                                text: previewTimestampText,
                                fontOption: timestampFont,
                                scale: timestampSize
                            )
                            .position(
                                x: geometry.size.width * timestampPosition.x,
                                y: geometry.size.height * timestampPosition.y
                            )
                            .gesture(timestampDragGesture(in: geometry.size))
                            .simultaneousGesture(timestampScaleGesture)
                            .accessibilityLabel("Timestamp")
                            .accessibilityHint("Drag or pinch to adjust")
                        }
                    }
                }
                .aspectRatio(aspectRatio.value ?? JourneyAspectRatio.threeFour.value ?? 0.75, contentMode: .fit)
                .listRowInsets(EdgeInsets())
            }

            Section("Edit") {
                Toggle(isOn: $includeMusic) {
                    Label("Music", systemImage: "music.note")
                }

                if includeMusic {
                    Button {
                        showMusicImporter = true
                    } label: {
                        Label(musicURL == nil ? "Choose Music" : "Change Music", systemImage: "folder")
                    }

                    if !musicFileName.isEmpty {
                        Text(musicFileName)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Text("Use music you own or music with a license that allows your use.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Toggle(isOn: $includeVoice) {
                    Label("Voice", systemImage: "waveform")
                }

                if includeVoice {
                    VoiceRecorderPanel(recorder: voiceRecorder)
                }

                Toggle(isOn: $includeCaptions) {
                    Label("Captions", systemImage: "captions.bubble")
                }

                if includeCaptions {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(autoCaptionText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        Button {
                            UIPasteboard.general.string = autoCaptionText
                        } label: {
                            Label("Copy Captions", systemImage: "doc.on.doc")
                        }
                        .font(.footnote.weight(.semibold))
                    }
                    .padding(.leading, 30)
                }

                Toggle(isOn: $includeTimestamp) {
                    Label("Timestamp", systemImage: "calendar")
                }

                if includeTimestamp {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Date", text: $timestampText)

                        Picker("Font", selection: $timestampFont) {
                            ForEach(TimestampFontOption.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }

                        Stepper("Size \(Int(timestampSize * 100))%", value: $timestampSize, in: 0.7...2.4, step: 0.1)

                        Toggle("Location", isOn: $includeLocationInTimestamp)
                            .onChange(of: includeLocationInTimestamp) { isOn in
                                if isOn {
                                    locationProvider.requestCurrentLocation()
                                }
                            }

                        if includeLocationInTimestamp {
                            Text(locationProvider.displayText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.leading, 30)
                }

                VideoEditToggleRow(
                    title: "Original Sound",
                    systemImage: "speaker.wave.2",
                    isOn: $includeOriginalSound,
                    detail: "Keep sound from video clips."
                )

                Picker("Photo Speed", selection: $selectedSpeed) {
                    ForEach(TimelapseSpeedOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }

                if selectedSpeed == .custom {
                    Stepper(value: $customSeconds, in: 0.1...5.0, step: 0.1) {
                        Text("\(formatted(customSeconds)) sec per photo")
                    }
                }

                LabeledContent("Video Quality", value: "Good")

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

            Section("Save") {
                Button {
                    regeneratePreview()
                } label: {
                    Label(isGenerating ? "Making Preview..." : "Update Preview", systemImage: "arrow.clockwise")
                }
                .disabled(isGenerating)

                Button {
                    saveFinalVideoToPhotos()
                } label: {
                    Label(isGenerating ? "Saving..." : "Save to Photos", systemImage: "square.and.arrow.down")
                        .font(.headline)
                }
                .disabled(imageURLs.count < 2 || isGenerating)

                Button {
                    shareFinalVideo()
                } label: {
                    Label(isGenerating ? "Preparing..." : "Share", systemImage: "square.and.arrow.up")
                }
                .disabled(imageURLs.count < 2 || isGenerating)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: previewGenerationID) {
            await generatePreview()
        }
        .task(id: isGenerating) {
            await rotateQuotesWhileGenerating()
        }
        .alert("Video", isPresented: isShowingSaveMessage) {
            Button("OK") { saveMessage = nil }
        } message: {
            Text(saveMessage ?? "")
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareURL {
                ShareSheet(items: [shareURL])
            }
        }
        .fileImporter(
            isPresented: $showMusicImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            handleMusicImport(result)
        }
    }

    private var previewGenerationID: String {
        [
            selectedSpeed.rawValue,
            "\(customSeconds)",
            includeCaptions ? autoCaptionText : "",
            includeMusic ? musicURL?.lastPathComponent ?? "" : "",
            includeVoice ? voiceRecorder.recordedURL?.lastPathComponent ?? "" : "",
            includeOriginalSound ? "originalSound" : ""
        ].joined(separator: "-")
    }

    private var previewTimestampText: String? {
        guard includeTimestamp else { return nil }

        let customText = timestampText.trimmingCharacters(in: .whitespacesAndNewlines)
        let dateText = captureDates.first?.formatted(date: .abbreviated, time: .omitted) ?? Date().formatted(date: .abbreviated, time: .omitted)
        let baseText = customText.isEmpty ? dateText : "\(customText) \(dateText)"

        if includeLocationInTimestamp, let locationText = locationProvider.resolvedLocationText {
            return "\(baseText) · \(locationText)"
        }

        return baseText
    }

    private var selectedAudioSources: [AudioExportSource] {
        var sources: [AudioExportSource] = []

        if includeMusic, let musicURL {
            sources.append(AudioExportSource(url: musicURL, loopsToFillVideo: true))
        }

        if includeVoice, !voiceRecorder.isRecording, let voiceURL = voiceRecorder.recordedURL {
            sources.append(AudioExportSource(url: voiceURL, loopsToFillVideo: false))
        }

        if includeOriginalSound {
            for (index, soundURL) in originalSoundURLs.enumerated() {
                guard let soundURL else { continue }
                sources.append(
                    AudioExportSource(
                        url: soundURL,
                        loopsToFillVideo: false,
                        startTime: Double(index) * secondsPerPhoto
                    )
                )
            }
        }

        return sources
    }

    private var timestampScaleGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                timestampSize = min(max(timestampPinchStartSize * value, 0.7), 2.4)
            }
            .onEnded { _ in
                timestampPinchStartSize = timestampSize
            }
    }

    private func timestampDragGesture(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard size.width > 0, size.height > 0 else { return }
                let nextX = timestampDragStartPosition.x + value.translation.width / size.width
                let nextY = timestampDragStartPosition.y + value.translation.height / size.height
                timestampPosition = CGPoint(
                    x: min(max(nextX, 0.08), 0.92),
                    y: min(max(nextY, 0.08), 0.92)
                )
            }
            .onEnded { _ in
                timestampDragStartPosition = timestampPosition
            }
    }

    private func regeneratePreview() {
        Task {
            await generatePreview()
        }
    }

    private func handleMusicImport(_ result: Result<[URL], Error>) {
        do {
            guard let selectedURL = try result.get().first else { return }
            let importedURL = try copyAudioIntoAppStorage(from: selectedURL)
            musicURL = importedURL
            musicFileName = importedURL.lastPathComponent
            regeneratePreview()
        } catch {
            saveMessage = "LOOKI could not use this music file."
        }
    }

    private func copyAudioIntoAppStorage(from sourceURL: URL) throws -> URL {
        let didStartAccessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("ImportedAudio", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let destinationURL = directory
            .appendingPathComponent("\(UUID().uuidString)-\(sourceURL.lastPathComponent)")
        try? FileManager.default.removeItem(at: destinationURL)
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        return destinationURL
    }

    @MainActor
    private func generatePreview() async {
        guard imageURLs.count >= 2 else { return }
        isGenerating = true
        player?.pause()
        currentQuote = quoteService.randomExportLoadingQuote()

        do {
            try configurePreviewAudioPlayback()
            let outputURL = try await TimelapseExporter().export(
                imageURLs: imageURLs,
                captureDates: captureDates,
                aspectRatio: aspectRatio,
                journeyName: journeyName,
                secondsPerPhoto: secondsPerPhoto,
                captionText: includeCaptions ? autoCaptionText : nil,
                timestampSettings: nil,
                audioSources: selectedAudioSources
            )
            previewURL = outputURL
            let nextPlayer = AVPlayer(url: outputURL)
            nextPlayer.volume = 1
            player = nextPlayer
            isGenerating = false
        } catch {
            saveMessage = "LOOKI could not make this preview."
            isGenerating = false
        }
    }

    @MainActor
    private func makeFinalVideo() async throws -> URL {
        isGenerating = true
        currentQuote = quoteService.randomExportLoadingQuote()

        do {
            try configurePreviewAudioPlayback()
            let outputURL = try await TimelapseExporter().export(
                imageURLs: imageURLs,
                captureDates: captureDates,
                aspectRatio: aspectRatio,
                journeyName: journeyName,
                secondsPerPhoto: secondsPerPhoto,
                captionText: includeCaptions ? autoCaptionText : nil,
                timestampSettings: includeTimestamp ? TimestampExportSettings(
                    customText: timestampText,
                    sizeScale: timestampSize,
                    fontName: timestampFont.fontName,
                    locationText: includeLocationInTimestamp ? locationProvider.resolvedLocationText : nil,
                    positionX: Double(timestampPosition.x),
                    positionY: Double(timestampPosition.y)
                ) : nil,
                audioSources: selectedAudioSources
            )
            if !selectedAudioSources.isEmpty {
                try await verifyExportedAudioTrack(in: outputURL)
            }
            isGenerating = false
            return outputURL
        } catch {
            isGenerating = false
            throw error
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

    private func saveFinalVideoToPhotos() {
        Task {
            do {
                let url = try await makeFinalVideo()
                try await writeVideoToPhotos(url)
                await MainActor.run {
                    saveMessage = "Saved to Photos."
                }
            } catch {
                await MainActor.run {
                    saveMessage = "LOOKI could not save this video to Photos."
                }
            }
        }
    }

    private func shareFinalVideo() {
        Task {
            do {
                let url = try await makeFinalVideo()
                await MainActor.run {
                    shareURL = url
                    showShareSheet = true
                }
            } catch {
                await MainActor.run {
                    saveMessage = "LOOKI could not prepare this video."
                }
            }
        }
    }

    private func writeVideoToPhotos(_ url: URL) async throws {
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

    private func configurePreviewAudioPlayback() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .moviePlayback, options: [])
        try session.setActive(true)
    }

    private func verifyExportedAudioTrack(in url: URL) async throws {
        let asset = AVURLAsset(url: url)
        let audioTracks = asset.tracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

private struct VideoEditToggleRow: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $isOn) {
                Label(title, systemImage: systemImage)
            }

            if isOn {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 30)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct VoiceJourneyCaptureView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: JourneyStore
    @StateObject private var recorder = VoiceRecorder()
    let journeyID: UUID

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 24)

            VoiceRecorderPanel(recorder: recorder)
                .padding(.horizontal, 20)

            if let recordedURL = recorder.recordedURL, !recorder.isRecording {
                Button {
                    saveVoice(recordedURL)
                } label: {
                    Label("Use Voice", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.black)
                .padding(.horizontal, 20)
            }

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Voice")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func saveVoice(_ url: URL) {
        do {
            try store.addMediaCapture(to: journeyID, mediaURL: url, mediaKind: .voice)
            dismiss()
        } catch {
            store.lastError = "LOOKI could not save that voice."
        }
    }
}

private struct VoiceRecorderPanel: View {
    @ObservedObject var recorder: VoiceRecorder

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: recorder.isRecording ? "waveform.circle.fill" : "waveform.circle")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(recorder.isRecording ? .red : .blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text(recorder.statusText)
                        .font(.subheadline.weight(.semibold))

                    Text(recorder.elapsedText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            VoiceWaveformView(levels: recorder.meterLevels, isActive: recorder.isRecording || recorder.isPlaying)
                .frame(height: 54)

            HStack(spacing: 10) {
                Button {
                    if recorder.isRecording {
                        recorder.stop()
                    } else {
                        recorder.start()
                    }
                } label: {
                    Label(
                        recorder.isRecording ? "Stop" : recorder.recordedURL == nil ? "Record Voice" : "Record Again",
                        systemImage: recorder.isRecording ? "stop.fill" : "mic.fill"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(recorder.isRecording ? .red : .blue)

                if recorder.recordedURL != nil, !recorder.isRecording {
                    Button {
                        recorder.togglePlayback()
                    } label: {
                        Label(recorder.isPlaying ? "Stop" : "Play", systemImage: recorder.isPlaying ? "stop.fill" : "play.fill")
                            .labelStyle(.iconOnly)
                            .frame(width: 44)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityLabel(recorder.isPlaying ? "Stop voice preview" : "Play voice preview")

                    Button(role: .destructive) {
                        recorder.deleteRecording()
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 44)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityLabel("Delete Voice")
                }
            }

            if recorder.recordedURL != nil, !recorder.isRecording {
                Text("Play it back before you use it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct VoiceWaveformView: View {
    let levels: [CGFloat]
    let isActive: Bool

    var body: some View {
        GeometryReader { geometry in
            let barCount = max(levels.count, 1)
            let spacing: CGFloat = 3
            let barWidth = max((geometry.size.width - CGFloat(barCount - 1) * spacing) / CGFloat(barCount), 3)

            HStack(alignment: .center, spacing: spacing) {
                ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                    Capsule()
                        .fill(isActive ? Color.blue : Color.gray.opacity(0.45))
                        .frame(width: barWidth, height: max(5, geometry.size.height * level))
                        .animation(.easeOut(duration: 0.08), value: level)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .accessibilityLabel("Voice level")
    }
}

private struct TimestampWatermarkOverlay: View {
    let text: String
    let fontOption: TimestampFontOption
    let scale: Double

    var body: some View {
        Text(text)
            .font(fontOption.swiftUIFont(size: 13 * scale))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .padding(.horizontal, 12 * scale)
            .padding(.vertical, 7 * scale)
            .background(.black.opacity(0.42), in: Capsule())
            .contentShape(Rectangle())
    }
}

@MainActor
private final class VoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published private(set) var isRecording = false
    @Published private(set) var isPlaying = false
    @Published private(set) var recordedURL: URL?
    @Published private(set) var statusText = "No voice recorded."
    @Published private(set) var elapsedText = "0:00"
    @Published private(set) var meterLevels = Array(repeating: CGFloat(0.08), count: 24)

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var meterTimer: Timer?
    private var recordingStartDate: Date?
    private var pendingRecordingURL: URL?

    func start() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] isAllowed in
            Task { @MainActor in
                guard let self else { return }
                guard isAllowed else {
                    self.statusText = "Microphone permission is off."
                    return
                }

                self.startRecording()
            }
        }
    }

    func stop() {
        recorder?.stop()
        recorder = nil
        isRecording = false
        stopMetering()
        if recordedURL != nil {
            statusText = "Voice recorded."
        }
    }

    func deleteRecording() {
        stop()
        stopPlayback()
        if let recordedURL {
            try? FileManager.default.removeItem(at: recordedURL)
        }
        recordedURL = nil
        statusText = "No voice recorded."
        elapsedText = "0:00"
        meterLevels = Array(repeating: CGFloat(0.08), count: 24)
    }

    func togglePlayback() {
        if isPlaying {
            stopPlayback()
        } else {
            playRecording()
        }
    }

    private func startRecording() {
        do {
            stopPlayback()
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = try recordingURL()
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]

            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.delegate = self
            recorder.isMeteringEnabled = true
            recorder.record()

            self.recorder = recorder
            pendingRecordingURL = url
            recordedURL = nil
            isRecording = true
            statusText = "Recording..."
            recordingStartDate = Date()
            startMetering()
        } catch {
            statusText = "LOOKI could not start recording."
        }
    }

    private func playRecording() {
        guard let recordedURL else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
            try session.setActive(true)

            let player = try AVAudioPlayer(contentsOf: recordedURL)
            player.delegate = self
            player.prepareToPlay()
            player.play()
            self.player = player
            isPlaying = true
            statusText = "Playing voice..."
        } catch {
            statusText = "LOOKI could not play that voice."
            isPlaying = false
        }
    }

    private func stopPlayback() {
        player?.stop()
        player = nil
        if isPlaying {
            statusText = recordedURL == nil ? "No voice recorded." : "Voice recorded."
        }
        isPlaying = false
    }

    private func startMetering() {
        stopMetering()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateMeter()
            }
        }
    }

    private func stopMetering() {
        meterTimer?.invalidate()
        meterTimer = nil
        recordingStartDate = nil
    }

    private func updateMeter() {
        guard let recorder else { return }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)
        let normalizedPower = max(0.06, min(1.0, CGFloat((power + 55) / 55)))
        meterLevels.removeFirst()
        meterLevels.append(normalizedPower)

        if let recordingStartDate {
            elapsedText = formattedElapsed(Date().timeIntervalSince(recordingStartDate))
        }
    }

    private func formattedElapsed(_ seconds: TimeInterval) -> String {
        let totalSeconds = max(0, Int(seconds.rounded()))
        return "\(totalSeconds / 60):\(String(format: "%02d", totalSeconds % 60))"
    }

    private func recordingURL() throws -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("VoiceRecordings", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("voice-\(UUID().uuidString).m4a")
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            isRecording = false
            stopMetering()
            if flag {
                recordedURL = pendingRecordingURL
                statusText = "Voice recorded. Play it back."
            } else {
                if let pendingRecordingURL {
                    try? FileManager.default.removeItem(at: pendingRecordingURL)
                }
                recordedURL = nil
                statusText = "Recording failed."
            }
            pendingRecordingURL = nil
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.player = nil
            isPlaying = false
            statusText = recordedURL == nil ? "No voice recorded." : "Voice recorded."
        }
    }
}

private final class TimestampLocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var displayText = "Finding location..."
    @Published private(set) var resolvedLocationText: String?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestCurrentLocation() {
        switch manager.authorizationStatus {
        case .notDetermined:
            displayText = "Allow location to add it."
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            displayText = "Finding location..."
            manager.requestLocation()
        case .denied, .restricted:
            displayText = "Location is off."
            resolvedLocationText = nil
        @unknown default:
            displayText = "Location unavailable."
            resolvedLocationText = nil
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            displayText = "Location unavailable."
            resolvedLocationText = nil
            return
        }

        let coordinateText = String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
        resolvedLocationText = coordinateText
        displayText = coordinateText

        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let self, let placemark = placemarks?.first else { return }
            let pieces = [placemark.locality, placemark.administrativeArea]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
            guard !pieces.isEmpty else { return }

            let placeText = pieces.joined(separator: ", ")
            DispatchQueue.main.async {
                self.resolvedLocationText = placeText
                self.displayText = placeText
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        displayText = "Location unavailable."
        resolvedLocationText = nil
    }
}

private enum MVPStockMusicTrack: String, CaseIterable, Identifiable {
    case morningLight
    case softWalk
    case smallSteps
    case homeMovie
    case warmRoom
    case clearDay
    case quietPulse
    case gentleMotion
    case littleWins
    case slowSun

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morningLight:
            "Morning Light"
        case .softWalk:
            "Soft Walk"
        case .smallSteps:
            "Small Steps"
        case .homeMovie:
            "Home Movie"
        case .warmRoom:
            "Warm Room"
        case .clearDay:
            "Clear Day"
        case .quietPulse:
            "Quiet Pulse"
        case .gentleMotion:
            "Gentle Motion"
        case .littleWins:
            "Little Wins"
        case .slowSun:
            "Slow Sun"
        }
    }

    var credit: String {
        "Open-license music slot. Audio file not bundled yet."
    }
}

private enum TimestampFontOption: String, CaseIterable, Identifiable {
    case rounded
    case classic
    case mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rounded:
            "Rounded"
        case .classic:
            "Classic"
        case .mono:
            "Mono"
        }
    }

    var fontName: String {
        switch self {
        case .rounded:
            "rounded"
        case .classic:
            "classic"
        case .mono:
            "mono"
        }
    }

    func swiftUIFont(size: CGFloat) -> Font {
        switch self {
        case .rounded:
            .system(size: size, weight: .semibold, design: .rounded)
        case .classic:
            .custom("Georgia-Bold", size: size)
        case .mono:
            .system(size: size, weight: .semibold, design: .monospaced)
        }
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
            CaptureTimelineThumbnail(image: store.image(for: capture), mediaKind: capture.mediaKind)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(rowTitle)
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

                if journey.kind == .photo {
                    NavigationLink {
                        CaptureFlowView(journeyID: journey.id, mode: .replaceCapture(capture.id))
                    } label: {
                        Label("Retake", systemImage: "arrow.triangle.2.circlepath.camera")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                } else if let mediaURL = store.mediaURL(for: capture) {
                    NavigationLink {
                        MediaPlaybackView(url: mediaURL, mediaKind: capture.mediaKind ?? .video)
                    } label: {
                        Label("Play", systemImage: "play.circle")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var rowTitle: String {
        if capture.isAnchor {
            return "Anchor"
        }

        switch capture.mediaKind {
        case .video:
            return "Video"
        case .voice:
            return "Voice"
        case .photo, nil:
            return capture.date.formatted(date: .abbreviated, time: .omitted)
        }
    }
}

private struct MediaPlaybackView: View {
    let url: URL
    let mediaKind: CaptureMediaKind

    var body: some View {
        VStack {
            if mediaKind == .voice {
                Image(systemName: "waveform.circle")
                    .font(.system(size: 84, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            VideoPlayer(player: AVPlayer(url: url))
                .frame(maxWidth: .infinity, maxHeight: mediaKind == .voice ? 120 : .infinity)
        }
        .padding(mediaKind == .voice ? 24 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(mediaKind == .video ? 1 : 0))
        .navigationTitle(mediaKind == .voice ? "Voice" : "Video")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CaptureTimelineThumbnail: View {
    let image: UIImage?
    let mediaKind: CaptureMediaKind?

    var body: some View {
        ZStack {
            if mediaKind == .voice {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.systemGray6))
                Image(systemName: "waveform")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else {
                PhotoImageView(image: image)
                    .capturedPhotoPreviewDisplayCorrection()

                if mediaKind == .video {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.black.opacity(0.5), in: Circle())
                }
            }
        }
        .frame(width: 72, height: 86)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
