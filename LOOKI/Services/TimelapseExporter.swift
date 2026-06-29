import AVFoundation
import UIKit

struct AudioExportSource {
    var url: URL
    var loopsToFillVideo: Bool
    var startTime: Double = 0
}

struct TimestampExportSettings {
    var customText: String
    var sizeScale: Double
    var fontName: String
    var locationText: String?
    var positionX: Double = 0.86
    var positionY: Double = 0.92
}

struct TimelapseExporter {
    func export(
        imageURLs: [URL],
        captureDates: [Date]? = nil,
        aspectRatio: JourneyAspectRatio,
        journeyName: String,
        secondsPerPhoto: Double = 1.0,
        captionText: String? = nil,
        timestampSettings: TimestampExportSettings? = nil,
        audioSources: [AudioExportSource] = []
    ) async throws -> URL {
        guard imageURLs.count >= 2 else {
            throw ExportError.notEnoughFrames
        }

        let exportDirectory = try exportDirectory()
        let outputURL = exportDirectory
            .appendingPathComponent("\(safeFileName(journeyName))-\(Date().timeIntervalSince1970).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        let size = renderSize(for: aspectRatio)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
                kCVPixelBufferWidthKey as String: size.width,
                kCVPixelBufferHeightKey as String: size.height
            ]
        )

        guard writer.canAdd(input) else { throw ExportError.writerSetupFailed }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let frameDuration = CMTime(seconds: max(secondsPerPhoto, 0.1), preferredTimescale: 600)
        var frameIndex: Int64 = 0
        var lastBuffer: CVPixelBuffer?

