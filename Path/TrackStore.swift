import CoreLocation
import Foundation
import MapKit
import Observation

struct DayRoute: Equatable {
    let day: Date
    let samples: [LocationSample]

    var coordinates: [CLLocationCoordinate2D] {
        samples.map(\.coordinate)
    }

    var distance: CLLocationDistance {
        guard samples.count > 1 else {
            return 0
        }

        return zip(samples, samples.dropFirst()).reduce(0) { partialResult, pair in
            partialResult + pair.0.location.distance(from: pair.1.location)
        }
    }

    var duration: TimeInterval {
        guard let first = samples.first, let last = samples.last else {
            return 0
        }

        return last.timestamp.timeIntervalSince(first.timestamp)
    }

    var region: MKCoordinateRegion {
        guard !samples.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 22.6686, longitude: 114.0362),
                span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
            )
        }

        let latitudes = samples.map(\.latitude)
        let longitudes = samples.map(\.longitude)

        let minLatitude = latitudes.min() ?? 0
        let maxLatitude = latitudes.max() ?? 0
        let minLongitude = longitudes.min() ?? 0
        let maxLongitude = longitudes.max() ?? 0

        let center = CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: (minLongitude + maxLongitude) / 2
        )

        let latitudePadding = max((maxLatitude - minLatitude) * 1.6, 0.01)
        let longitudePadding = max((maxLongitude - minLongitude) * 1.6, 0.01)

        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: latitudePadding, longitudeDelta: longitudePadding)
        )
    }
}

@MainActor
@Observable
final class TrackStore {
    private let calendar = Calendar.current
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let minimumSaveInterval: TimeInterval = 60
    private let storageURL: URL

    private(set) var samples: [LocationSample] = []
    private(set) var lastErrorMessage: String?

    init() {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601

        let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let baseURL = applicationSupport ?? FileManager.default.temporaryDirectory
        storageURL = baseURL.appendingPathComponent("Path", isDirectory: true).appendingPathComponent("tracks.json")

        load()
        seedUITestDataIfNeeded()
    }

    var availableDays: [Date] {
        Array(Set(samples.map { calendar.startOfDay(for: $0.timestamp) })).sorted(by: >)
    }

    func route(for day: Date) -> DayRoute {
        let normalizedDay = calendar.startOfDay(for: day)
        let daySamples = samples
            .filter { calendar.isDate($0.timestamp, inSameDayAs: normalizedDay) }
            .sorted { $0.timestamp < $1.timestamp }
        return DayRoute(day: normalizedDay, samples: daySamples)
    }

    func append(_ location: CLLocation) {
        guard location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 200 else {
            return
        }

        if let lastSample = samples.last {
            let elapsed = location.timestamp.timeIntervalSince(lastSample.timestamp)
            if elapsed < minimumSaveInterval {
                return
            }
        }

        samples.append(LocationSample(location: location))
        samples.sort { $0.timestamp < $1.timestamp }
        persist()
    }

    func generateDebugRoute(around currentLocation: CLLocationCoordinate2D? = nil) {
        let startOfToday = calendar.startOfDay(for: .now)
        let centerCoordinate = currentLocation ?? CLLocationCoordinate2D(latitude: 22.6686, longitude: 114.0362)
        let baseLatitude = centerCoordinate.latitude
        let baseLongitude = centerCoordinate.longitude
        let stationaryLatitude = baseLatitude + 0.0006
        let stationaryLongitude = baseLongitude + 0.0009

        var debugRoute: [LocationSample] = []

        for index in 0..<144 {
            let timestamp = startOfToday.addingTimeInterval(Double(index) * 600)

            let coordinate: CLLocationCoordinate2D
            let speed: Double

            if (48..<96).contains(index) {
                coordinate = CLLocationCoordinate2D(latitude: stationaryLatitude, longitude: stationaryLongitude)
                speed = 0
            } else {
                let progress = Double(index)
                let latitudeOffset = sin(progress / 8.0) * 0.0022 + Double(index) * 0.000012
                let longitudeOffset = cos(progress / 10.0) * 0.0025 + Double(index) * 0.000014
                coordinate = CLLocationCoordinate2D(
                    latitude: baseLatitude + latitudeOffset,
                    longitude: baseLongitude + longitudeOffset
                )
                speed = 0.8 + Double(index % 6) * 0.25
            }

            debugRoute.append(
                LocationSample(
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude,
                    timestamp: timestamp,
                    horizontalAccuracy: 5,
                    speed: speed
                )
            )
        }

        let filteredSamples = samples.filter { !calendar.isDate($0.timestamp, inSameDayAs: startOfToday) }
        samples = (filteredSamples + debugRoute).sorted { $0.timestamp < $1.timestamp }
        persist()
    }

    func deleteRoute(for day: Date) {
        let normalizedDay = calendar.startOfDay(for: day)
        samples.removeAll { calendar.isDate($0.timestamp, inSameDayAs: normalizedDay) }
        persist()
    }

    func persistCurrentState() {
        persist()
    }

    func setErrorMessage(_ message: String?) {
        lastErrorMessage = message
    }

    private func load() {
        do {
            let directoryURL = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

            guard FileManager.default.fileExists(atPath: storageURL.path) else {
                return
            }

            let data = try Data(contentsOf: storageURL)
            samples = try decoder.decode([LocationSample].self, from: data).sorted { $0.timestamp < $1.timestamp }
        } catch {
            lastErrorMessage = "轨迹读取失败：\(error.localizedDescription)"
        }
    }

    private func persist() {
        do {
            let directoryURL = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let data = try encoder.encode(samples)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            lastErrorMessage = "轨迹保存失败：\(error.localizedDescription)"
        }
    }

    private func seedUITestDataIfNeeded() {
        guard ProcessInfo.processInfo.arguments.contains("-ui-testing"), samples.isEmpty else {
            return
        }

        let today = calendar.startOfDay(for: .now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today

        samples = [
            LocationSample(latitude: 22.6668, longitude: 114.0343, timestamp: yesterday.addingTimeInterval(8 * 3600), horizontalAccuracy: 10, speed: 1.2),
            LocationSample(latitude: 22.6675, longitude: 114.0351, timestamp: yesterday.addingTimeInterval(8 * 3600 + 90), horizontalAccuracy: 10, speed: 1.5),
            LocationSample(latitude: 22.6681, longitude: 114.0359, timestamp: yesterday.addingTimeInterval(8 * 3600 + 180), horizontalAccuracy: 8, speed: 1.3),
            LocationSample(latitude: 22.6686, longitude: 114.0362, timestamp: today.addingTimeInterval(9 * 3600), horizontalAccuracy: 9, speed: 1.4),
            LocationSample(latitude: 22.6694, longitude: 114.0372, timestamp: today.addingTimeInterval(9 * 3600 + 120), horizontalAccuracy: 9, speed: 1.6),
            LocationSample(latitude: 22.6704, longitude: 114.0385, timestamp: today.addingTimeInterval(9 * 3600 + 240), horizontalAccuracy: 7, speed: 1.8)
        ]

        persist()
    }
}
