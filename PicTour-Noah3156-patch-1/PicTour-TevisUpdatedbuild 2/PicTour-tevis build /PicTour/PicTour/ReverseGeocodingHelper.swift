//
//  ReverseGeocodingHelper.swift
//  PicTour
//
//  Production-ready reverse geocoding helper using CLGeocoder
//  Converts coordinates to human-readable address strings
//

import Foundation
import CoreLocation

/// Reverse geocodes a coordinate to a human-readable address string
/// - Parameters:
///   - coordinate: The CLLocationCoordinate2D to reverse geocode
///   - completion: Completion handler that returns the address string or "Unknown location" on failure
func reverseGeocode(
    _ coordinate: CLLocationCoordinate2D,
    completion: @escaping (String) -> Void
) {
    let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
    let geocoder = CLGeocoder()
    
    geocoder.reverseGeocodeLocation(location) { placemarks, error in
        // Handle errors or empty results
        guard error == nil,
              let placemark = placemarks?.first else {
            DispatchQueue.main.async {
                completion("Unknown location")
            }
            return
        }
        
        // Build a short, readable address string
        var addressComponents: [String] = []
        
        // Priority 1: Use name (often contains landmark/POI name)
        if let name = placemark.name, !name.isEmpty {
            addressComponents.append(name)
        }
        
        // Priority 2: Add locality (city)
        if let locality = placemark.locality, !locality.isEmpty {
            // Avoid duplicating if name already contains locality
            if !addressComponents.contains(locality) {
                addressComponents.append(locality)
            }
        }
        
        // Priority 3: Add administrative area (state/province)
        if let administrativeArea = placemark.administrativeArea, !administrativeArea.isEmpty {
            // Use short state code if available (e.g., "CA" instead of "California")
            let stateCode = administrativeArea.count <= 3 ? administrativeArea : String(administrativeArea.prefix(2))
            addressComponents.append(stateCode)
        }
        
        // If we have components, join them
        if !addressComponents.isEmpty {
            let address = addressComponents.joined(separator: ", ")
            DispatchQueue.main.async {
                completion(address)
            }
            return
        }
        
        // Fallback: Try areasOfInterest (parks, landmarks, etc.)
        if let areaOfInterest = placemark.areasOfInterest?.first, !areaOfInterest.isEmpty {
            DispatchQueue.main.async {
                completion(areaOfInterest)
            }
            return
        }
        
        // Last resort: Use thoroughfare if available
        if let thoroughfare = placemark.thoroughfare, !thoroughfare.isEmpty {
            var fallbackAddress = thoroughfare
            if let locality = placemark.locality {
                fallbackAddress += ", \(locality)"
            }
            DispatchQueue.main.async {
                completion(fallbackAddress)
            }
            return
        }
        
        // If all else fails, return "Unknown location"
        DispatchQueue.main.async {
            completion("Unknown location")
        }
    }
}

/// Async/await version of reverse geocoding (non-blocking, safe for SwiftUI)
/// - Parameter coordinate: The CLLocationCoordinate2D to reverse geocode
/// - Returns: The address string or "Unknown location" on failure
func reverseGeocode(_ coordinate: CLLocationCoordinate2D) async -> String {
    await withCheckedContinuation { continuation in
        reverseGeocode(coordinate) { address in
            continuation.resume(returning: address)
        }
    }
}

