import AVFoundation
import CoreLocation
import Foundation
import MapKit
import UIKit

enum RouteVideoExporter {
    static func export(route: DayRoute, coordinates: [CLLocationCoordinate2D]) async throws -> RouteShareDocument {
        let renderSize = CGSize(width: 1080, height: 1920)
        let fps = 6
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Path-\(fileDateString(from: route.day))-route-video")
            .appendingPathExtension("mp4")

        try? FileManager.default.removeItem(at: outputURL)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(renderSize.width),
            AVVideoHeightKey: Int(renderSize.height)
        ]

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false

        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: Int(renderSize.width),
            kCVPixelBufferHeightKey as String: Int(renderSize.height),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attributes
        )

        guard writer.canAdd(input) else {
            throw ExportError.cannotAddWriterInput
        }

        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let snapshot = try await makeSnapshot(coordinates: coordinates, size: renderSize)
        let snapshotPoints = coordinates.map { snapshot.point(for: $0) }

        let times = route.samples.map(\.timestamp)
        let renderer = UIGraphicsImageRenderer(size: renderSize)

        for index in route.samples.indices {
            autoreleasepool {
                let image = renderer.image { context in
                    drawFrame(
                        in: context.cgContext,
                        snapshot: snapshot,
                        renderSize: renderSize,
                        route: route,
                        snapshotPoints: snapshotPoints,
                        index: index
                    )
                }

                let presentationTime = CMTimeMultiply(frameDuration, multiplier: Int32(index))
                append(image: image, to: adaptor, with: presentationTime)
            }
        }

        input.markAsFinished()

        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed else {
            throw writer.error ?? ExportError.videoWriteFailed
        }

        _ = times
        return RouteShareDocument(url: outputURL)
    }

    private static func makeSnapshot(
        coordinates: [CLLocationCoordinate2D],
        size: CGSize
    ) async throws -> MKMapSnapshotter.Snapshot {
        let options = MKMapSnapshotter.Options()
        options.size = size
        options.scale = 1
        options.region = region(for: coordinates)
        options.pointOfInterestFilter = .excludingAll

        let snapshotter = MKMapSnapshotter(options: options)
        return try await withCheckedThrowingContinuation { continuation in
            snapshotter.start { snapshot, error in
                if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: error ?? ExportError.snapshotFailed)
                }
            }
        }
    }

    private static func drawFrame(
        in context: CGContext,
        snapshot: MKMapSnapshotter.Snapshot,
        renderSize: CGSize,
        route: DayRoute,
        snapshotPoints: [CGPoint],
        index: Int
    ) {
        let rect = CGRect(origin: .zero, size: renderSize)
        snapshot.image.draw(in: rect)

        context.setFillColor(UIColor(white: 0.05, alpha: 0.18).cgColor)
        context.fill(CGRect(x: 0, y: renderSize.height - 280, width: renderSize.width, height: 280))

        if snapshotPoints.count > 1 {
            for segmentIndex in 0..<min(index, snapshotPoints.count - 1) {
                let path = UIBezierPath()
                path.move(to: snapshotPoints[segmentIndex])
                path.addLine(to: snapshotPoints[segmentIndex + 1])
                path.lineWidth = 10
                let alpha = 0.35 + (CGFloat(segmentIndex) / CGFloat(max(snapshotPoints.count - 1, 1))) * 0.65
                UIColor.systemBlue.withAlphaComponent(alpha).setStroke()
                path.stroke()
            }
        }

        if snapshotPoints.indices.contains(index) {
            let point = snapshotPoints[index]
            let glowRect = CGRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44)
            context.setFillColor(UIColor.systemRed.withAlphaComponent(0.25).cgColor)
            context.fillEllipse(in: glowRect)

            let pointRect = CGRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20)
            context.setFillColor(UIColor.systemRed.cgColor)
            context.fillEllipse(in: pointRect)

            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(4)
            context.strokeEllipse(in: pointRect)
        }

        guard route.samples.indices.contains(index) else {
            return
        }

        let sample = route.samples[index]
        let timestamp = videoTimestampFormatter.string(from: sample.timestamp)
        let coordinateText = String(format: "GPS %.5f, %.5f", sample.latitude, sample.longitude)

        drawText(
            timestamp,
            at: CGPoint(x: 56, y: renderSize.height - 220),
            font: .systemFont(ofSize: 52, weight: .bold),
            color: .white
        )
        drawText(
            coordinateText,
            at: CGPoint(x: 56, y: renderSize.height - 150),
            font: .monospacedSystemFont(ofSize: 32, weight: .medium),
            color: UIColor.white.withAlphaComponent(0.92)
        )
        drawText(
            "Path 轨迹回放",
            at: CGPoint(x: 56, y: renderSize.height - 94),
            font: .systemFont(ofSize: 30, weight: .semibold),
            color: UIColor.white.withAlphaComponent(0.86)
        )
    }

    private static func drawText(_ text: String, at point: CGPoint, font: UIFont, color: UIColor) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        text.draw(at: point, withAttributes: attributes)
    }

    private static func append(
        image: UIImage,
        to adaptor: AVAssetWriterInputPixelBufferAdaptor,
        with presentationTime: CMTime
    ) {
        guard let pixelBufferPool = adaptor.pixelBufferPool else {
            return
        }

        var maybePixelBuffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pixelBufferPool, &maybePixelBuffer)

        guard let pixelBuffer = maybePixelBuffer else {
            return
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard
            let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer),
            let context = CGContext(
                data: baseAddress,
                width: CVPixelBufferGetWidth(pixelBuffer),
                height: CVPixelBufferGetHeight(pixelBuffer),
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                space: colorSpace,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            )
        else {
            return
        }

        context.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: image.size.width, height: image.size.height))

        while !adaptor.assetWriterInput.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.01)
        }

        _ = adaptor.append(pixelBuffer, withPresentationTime: presentationTime)
    }

    private static func region(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard !coordinates.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 22.6686, longitude: 114.0362),
                span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
            )
        }

        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let minLatitude = latitudes.min() ?? 0
        let maxLatitude = latitudes.max() ?? 0
        let minLongitude = longitudes.min() ?? 0
        let maxLongitude = longitudes.max() ?? 0

        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (minLatitude + maxLatitude) / 2,
                longitude: (minLongitude + maxLongitude) / 2
            ),
            span: MKCoordinateSpan(
                latitudeDelta: max((maxLatitude - minLatitude) * 1.8, 0.01),
                longitudeDelta: max((maxLongitude - minLongitude) * 1.8, 0.01)
            )
        )
    }

    private static func fileDateString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static let videoTimestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private enum ExportError: Error {
        case cannotAddWriterInput
        case snapshotFailed
        case videoWriteFailed
    }
}
