import AVFoundation
import SwiftUI
import UIKit

/// The system camera, for taking one photo. Present it full screen, and only
/// after `CameraAccess.request()` returned `.ready`.
struct CameraPicker: UIViewControllerRepresentable {
    /// Called once, with the photo as JPEG data, or nil if the user cancelled.
    var onFinish: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onFinish: (Data?) -> Void

        init(onFinish: @escaping (Data?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}

enum CameraAccess {
    case ready, denied, unavailable

    /// Asks for camera permission the first time. Without this check the system
    /// camera opens to a black screen when permission was refused.
    @MainActor static func request() async -> CameraAccess {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return .unavailable }
        return await AVCaptureDevice.requestAccess(for: .video) ? .ready : .denied
    }
}