        for (index, imageURL) in imageURLs.enumerated() {
            guard let image = UIImage(contentsOfFile: imageURL.path)?.normalizedUpOrientation(),
                  let buffer = pixelBuffer(
                    from: image,
                    size: size,
                    captionText: cleanedText(captionText),
                    timestampText: timestampText(for: index, captureDates: captureDates, settings: timestampSettings),
                    timestampSettings: timestampSettings
                  ) else { continue }

            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 20_000_000)
            }

            let time = CMTimeMultiply(frameDuration, multiplier: Int32(frameIndex))
            adaptor.append(buffer, withPresentationTime: time)
            lastBuffer = buffer
            frameIndex += 1
        }

        if let lastBuffer, frameIndex > 0 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            let endTime = CMTimeMultiply(frameDuration, multiplier: Int32(frameIndex))
            adaptor.append(lastBuffer, withPresentationTime: endTime)
        }

        input.markAsFinished()
        await writer.finishWriting()

        guard writer.status == .completed else {
            throw writer.error ?? ExportError.writerFailed
        }

        guard !audioSources.isEmpty else { return outputURL }
        return try await addAudio(audioSources, to: outputURL, journeyName: journeyName)
    }

    private func exportDirectory() throws -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func addAudio(_ audioSources: [AudioExportSource], to videoURL: URL, journeyName: String) async throws -> URL {
        let videoAsset = AVURLAsset(url: videoURL)
        let composition = AVMutableComposition()

        guard let sourceVideoTrack = videoAsset.tracks(withMediaType: .video).first,
              let compositionVideoTrack = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
              ) else {
            throw ExportError.writerSetupFailed
        }

        let videoRange = CMTimeRange(start: .zero, duration: videoAsset.duration)
        try compositionVideoTrack.insertTimeRange(videoRange, of: sourceVideoTrack, at: .zero)
        compositionVideoTrack.preferredTransform = sourceVideoTrack.preferredTransform

        var audioMixParameters: [AVMutableAudioMixInputParameters] = []
        var addedAudioTrackCount = 0
        for source in audioSources {
            if let audioTrack = try addAudioSource(source, to: composition, videoDuration: videoAsset.duration) {
                let parameters = AVMutableAudioMixInputParameters(track: audioTrack)
                parameters.setVolume(1.0, at: .zero)
                audioMixParameters.append(parameters)
                addedAudioTrackCount += 1
            }
        }

        guard addedAudioTrackCount > 0 else {
            throw ExportError.audioSetupFailed
        }

        let exportDirectory = try exportDirectory()
        let outputURL = exportDirectory
            .appendingPathComponent("\(safeFileName(journeyName))-audio-\(Date().timeIntervalSince1970).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.writerSetupFailed
        }
        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        if !audioMixParameters.isEmpty {
            let audioMix = AVMutableAudioMix()
            audioMix.inputParameters = audioMixParameters
            session.audioMix = audioMix
        }

        await session.export()

        guard session.status == .completed else {
            throw session.error ?? ExportError.writerFailed
        }

        return outputURL
    }

    private func addAudioSource(_ source: AudioExportSource, to composition: AVMutableComposition, videoDuration: CMTime) throws -> AVMutableCompositionTrack? {
        let didStartAccessing = source.url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                source.url.stopAccessingSecurityScopedResource()
            }
        }

        let audioAsset = AVURLAsset(url: source.url)
        guard let audioTrack = audioAsset.tracks(withMediaType: .audio).first,
              let compositionAudioTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
              ) else {
            return nil
        }

        let audioDuration = audioAsset.duration
        guard audioDuration.isValid, audioDuration.seconds > 0 else { return nil }

        let sourceStartTime = CMTime(seconds: max(source.startTime, 0), preferredTimescale: 600)
        guard sourceStartTime < videoDuration else { return nil }

        if source.loopsToFillVideo {
            var insertionTime = sourceStartTime
            while insertionTime < videoDuration {
                let remaining = CMTimeSubtract(videoDuration, insertionTime)
                let duration = min(audioDuration, remaining)
                try compositionAudioTrack.insertTimeRange(
                    CMTimeRange(start: .zero, duration: duration),
                    of: audioTrack,
                    at: insertionTime
                )
                insertionTime = CMTimeAdd(insertionTime, duration)
            }
        } else {
            let remaining = CMTimeSubtract(videoDuration, sourceStartTime)
            let duration = min(audioDuration, remaining)
            try compositionAudioTrack.insertTimeRange(
                CMTimeRange(start: .zero, duration: duration),
                of: audioTrack,
                at: sourceStartTime
            )
        }

        return compositionAudioTrack
    }

    private func safeFileName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let pieces = name
            .lowercased()
            .components(separatedBy: allowed.inverted)
            .filter { !$0.isEmpty }
        return pieces.isEmpty ? "looki" : pieces.joined(separator: "-")
    }

    private func renderSize(for aspectRatio: JourneyAspectRatio) -> CGSize {
        switch aspectRatio {
        case .square:
            CGSize(width: 1080, height: 1080)
        case .fourThree:
            CGSize(width: 1440, height: 1080)
        case .threeFour:
            CGSize(width: 1080, height: 1440)
        case .sixteenNine:
            CGSize(width: 1920, height: 1080)
        case .nineSixteen:
            CGSize(width: 1080, height: 1920)
        case .fourFive:
            CGSize(width: 1080, height: 1350)
        case .free:
            CGSize(width: 1080, height: 1440)
        }
    }

    private func pixelBuffer(
        from image: UIImage,
        size: CGSize,
        captionText: String? = nil,
        timestampText: String? = nil,
        timestampSettings: TimestampExportSettings? = nil
    ) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let options: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(size.width),
            Int(size.height),
            kCVPixelFormatType_32ARGB,
            options as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess, let buffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }

        guard let frameImage = renderedFrameImage(
            from: image.normalizedUpOrientation(),
            size: size,
            captionText: captionText,
            timestampText: timestampText,
            timestampSettings: timestampSettings
        )?.cgImage else { return nil }

        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        context.saveGState()
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        context.draw(frameImage, in: CGRect(origin: .zero, size: size))
        context.restoreGState()

        return buffer
    }

    private func renderedFrameImage(
        from image: UIImage,
        size: CGSize,
        captionText: String?,
        timestampText: String?,
        timestampSettings: TimestampExportSettings?
    ) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            drawImage(image, in: CGRect(origin: .zero, size: size))
            drawOverlayText(
                captionText: captionText,
                timestampText: timestampText,
                timestampSettings: timestampSettings,
                in: CGRect(origin: .zero, size: size)
            )
        }
    }

    private func drawImage(_ image: UIImage, in rect: CGRect) {
        let imageSize = image.size
        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (rect.width - drawSize.width) / 2, y: (rect.height - drawSize.height) / 2)
        image.draw(in: CGRect(origin: origin, size: drawSize))
    }

    private func cleanedText(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private func timestampText(for index: Int, captureDates: [Date]?, settings: TimestampExportSettings?) -> String? {
        guard let settings else { return nil }
        let customText = cleanedText(settings.customText)
        guard let captureDates, captureDates.indices.contains(index) else { return nil }
        let dateText = captureDates[index].formatted(date: .abbreviated, time: .omitted)
        let baseText = customText.map { "\($0) \(dateText)" } ?? dateText
        guard let locationText = cleanedText(settings.locationText) else { return baseText }
        return "\(baseText) · \(locationText)"
    }

    private func drawOverlayText(
        captionText: String?,
        timestampText: String?,
        timestampSettings: TimestampExportSettings?,
        in rect: CGRect
    ) {
        if let captionText {
            drawPillText(
                captionText,
                in: CGRect(
                    x: rect.minX + rect.width * 0.08,
                    y: rect.maxY - rect.height * 0.16,
                    width: rect.width * 0.84,
                    height: rect.height * 0.08
                ),
                fontSize: max(rect.width * 0.04, 34),
                alignment: .center
            )
        }

        if let timestampText {
            let sizeScale = CGFloat(timestampSettings?.sizeScale ?? 1)
            let font = timestampFont(for: timestampSettings, size: max(rect.width * 0.026 * sizeScale, 24))
            let measuredTextSize = (timestampText as NSString).size(withAttributes: [.font: font])
            let horizontalPadding = max(rect.width * 0.016 * sizeScale, 22)
            let verticalPadding = max(rect.height * 0.006 * sizeScale, 12)
            let width = min(rect.width * 0.84, measuredTextSize.width + horizontalPadding * 2)
            let height = measuredTextSize.height + verticalPadding * 2
            let centerX = rect.minX + rect.width * CGFloat(timestampSettings?.positionX ?? 0.86)
            let normalizedY = CGFloat(timestampSettings?.positionY ?? 0.92)
            let centerY = rect.minY + rect.height * (1 - normalizedY)
            let x = min(max(centerX - width / 2, rect.minX + rect.width * 0.025), rect.maxX - width - rect.width * 0.025)
            let y = min(max(centerY - height / 2, rect.minY + rect.height * 0.025), rect.maxY - height - rect.height * 0.025)
            drawPillText(
                timestampText,
                in: CGRect(
                    x: x,
                    y: y,
                    width: width,
                    height: height
                ),
                font: font,
                alignment: .center,
                mirrorAndRotateTextForVideoOutput: true
            )
        }
    }

    private func timestampFont(for settings: TimestampExportSettings?, size: CGFloat) -> UIFont {
        switch settings?.fontName {
        case "classic":
            UIFont(name: "Georgia-Bold", size: size) ?? UIFont.systemFont(ofSize: size, weight: .semibold)
        case "mono":
            UIFont.monospacedSystemFont(ofSize: size, weight: .semibold)
        default:
            UIFont.systemFont(ofSize: size, weight: .semibold)
        }
    }

    private func drawPillText(_ text: String, in rect: CGRect, fontSize: CGFloat, alignment: NSTextAlignment) {
        drawPillText(text, in: rect, font: UIFont.systemFont(ofSize: fontSize, weight: .semibold), alignment: alignment)
    }

    private func drawPillText(
        _ text: String,
        in rect: CGRect,
        font: UIFont,
        alignment: NSTextAlignment,
        mirrorAndRotateTextForVideoOutput: Bool = false
    ) {
        drawPillTextContent(
            text,
            in: rect,
            font: font,
            alignment: alignment,
            mirrorAndRotateTextForVideoOutput: mirrorAndRotateTextForVideoOutput
        )
    }

    private func drawPillTextContent(
        _ text: String,
        in rect: CGRect,
        font: UIFont,
        alignment: NSTextAlignment,
        mirrorAndRotateTextForVideoOutput: Bool
    ) {
        if mirrorAndRotateTextForVideoOutput, let image = mirroredAndRotatedPillImage(text: text, size: rect.size, font: font, alignment: alignment) {
            image.draw(in: rect)
            return
        }

        drawPillTextPixels(text, in: rect, font: font, alignment: alignment)
    }

    private func mirroredAndRotatedPillImage(text: String, size: CGSize, font: UIFont, alignment: NSTextAlignment) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let pill = renderer.image { _ in
            drawPillTextPixels(
                text,
                in: CGRect(origin: .zero, size: size),
                font: font,
                alignment: alignment
            )
        }

        return renderer.image { context in
            let cgContext = context.cgContext
            cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            cgContext.scaleBy(x: -1, y: 1)
            cgContext.rotate(by: .pi)
            cgContext.translateBy(x: -size.width / 2, y: -size.height / 2)
            pill.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func drawPillTextPixels(_ text: String, in rect: CGRect, font: UIFont, alignment: NSTextAlignment) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = alignment
        paragraphStyle.lineBreakMode = .byTruncatingTail

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraphStyle
        ]

        let background = UIBezierPath(roundedRect: rect, cornerRadius: rect.height / 2)
        UIColor.black.withAlphaComponent(0.42).setFill()
        background.fill()

        let textRect = rect.insetBy(dx: rect.height * 0.35, dy: rect.height * 0.22)
        (text as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil)
    }
}

private enum ExportError: Error {
    case notEnoughFrames
    case writerSetupFailed
    case writerFailed
    case audioSetupFailed
}
