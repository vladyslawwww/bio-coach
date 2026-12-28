import BioCoachDomain
import Foundation
import SwiftUI

/// Resizes and JPEG-compresses user-picked photos for multimodal BYOK vision turns.
enum CoachImageEncoder {
    static func encodeJPEGAttachment(from data: Data, maxDimension: CGFloat = 1024) -> CoachChatAttachment? {
        guard let image = UIImage(data: data) else { return nil }
        let resized = resizeIfNeeded(image, maxDimension: maxDimension)
        guard let jpeg = resized.jpegData(compressionQuality: 0.78) else { return nil }
        return CoachChatAttachment(mimeType: "image/jpeg", base64Data: jpeg.base64EncodedString())
    }

    static func thumbnailView(from attachment: CoachChatAttachment) -> Image? {
        guard let data = Data(base64Encoded: attachment.base64Data), let image = UIImage(data: data) else {
            return nil
        }
        return Image(uiImage: image)
    }

    private static func resizeIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: target)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
