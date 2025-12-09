//
//  SunlittMapView.swift
//  PicTour
//
//  Sunlitt-style 3D map with sun path and shadow simulation
//  Beautiful design matching Sunlitt's Explore mode
//

import SwiftUI
import MapKit
import CoreLocation
import Combine

// MARK: - Sunlitt Map View Model
@MainActor
final class SunlittMapViewModel: NSObject, ObservableObject {
    @Published var selectedDate = Date()
    @Published var currentPosition: SolarPosition?
    @Published var solarEvents: SolarEvents?
    @Published var sunPath: [SolarPosition] = []
    @Published var currentLocation: CLLocationCoordinate2D?
    @Published var currentLocationName: String = ""
    @Published var currentTimeZone: String = ""
    @Published var mapCamera: MapCameraPosition = .camera(
        MapCamera(
            centerCoordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            distance: 1000,
            heading: 0,
            pitch: 60
        )
    )
    @Published var showingTimeSelector = false
    @Published var mapType: MapType = .standard3D
    
    enum MapType {
        case standard3D
        case satellite
        case hybrid
    }
    
    private let locationManager = CLLocationManager()
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        setupLocationManager()
        startSolarUpdates()
    }
    
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10
        
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if locationManager.authorizationStatus == .authorizedWhenInUse || 
                  locationManager.authorizationStatus == .authorizedAlways {
            locationManager.startUpdatingLocation()
        }
    }
    
    private func startSolarUpdates() {
        $selectedDate
            .debounce(for: .milliseconds(200), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateSolarData()
            }
            .store(in: &cancellables)
    }
    
    func updateSolarData() {
        guard let location = currentLocation else { return }
        
        let latitude = location.latitude
        let longitude = location.longitude
        let date = selectedDate
        
        currentPosition = SolarCalculator.sunPosition(
            for: date,
            latitude: latitude,
            longitude: longitude
        )
        
        solarEvents = SolarCalculator.solarEvents(
            for: date,
            latitude: latitude,
            longitude: longitude
        )
        
        sunPath = SolarCalculator.generateSunPath(
            for: date,
            latitude: latitude,
            longitude: longitude,
            intervalMinutes: 15
        )
    }
    
    func updateLocation(_ coordinate: CLLocationCoordinate2D) {
        currentLocation = coordinate
        updateLocationName(coordinate: coordinate)
        updateSolarData()
        
        // Update map camera to show location in 3D
        withAnimation {
            mapCamera = .camera(
                MapCamera(
                    centerCoordinate: coordinate,
                    distance: 1000,
                    heading: 0,
                    pitch: 60
                )
            )
        }
    }
    
    private func updateLocationName(coordinate: CLLocationCoordinate2D) {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let geocoder = CLGeocoder()
        
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if let placemark = placemarks?.first {
                    if let city = placemark.locality, let state = placemark.administrativeArea {
                        self.currentLocationName = "\(city), \(state)"
                    } else if let name = placemark.name {
                        self.currentLocationName = name
                    } else {
                        self.currentLocationName = String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
                    }
                    
                    if let timeZone = placemark.timeZone {
                        let abbreviation = timeZone.abbreviation() ?? ""
                        let identifier = timeZone.identifier
                        self.currentTimeZone = "\(identifier.uppercased()) (\(abbreviation))"
                    }
                }
            }
        }
    }
    
    func jumpToTime(_ date: Date) {
        selectedDate = date
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    
    func resetToCurrentTime() {
        selectedDate = Date()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

extension SunlittMapViewModel: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            updateLocation(location.coordinate)
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        Task { @MainActor in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.startUpdatingLocation()
            }
        }
    }
}

// MARK: - Sunlitt Map View
struct SunlittMapView: View {
    @StateObject private var viewModel = SunlittMapViewModel()
    @Environment(\.dismiss) var dismiss
    @State private var timeSelectorAngle: Double = 0
    
