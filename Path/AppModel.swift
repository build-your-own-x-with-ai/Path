import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    let trackStore: TrackStore
    let locationTracker: LocationTracker

    init() {
        let trackStore = TrackStore()
        self.trackStore = trackStore
        self.locationTracker = LocationTracker(trackStore: trackStore)
    }
}
