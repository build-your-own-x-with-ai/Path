import CoreLocation
import Foundation

enum CoordinateTransform {
    private static let a = 6378245.0
    private static let ee = 0.00669342162296594323
    private static let pi = Double.pi

    static func wgs84ToGCJ02(_ coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard isInMainlandChina(coordinate) else {
            return coordinate
        }

        let delta = delta(for: coordinate)
        return CLLocationCoordinate2D(
            latitude: coordinate.latitude + delta.latitude,
            longitude: coordinate.longitude + delta.longitude
        )
    }

    static func isInMainlandChina(_ coordinate: CLLocationCoordinate2D) -> Bool {
        coordinate.longitude >= 73.66 &&
        coordinate.longitude <= 135.05 &&
        coordinate.latitude >= 3.86 &&
        coordinate.latitude <= 53.55
    }

    private static func delta(for coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let dLat = transformLatitude(x: coordinate.longitude - 105.0, y: coordinate.latitude - 35.0)
        let dLon = transformLongitude(x: coordinate.longitude - 105.0, y: coordinate.latitude - 35.0)
        let radLat = coordinate.latitude / 180.0 * pi
        var magic = sin(radLat)
        magic = 1 - ee * magic * magic
        let sqrtMagic = sqrt(magic)

        let latitude = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * pi)
        let longitude = (dLon * 180.0) / (a / sqrtMagic * cos(radLat) * pi)

        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    private static func transformLatitude(x: Double, y: Double) -> Double {
        var result = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        result += (20.0 * sin(6.0 * x * pi) + 20.0 * sin(2.0 * x * pi)) * 2.0 / 3.0
        result += (20.0 * sin(y * pi) + 40.0 * sin(y / 3.0 * pi)) * 2.0 / 3.0
        result += (160.0 * sin(y / 12.0 * pi) + 320 * sin(y * pi / 30.0)) * 2.0 / 3.0
        return result
    }

    private static func transformLongitude(x: Double, y: Double) -> Double {
        var result = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        result += (20.0 * sin(6.0 * x * pi) + 20.0 * sin(2.0 * x * pi)) * 2.0 / 3.0
        result += (20.0 * sin(x * pi) + 40.0 * sin(x / 3.0 * pi)) * 2.0 / 3.0
        result += (150.0 * sin(x / 12.0 * pi) + 300.0 * sin(x / 30.0 * pi)) * 2.0 / 3.0
        return result
    }
}
