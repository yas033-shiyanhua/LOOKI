import AVFoundation
import UIKit

struct TimelapseExporter {
    func export(
        imageURLs: [URL],
        aspectRatio: JourneyAspectRatio,
        journeyName: String,
        secondsPerPhoto: Double = 1.0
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

        for imageURL in imageURLs {
            guard let image = UIImage(contentsOfFile: imageURL.path)?.normalizedUpOrientation(),
                  let buffer = pixelBuffer(from: image, size: size) else { continue }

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
        return outputURL
    }

    private func exportDirectory() throws -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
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

    private func pixelBuffer(from image: UIImage, size: CGSize) -> CVPixelBuffer? {
        let image = image.normalizedUpOrientation()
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

        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(origin: .zero, size: size))

        let imageSize = image.size
        let scale = max(size.width / imageSize.width, size.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (size.width - drawSize.width) / 2, y: (size.height - drawSize.height) / 2)
        UIGraphicsPushContext(context)
        image.draw(in: CGRect(origin: origin, size: drawSize))
        UIGraphicsPopContext()

        return buffer
    }
}

private enum ExportError: Error {
    case notEnoughFrames
    case writerSetupFailed
    case writerFailed
}
