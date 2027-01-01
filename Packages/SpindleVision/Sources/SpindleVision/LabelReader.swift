public import Foundation
import ImageIO
import Vision

/// Reads printed text from a photo on this device.
public struct LabelReader: Sendable {
    public init() {}

    /// Loads the recogniser. The first use on a device can take many seconds, so call this when scanning
    /// becomes
    /// likely.
    public func prepare() async {
        guard
            let context = CGContext(
                data: nil,
                width: 64,
                height: 64,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ),
            let blank = context.makeImage()
        else { return }
        do {
            _ = try await Self.request.perform(on: blank)
        } catch {
            return // Reading the real photo reports the problem.
        }
    }

    /// Throws when the data is not an image or the recogniser fails. A photo without text gives no rows.
    public func read(_ imageData: Data) async throws -> LabelScan {
        guard
            let source = CGImageSourceCreateWithData(imageData as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3000,
            ] as CFDictionary)
        else { throw CocoaError(.fileReadCorruptFile) }
        let size = CGSize(width: image.width, height: image.height)
        let found = try await Self.request.perform(on: image)
        return LabelScan(pieces: found.compactMap { Self.piece($0, in: size) })
    }

    private static var request: RecognizeTextRequest {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["pl-PL", "uk-UA", "en-US"].map(Locale.Language.init(identifier:))
        // Correction turns doses and chemical names into everyday words.
        request.usesLanguageCorrection = false
        return request
    }

    private static func piece(_ found: RecognizedTextObservation, in size: CGSize) -> RecognizedPiece? {
        guard let best = found.topCandidates(1).first else { return nil }
        let corners = [found.topLeft, found.bottomLeft, found.topRight, found.bottomRight].map {
            $0.toImageCoordinates(size, origin: .upperLeft)
        }
        return RecognizedPiece(
            text: best.string,
            confidence: Double(best.confidence),
            start: CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2),
            end: CGPoint(x: (corners[2].x + corners[3].x) / 2, y: (corners[2].y + corners[3].y) / 2),
            height: hypot(corners[0].x - corners[1].x, corners[0].y - corners[1].y)
        )
    }
}
