import CoreLocation
import Foundation
import MapKit
import PhotocaseCore

/// Apple's maps service (ORGANIZE-21.1).
struct AppleMaps: PlaceNames {
    func name(of place: Coordinates) async throws -> String? {
        let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        request.preferredLocale = Locale(identifier: "zh-Hant-TW")
        do {
            let found = try await request.mapItems.first
            return found?.addressRepresentations?.fullAddress(includingRegion: true, singleLine: true)
                ?? found?.address?.fullAddress
        } catch let error as MKError where error.code == .placemarkNotFound {
            return nil
        }
    }
}
