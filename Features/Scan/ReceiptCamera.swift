import AVFoundation
import SwiftUI
import UIKit

/// A camera that takes a photo when you press the button, and only then. Several photos make one receipt.
struct ReceiptCamera: View {
    /// JPEGs in the order they were taken. Empty when cancelled.
    let onFinish: ([Data]) -> Void

    @Environment(\.openURL) private var openURL
    @State private var camera = CameraSession()
    @State private var photos: [Data] = []
    @State private var flash = false
    @State private var error: Error?

    static var isAvailable: Bool { CameraSession.device != nil }

    var body: some View {
        ZStack {
            Theme.Color.cameraBackground.ignoresSafeArea()
            if camera.isDenied {
                denied
            } else {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea(edges: .horizontal)
                    .overlay { Theme.Color.onCamera.opacity(flash ? 0.7 : 0).allowsHitTesting(false) }
                    .accessibilityLabel("Camera")
            }
            VStack(spacing: 0) {
                top
                Spacer()
                if !camera.isDenied { bottom }
            }
        }
        .foregroundStyle(Theme.Color.onCamera)
        .statusBarHidden()
        .task { await camera.start() }
        .onDisappear { camera.stop() }
        .sensoryFeedback(.impact, trigger: photos.count) { old, new in new > old }
        .errorAlert($error)
    }

    private var top: some View {
        HStack {
            Button("Cancel") { onFinish([]) }
                .frame(minHeight: Theme.Size.tapTarget)
            Spacer()
            if camera.hasLight {
                Button(camera.isLit ? "Light off" : "Light on", systemImage: camera.isLit ? "flashlight.on.fill" : "flashlight.off.fill") { camera.toggleLight() }
                    .labelStyle(.iconOnly)
                    .frame(width: Theme.Size.tapTarget, height: Theme.Size.tapTarget)
            }
        }
        .font(Theme.Font.button)
        .padding(.horizontal, Theme.Space.m)
        .background(Theme.Color.cameraBackground.opacity(0.55))
    }

    private var bottom: some View {
        VStack(spacing: Theme.Space.m) {
            Text(photos.isEmpty ? "Fill the screen with the receipt. A long one can take several photos."
                                : "Another part, or the same again if it was blurry. They become one receipt.")
                .font(Theme.Font.callout)
                .multilineTextAlignment(.center)
            HStack {
                last.frame(maxWidth: .infinity)
                shutter
                Button(photos.count > 1 ? "Use \(photos.count) photos" : "Use photo") { onFinish(photos) }
                    .font(Theme.Font.button)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.tapTarget)
                    .opacity(photos.isEmpty ? 0 : 1)
                    .disabled(photos.isEmpty || camera.isTaking)
            }
        }
        .padding(Theme.Space.m)
        .background(Theme.Color.cameraBackground.opacity(0.55))
        .animation(.snappy, value: photos.count)
    }

    /// The last photo, and a way to take it back.
    @ViewBuilder
    private var last: some View {
        if let photo = photos.last {
            Button { photos.removeLast() } label: {
                VStack(spacing: Theme.Space.xs) {
                    ReceiptThumbnail(photo: photo)
                    Text("Undo").font(Theme.Font.caption)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Take the last photo back")
        }
    }

    private var shutter: some View {
        Button(action: take) {
            Circle()
                .fill(Theme.Color.onCamera)
                .padding(Theme.Space.xs + 2)
                .overlay { Circle().strokeBorder(Theme.Color.onCamera, lineWidth: Theme.Stroke.heavy) }
                .frame(width: Theme.Size.shutter, height: Theme.Size.shutter)
                .opacity(camera.isTaking ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!camera.isReady || camera.isTaking)
        .accessibilityLabel("Take a photo")
        .accessibilityIdentifier("shutter")
    }

    private var denied: some View {
        VStack(spacing: Theme.Space.m) {
            Text("Receipt can't use the camera. You can allow it in Settings, or pick photos instead.")
                .font(Theme.Font.body)
                .multilineTextAlignment(.center)
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                .font(Theme.Font.button)
                .frame(minHeight: Theme.Size.tapTarget)
        }
        .padding(Theme.Space.xl)
    }

    private func take() {
        Task {
            do {
                let photo = try await camera.take()
                photos.append(photo)
                flash = true
                withAnimation(.easeOut(duration: 0.25)) { flash = false }
            } catch { self.error = error }
        }
    }
}

/// The back camera. Its work happens on a queue of its own, as AVFoundation asks.
@MainActor
@Observable
final class CameraSession {
    private(set) var isDenied = false
    private(set) var isReady = false
    private(set) var isTaking = false
    private(set) var isLit = false
    var hasLight: Bool { Self.device?.hasTorch == true }

    /// Only used on `queue`, apart from showing the session.
    private final class Hardware: @unchecked Sendable {
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
    }

    @ObservationIgnored private let hardware = Hardware()
    var session: AVCaptureSession { hardware.session }
    @ObservationIgnored private let queue = DispatchQueue(label: "receipt.camera")
    @ObservationIgnored private var catcher: PhotoCatcher?

    /// A set of lenses that switches by itself when you come close, where there is one.
    nonisolated static var device: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
                                         mediaType: .video, position: .back).devices.first
    }

    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            isDenied = true
            return
        }
        await onQueue { [hardware] in
            let session = hardware.session, output = hardware.output
            if session.inputs.isEmpty, let device = Self.device, let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.beginConfiguration()
                session.sessionPreset = .photo
                session.addInput(input)
                if session.canAddOutput(output) { session.addOutput(output) }
                output.maxPhotoQualityPrioritization = .quality
                // Upright: the app is only ever held that way.
                if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
                session.commitConfiguration()
                if (try? device.lockForConfiguration()) != nil {
                    // These start on the widest lens; the usual one is where it first switches.
                    if let usual = device.virtualDeviceSwitchOverVideoZoomFactors.first { device.videoZoomFactor = CGFloat(truncating: usual) }
                    if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
                    if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
                    device.unlockForConfiguration()
                }
            }
            session.startRunning()
        }
        isReady = session.isRunning
    }

    func stop() {
        isReady = false
        queue.async { [hardware] in hardware.session.stopRunning() }
    }

    func toggleLight() {
        guard let device = Self.device, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = isLit ? .off : .on
        isLit.toggle()
        device.unlockForConfiguration()
    }

    func take() async throws -> Data {
        guard isReady, !isTaking else { throw ServiceError.notAPhoto }
        isTaking = true
        defer {
            isTaking = false
            catcher = nil
        }
        return try await withCheckedThrowingContinuation { continuation in
            let catcher = PhotoCatcher(continuation)
            self.catcher = catcher
            queue.async { [hardware] in
                let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                settings.photoQualityPrioritization = .quality
                hardware.output.capturePhoto(with: settings, delegate: catcher)
            }
        }
    }

    private func onQueue(_ work: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { continuation in
            queue.async {
                work()
                continuation.resume()
            }
        }
    }
}

/// Hands over one photo, once.
private final class PhotoCatcher: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private var continuation: CheckedContinuation<Data, Error>?

    init(_ continuation: CheckedContinuation<Data, Error>) { self.continuation = continuation }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation() {
            continuation?.resume(returning: data)
        } else {
            continuation?.resume(throwing: error ?? ServiceError.notAPhoto)
        }
        continuation = nil
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: Error?) {
        continuation?.resume(throwing: error ?? ServiceError.notAPhoto)
        continuation = nil
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        let layer = view.layer as? AVCaptureVideoPreviewLayer
        layer?.session = session
        // Shows exactly what will be on the photo.
        layer?.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}
