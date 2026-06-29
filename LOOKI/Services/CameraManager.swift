import AVFoundation
import UIKit

final class CameraManager: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var capturedImage: UIImage?
    @Published private(set) var errorMessage: String?
    @Published private(set) var zoomFactor: CGFloat = 1
    @Published private(set) var maximumZoomFactor: CGFloat = 1

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "looki.camera.session")
    private var cameraPosition: AVCaptureDevice.Position = .back
    private var activeVideoDevice: AVCaptureDevice?

    func requestPermission() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
            DispatchQueue.main.async {
                self?.authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
            }
        }
    }

    func configure() {
        sessionQueue.async {
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            DispatchQueue.main.async {
                self.authorizationStatus = status
            }
            guard status == .authorized else { return }
            guard self.session.inputs.isEmpty else {
                self.start()
                return
            }

            self.session.beginConfiguration()
            self.session.sessionPreset = .photo

            do {
                guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                    throw CameraError.noCamera
                }
                self.activeVideoDevice = camera
                self.cameraPosition = camera.position
                let input = try AVCaptureDeviceInput(device: camera)
                if self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                if self.session.canAddOutput(self.output) {
                    self.session.addOutput(self.output)
                }
                self.session.commitConfiguration()
                self.updateZoomLimits(for: camera)
                self.start()
            } catch {
                self.session.commitConfiguration()
                DispatchQueue.main.async {
                    self.errorMessage = "Camera is unavailable right now."
                }
            }
        }
    }

    func start() {
        sessionQueue.async {
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func capturePhoto() {
        updatePhotoOutputOrientation()
        let settings = AVCapturePhotoSettings()
        settings.flashMode = .off
        output.capturePhoto(with: settings, delegate: self)
    }

    func resetCapture() {
        capturedImage = nil
    }

    func setZoomFactor(_ factor: CGFloat) {
        sessionQueue.async {
            guard let device = self.activeVideoDevice else { return }
            let maximumZoomFactor = self.cappedMaximumZoomFactor(for: device)
            let clampedFactor = min(max(factor, 1), maximumZoomFactor)

            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clampedFactor
                device.unlockForConfiguration()

                DispatchQueue.main.async {
                    self.maximumZoomFactor = maximumZoomFactor
                    self.zoomFactor = clampedFactor
                }
            } catch {
                return
            }
        }
    }

    private func updatePhotoOutputOrientation() {
        guard let connection = output.connection(with: .video) else { return }
        if #available(iOS 17.0, *) {
            let portraitPhotoRotationAngle: CGFloat = 270
            if connection.isVideoRotationAngleSupported(portraitPhotoRotationAngle) {
                connection.videoRotationAngle = portraitPhotoRotationAngle
            }
        } else if connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
        if connection.isVideoMirroringSupported {
            connection.isVideoMirrored = false
        }
    }

    private func updateZoomLimits(for device: AVCaptureDevice) {
        let maximumZoomFactor = cappedMaximumZoomFactor(for: device)
        let currentZoomFactor = min(max(device.videoZoomFactor, 1), maximumZoomFactor)
        DispatchQueue.main.async {
            self.maximumZoomFactor = maximumZoomFactor
            self.zoomFactor = currentZoomFactor
        }
    }

    private func cappedMaximumZoomFactor(for device: AVCaptureDevice) -> CGFloat {
        max(1, min(device.activeFormat.videoMaxZoomFactor, 5))
    }
}

extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if error != nil {
            DispatchQueue.main.async { self.errorMessage = "LOOKI could not take that photo." }
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            DispatchQueue.main.async { self.errorMessage = "LOOKI could not read that photo." }
            return
        }

        print("raw orientation:", image.imageOrientation.rawValue)
        print("image size:", image.size)
        print("camera position:", cameraPosition == .front ? "front" : "back")
        let normalizedImage = image.normalizedUpOrientation()
        print("normalized orientation:", normalizedImage.imageOrientation.rawValue)

        DispatchQueue.main.async {
            self.capturedImage = normalizedImage
        }
    }
}

private enum CameraError: Error {
    case noCamera
}