    var body: some View {
        ZStack {
            // 3D Map
            Map(position: $viewModel.mapCamera) {
                // Sun path overlay as polyline
                if !viewModel.sunPath.isEmpty, let location = viewModel.currentLocation {
                    let pathCoordinates = calculateSunPathCoordinates(
                        sunPath: viewModel.sunPath,
                        centerLocation: location
                    )
                    if !pathCoordinates.isEmpty {
                        MapPolyline(coordinates: pathCoordinates)
                            .stroke(.orange, lineWidth: 3)
                    }
                }
                
                // Current sun position marker
                if let position = viewModel.currentPosition,
                   let location = viewModel.currentLocation {
                    let sunCoord = calculateSunCoordinate(
                        sunPosition: position,
                        centerLocation: location
                    )
                    Annotation("Sun", coordinate: sunCoord) {
                        Circle()
                            .fill(.yellow)
                            .frame(width: 12, height: 12)
                            .shadow(color: .orange, radius: 4)
                    }
                }
                
                // Shadow lines
                if let position = viewModel.currentPosition,
                   let location = viewModel.currentLocation {
                    let shadowEnd = calculateShadowEnd(
                        from: location,
                        sunPosition: position
                    )
                    MapPolyline(coordinates: [location, shadowEnd])
                        .stroke(.black.opacity(0.4), lineWidth: 2)
                }
            }
            .mapStyle(mapStyle)
            .onMapCameraChange { context in
                // Update camera for 3D view
            }
            .ignoresSafeArea()
            
            // UI Overlays
            VStack(spacing: 0) {
                // Top Bar
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                
                Spacer()
                
                // Time Controls (Rise/Now/Set) - Right side
                timeControls
                    .padding(.trailing, 20)
                    .padding(.top, 100)
                
                Spacer()
                
                // Circular Time Selector
                if viewModel.showingTimeSelector {
                    circularTimeSelector
                        .padding(.bottom, 200)
                        .transition(.scale.combined(with: .opacity))
                }
                
                // Bottom Controls with Location
                bottomControls
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: viewModel.showingTimeSelector)
    }
    
    // MARK: - Map Style
    private var mapStyle: MapStyle {
        switch viewModel.mapType {
        case .standard3D:
            return .standard(elevation: .realistic)
        case .satellite:
            return .imagery(elevation: .realistic)
        case .hybrid:
            return .hybrid(elevation: .realistic)
        }
    }
    
    // MARK: - Top Bar
    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3)
                    .foregroundColor(.primary)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            
            Text("Sun Path Map")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.blue, Color.purple],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .padding(.leading, 8)
            
            Spacer()
            
            // Map type selector
            Menu {
                Button {
                    viewModel.mapType = .standard3D
                } label: {
                    Label("3D Standard", systemImage: "map")
                    if viewModel.mapType == .standard3D {
                        Image(systemName: "checkmark")
                    }
                }
                
                Button {
                    viewModel.mapType = .satellite
                } label: {
                    Label("Satellite", systemImage: "globe")
                    if viewModel.mapType == .satellite {
                        Image(systemName: "checkmark")
                    }
                }
                
                Button {
                    viewModel.mapType = .hybrid
                } label: {
                    Label("Hybrid", systemImage: "map.fill")
                    if viewModel.mapType == .hybrid {
                        Image(systemName: "checkmark")
                    }
                }
            } label: {
                Image(systemName: "map")
                    .font(.title3)
                    .foregroundColor(.primary)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
    }
    
    // MARK: - Time Controls (Rise/Now/Set)
    private var timeControls: some View {
        VStack(spacing: 12) {
            // Rise button
            if let sunrise = viewModel.solarEvents?.sunrise {
                Button {
                    viewModel.jumpToTime(sunrise)
                } label: {
                    Text("Rise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
            
            // Now button
            Button {
                viewModel.resetToCurrentTime()
            } label: {
                Text("Now")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            
            // Set button
            if let sunset = viewModel.solarEvents?.sunset {
                Button {
                    viewModel.jumpToTime(sunset)
                } label: {
                    Text("Set")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
        }
    }
    
    // MARK: - Circular Time Selector
    private var circularTimeSelector: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let radius = size * 0.35
            
            ZStack {
                // Outer dotted arc
                Circle()
                    .stroke(style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    .foregroundColor(.white.opacity(0.5))
                    .frame(width: radius * 2, height: radius * 2)
                
                // Inner solid arc (sun path from sunrise to sunset)
                if let sunrise = viewModel.solarEvents?.sunrise,
                   let sunset = viewModel.solarEvents?.sunset {
                    let startAngle = angleForTime(sunrise)
                    let endAngle = angleForTime(sunset)
                    
                    Path { path in
                        path.addArc(
                            center: CGPoint(x: size / 2, y: size / 2),
                            radius: radius * 0.85,
                            startAngle: .degrees(startAngle),
                            endAngle: .degrees(endAngle),
                            clockwise: false
                        )
                    }
                    .stroke(.white, lineWidth: 3)
                }
                
                // Time indicator dot
                if let position = viewModel.currentPosition {
                    let angle = angleForTime(position.date)
                    let x = size / 2 + cos(angle * .pi / 180) * radius * 0.85
                    let y = size / 2 + sin(angle * .pi / 180) * radius * 0.85
                    
                    Circle()
                        .fill(.orange)
                        .frame(width: 12, height: 12)
                        .position(x: x, y: y)
                }
                
                // Time label
                if let position = viewModel.currentPosition {
                    Text(position.timeString)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .offset(y: radius * 0.3)
                }
            }
        }
        .frame(height: 200)
    }
    
    private func angleForTime(_ date: Date) -> Double {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let totalMinutes = hour * 60 + minute
        
        // Convert to angle: 0° = top (midnight), 180° = bottom (noon)
        let minutesInDay = 24 * 60
        let angle = (Double(totalMinutes) / Double(minutesInDay)) * 360 - 90 // Start at top
        return angle
    }
    
    // MARK: - Bottom Controls
    private var bottomControls: some View {
        VStack(spacing: 12) {
            // Location Bar (Sunlitt-style)
            HStack {
                Button {
                    // Share action
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.title3)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.gray.opacity(0.3), in: Circle())
                }
                
                Spacer()
                
                VStack(spacing: 2) {
                    if !viewModel.currentLocationName.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "heart.fill")
                                .font(.caption)
                                .foregroundColor(.white)
                            Text(viewModel.currentLocationName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                    
                    if !viewModel.currentTimeZone.isEmpty {
                        Text(viewModel.currentTimeZone)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
                
                Spacer()
                
                Button {
                    // More options
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.title3)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.gray.opacity(0.3), in: Circle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            
            // Control Buttons Row
            HStack(spacing: 16) {
                // Today Button
                Button {
                    viewModel.selectedDate = Date()
                    viewModel.resetToCurrentTime()
                } label: {
                    Text("Today")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                
                Spacer()
                
                // Time Selector Toggle
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        viewModel.showingTimeSelector.toggle()
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: viewModel.showingTimeSelector ? "clock.fill" : "clock")
                        .font(.title2)
                        .foregroundColor(viewModel.showingTimeSelector ? .blue : .primary)
                        .frame(width: 50, height: 50)
                        .background(.ultraThinMaterial, in: Circle())
                }
                
                // Map view toggle
                Button {
                    // Toggle between 2D and 3D
                } label: {
                    Text("2D")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
        }
    }
}

// MARK: - Helper Functions for Sun Path and Shadows
extension SunlittMapView {
    private func calculateSunPathCoordinates(
        sunPath: [SolarPosition],
        centerLocation: CLLocationCoordinate2D
    ) -> [CLLocationCoordinate2D] {
        return sunPath.compactMap { position -> CLLocationCoordinate2D? in
            // Project sun path onto map
            // The sun path is visualized as an arc in the sky
            // We project it onto the map as a curved line
            let azimuthRad = position.azimuth * .pi / 180
            let altitudeRad = position.altitude * .pi / 180
            
            // Scale factor based on altitude (higher sun = smaller offset)
            let scale = (90 - position.altitude) / 90.0
            let offset = 0.002 * scale // Adjust for visibility
            
            // Calculate offset coordinates
            let latOffset = offset * cos(azimuthRad)
            let lonOffset = offset * sin(azimuthRad) / cos(centerLocation.latitude * .pi / 180)
            
            return CLLocationCoordinate2D(
                latitude: centerLocation.latitude + latOffset,
                longitude: centerLocation.longitude + lonOffset
            )
        }
    }
    
    private func calculateSunCoordinate(
        sunPosition: SolarPosition,
        centerLocation: CLLocationCoordinate2D
    ) -> CLLocationCoordinate2D {
        let azimuthRad = sunPosition.azimuth * .pi / 180
        let scale = (90 - sunPosition.altitude) / 90.0
        let offset = 0.002 * scale
        
        let latOffset = offset * cos(azimuthRad)
        let lonOffset = offset * sin(azimuthRad) / cos(centerLocation.latitude * .pi / 180)
        
        return CLLocationCoordinate2D(
            latitude: centerLocation.latitude + latOffset,
            longitude: centerLocation.longitude + lonOffset
        )
    }
    
    private func calculateShadowEnd(
        from: CLLocationCoordinate2D,
        sunPosition: SolarPosition
    ) -> CLLocationCoordinate2D {
        // Calculate shadow direction (opposite to sun azimuth)
        let shadowDirection = (sunPosition.azimuth + 180).truncatingRemainder(dividingBy: 360)
        
        // Calculate shadow length based on altitude
        let buildingHeight: Double = 10.0 // Standard building height in meters
        let altitudeRad = sunPosition.altitude * .pi / 180
        guard altitudeRad > 0 else {
            // Sun below horizon, no shadow
            return from
        }
        
        let shadowLength = buildingHeight / tan(altitudeRad)
        
        // Convert to coordinate offset
        let directionRad = shadowDirection * .pi / 180
        let latOffset = shadowLength * cos(directionRad) / 111000 // meters per degree
        let lonOffset = shadowLength * sin(directionRad) / (111000 * cos(from.latitude * .pi / 180))
        
        return CLLocationCoordinate2D(
            latitude: from.latitude + latOffset,
            longitude: from.longitude + lonOffset
        )
    }
}

// MARK: - Preview
#Preview {
    SunlittMapView()
}

