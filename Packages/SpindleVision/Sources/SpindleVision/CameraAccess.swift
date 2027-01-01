import AVFoundation

public enum CameraAccess {
    /// Asks once, then returns what the user chose.
    public static func request() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}
