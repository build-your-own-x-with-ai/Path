import Foundation

struct RouteShareDocument: Identifiable {
    let id = UUID()
    let url: URL
}

enum RouteShareExporter {
    static func export(route: DayRoute) throws -> RouteShareDocument {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let points = route.samples.map { sample in
            """
              <trkpt lat="\(sample.latitude)" lon="\(sample.longitude)">
                <time>\(formatter.string(from: sample.timestamp))</time>
              </trkpt>
            """
        }.joined(separator: "\n")

        let gpx = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="Path" xmlns="http://www.topografix.com/GPX/1/1">
          <trk>
            <name>Path \(dateFormatter.string(from: route.day))</name>
            <trkseg>
        \(points)
            </trkseg>
          </trk>
        </gpx>
        """

        let filename = "Path-\(dateFormatter.string(from: route.day)).gpx"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try gpx.data(using: .utf8)?.write(to: url, options: .atomic)
        return RouteShareDocument(url: url)
    }
}
