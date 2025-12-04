//
//  PhotoMapView.swift
//  PicTour
//
//  A sophisticated interactive map for discovering photography locations
//  Features: Dynamic photo pins, zoom-based clustering, detailed location sheets
//

import SwiftUI
import MapKit
import CoreLocation
import Combine

// MARK: - Data Models

struct PhotoLocation: Identifiable, Equatable, Hashable {
    let id = UUID()
    let name: String
    let subtitle: String
    let coordinate: CLLocationCoordinate2D
    let photos: [PhotoData]
    let difficulty: Difficulty
    let locationType: LocationType
    let bestTime: BestTime
    let entranceFee: EntranceFee
    let gearSuggestions: [String]
    let directions: DirectionsInfo
    
    var primaryPhoto: PhotoData? { photos.first }
    
    enum Difficulty: String, Hashable {
        case easy = "Easy"
        case moderate = "Moderate"
        case challenging = "Challenging"
    }
    
    enum LocationType: String, Hashable {
        case publicLocation = "Public Location"
        case privateProperty = "Private Property"
        case permitRequired = "Permit Required"
    }
    
    enum BestTime: String, Hashable {
        case anytime = "Anytime"
        case sunrise = "Sunrise"
        case sunset = "Sunset"
        case goldenHour = "Golden Hour"
        case blueHour = "Blue Hour"
        case night = "Night"
    }
    
    enum EntranceFee: String, Hashable {
        case free = "Free Entrance"
        case paid = "Paid Entrance"
        case donation = "Donation Suggested"
    }
    
    static func == (lhs: PhotoLocation, rhs: PhotoLocation) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct PhotoData: Identifiable, Hashable {
    let id = UUID()
    let imageName: String // Asset name - leave empty for placeholder
    let photographer: String
    let dateCaptured: Date
    let timeOfDay: String
    let metadata: PhotoMetadata
    let gear: GearInfo
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    static func == (lhs: PhotoData, rhs: PhotoData) -> Bool {
        lhs.id == rhs.id
    }
}

struct PhotoMetadata: Hashable {
    let shutterSpeed: String
    let aperture: String
    let focalLength: String
    let iso: String
}

struct GearInfo: Hashable {
    let cameraBody: String
    let cameraBodyImage: String // Asset name
    let lens: String
    let lensImage: String // Asset name
    let accessories: [String]
}

struct DirectionsInfo: Hashable {
    let coordinates: String
    let description: String
    let parkingInfo: String?
    let publicTransit: String?
}

struct WeatherData {
    let location: String
    let condition: String
    let temperature: Int
    let forecast: [DayForecast]
}

struct DayForecast: Identifiable {
    let id = UUID()
    let day: String
    let condition: WeatherCondition
    let highTemp: Int
    let lowTemp: Int
    
    enum WeatherCondition: String {
        case sunny = "sun.max.fill"
        case partlyCloudy = "cloud.sun.fill"
        case cloudy = "cloud.fill"
        case rainy = "cloud.rain.fill"
        case stormy = "cloud.bolt.rain.fill"
    }
}

// MARK: - Main Map View

struct PhotoMapView: View {
    @StateObject private var viewModel = PhotoMapViewModel()
    @State private var selectedLocation: PhotoLocation?
    @State private var showingDetail = false
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            span: MKCoordinateSpan(latitudeDelta: 0.15, longitudeDelta: 0.15)
        )
    )
    @State private var currentZoom: Double = 0.15
    
    private let zoomThreshold: Double = 0.08 // Show photos when zoomed in past this
    
    var body: some View {
        ZStack(alignment: .top) {
            // Map
            Map(position: $cameraPosition, selection: $selectedLocation) {
                ForEach(viewModel.locations) { location in
                    Annotation(location.name, coordinate: location.coordinate, anchor: .bottom) {
                        PhotoPinView(
                            location: location,
                            showPhoto: currentZoom < zoomThreshold,
                            isSelected: selectedLocation?.id == location.id
                        )
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3)) {
                                selectedLocation = location
                                showingDetail = true
                            }
                        }
                    }
                    .tag(location)
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .onMapCameraChange { context in
                currentZoom = context.region.span.latitudeDelta
            }
            .ignoresSafeArea(edges: .top)
            
            // Navigation Header
            VStack {
                HStack {
                    Button(action: { /* Navigate back */ }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.primary)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    
                    Spacer()
                    
                    // Search button
                    Button(action: { /* Open search */ }) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    
                    // Filter button
                    Button(action: { /* Open filters */ }) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                
                Spacer()
            }
            
            // Location Callout (appears when pin tapped but before full detail)
            if let location = selectedLocation, !showingDetail {
                VStack {
                    Spacer()
                    LocationCalloutView(location: location) {
                        showingDetail = true
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 100)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .sheet(isPresented: $showingDetail) {
            if let location = selectedLocation {
                LocationDetailView(location: location, weather: viewModel.sampleWeather)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .overlay(alignment: .bottom) {
            // Tab Bar
            TabBarView()
        }
    }
}

// MARK: - Photo Pin View

struct PhotoPinView: View {
    let location: PhotoLocation
    let showPhoto: Bool
    let isSelected: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            if showPhoto, let photo = location.primaryPhoto {
                // Expanded pin with photo
                VStack(spacing: 0) {
                    // Photo container
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.white)
                            .frame(width: 70, height: 70)
                            .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
                        
                        // Photo placeholder - replace with actual image
                        if !photo.imageName.isEmpty {
                            Image(photo.imageName)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        } else {
                            // Placeholder
                            RoundedRectangle(cornerRadius: 6)
                                .fill(LinearGradient(
                                    colors: [.orange.opacity(0.6), .pink.opacity(0.6)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                                .frame(width: 64, height: 64)
                                .overlay {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(.white.opacity(0.8))
                                }
                        }
                    }
                    
                    // Pin stem
                    Triangle()
                        .fill(.white)
                        .frame(width: 16, height: 10)
                        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 2)
                }
                .scaleEffect(isSelected ? 1.1 : 1.0)
                .animation(.spring(response: 0.3), value: isSelected)
            } else {
                // Simple pin marker
                ZStack {
                    Circle()
                        .fill(.white)
                        .frame(width: 32, height: 32)
                        .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
                    
                    Circle()
                        .fill(Color.red)
                        .frame(width: 24, height: 24)
                    
                    Circle()
                        .fill(.white)
                        .frame(width: 8, height: 8)
                }
                .scaleEffect(isSelected ? 1.2 : 1.0)
                .animation(.spring(response: 0.3), value: isSelected)
            }
        }
    }
}

// MARK: - Location Callout View

struct LocationCalloutView: View {
    let location: PhotoLocation
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Photo thumbnail
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 80, height: 60)
                    
                    if let photo = location.primaryPhoto, !photo.imageName.isEmpty {
                        Image(photo.imageName)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 80, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        // Placeholder gradient
                        RoundedRectangle(cornerRadius: 8)
                            .fill(LinearGradient(
                                colors: [.orange, .red],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                            .frame(width: 80, height: 60)
                            .overlay {
                                Image(systemName: "photo.fill")
                                    .foregroundColor(.white.opacity(0.7))
                            }
                    }
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(location.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Text("Directions")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Location Detail View

struct LocationDetailView: View {
    let location: PhotoLocation
    let weather: WeatherData
    
    @State private var selectedTab: DetailTab = .plan
    @Environment(\.dismiss) private var dismiss
    
    enum DetailTab: String, CaseIterable {
        case plan = "Plan"
        case tips = "Tips"
        case gear = "Gear"
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Tab Selector
                    HStack(spacing: 32) {
                        ForEach(DetailTab.allCases, id: \.self) { tab in
                            Button(action: { selectedTab = tab }) {
                                Text(tab.rawValue)
                                    .font(.system(size: 16, weight: selectedTab == tab ? .semibold : .regular))
                                    .foregroundColor(selectedTab == tab ? Color(hex: "2DD4BF") : .secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    
                    Divider()
                    
                    // Tab Content
                    switch selectedTab {
                    case .plan:
                        PlanTabView(location: location, weather: weather)
                    case .tips:
                        TipsTabView(location: location)
                    case .gear:
                        GearTabView(location: location)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                }
                
                ToolbarItem(placement: .principal) {
                    Text(location.name)
                        .font(.system(size: 17, weight: .semibold))
                }
            }
        }
    }
}

// MARK: - Plan Tab

struct PlanTabView: View {
    let location: PhotoLocation
    let weather: WeatherData
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Details Section
            VStack(alignment: .leading, spacing: 16) {
                Text("Details")
                    .font(.system(size: 20, weight: .bold))
                
                // Info Grid
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        DetailChip(icon: "figure.walk", text: location.difficulty.rawValue)
                        DetailChip(icon: "mappin.circle", text: location.locationType.rawValue)
                    }
                    
                    HStack(spacing: 12) {
                        DetailChip(icon: "clock", text: location.bestTime.rawValue)
                        DetailChip(icon: "ticket", text: location.entranceFee.rawValue)
                    }
                }
                
                // Gear Suggestions
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "camera.badge.ellipsis")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(location.gearSuggestions, id: \.self) { suggestion in
                                Text("• \(suggestion)")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            
            Divider()
            
            // How to Get There
            VStack(alignment: .leading, spacing: 12) {
                Text("How to get there")
                    .font(.system(size: 20, weight: .bold))
                
                // Coordinates
                HStack(spacing: 20) {
                    CoordinateView(label: "N", value: formatCoordinate(location.coordinate.latitude, isLatitude: true))
                    CoordinateView(label: "E", value: formatCoordinate(location.coordinate.longitude, isLatitude: false))
                }
                .padding(16)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                Text(location.directions.description)
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
                
                if let transit = location.directions.publicTransit {
                    Text(transit)
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                        .lineSpacing(4)
                }
                
                // Mini Map
                MiniMapView(coordinate: location.coordinate, locationName: location.name)
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            
            Divider()
            
            // When to Go
            VStack(alignment: .leading, spacing: 12) {
                Text("When to go")
                    .font(.system(size: 20, weight: .bold))
                
                VStack(alignment: .leading, spacing: 8) {
                    InfoRow(label: "Best months", value: "All months")
                    InfoRow(label: "Best time", value: "Sunrise, Morning, Late afternoon, Sunset")
                }
                .padding(16)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                Text("The ideal months to take photos at \(location.name) are from May to September, when the weather is warm. That said, you can capture a familiar shot all year round.")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
            }
            
            Divider()
            
            // Current Weather
            WeatherCardView(weather: weather)
            
            Divider()
            
            // Community Photos
            CommunityPhotosSection(photos: location.photos)
        }
        .padding(20)
    }
    
    private func formatCoordinate(_ value: Double, isLatitude: Bool) -> String {
        let degrees = Int(abs(value))
        let minutes = Int((abs(value) - Double(degrees)) * 60)
        let seconds = ((abs(value) - Double(degrees)) * 60 - Double(minutes)) * 60
        return "\(degrees)° \(minutes)' \(String(format: "%.3f", seconds))\""
    }
}

// MARK: - Tips Tab

struct TipsTabView: View {
    let location: PhotoLocation
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Gear Section
            VStack(alignment: .leading, spacing: 16) {
                Text("Gear")
                    .font(.system(size: 20, weight: .bold))
                
                if let photo = location.primaryPhoto {
                    GearItemRow(
                        imageName: photo.gear.cameraBodyImage,
                        title: photo.gear.cameraBody,
                        showArrow: true
                    )
                    
                    Divider()
                    
                    GearItemRow(
                        imageName: photo.gear.lensImage,
                        title: photo.gear.lens,
                        showArrow: true
                    )
                }
            }
            
            Divider()
            
            // About the Shot
            VStack(alignment: .leading, spacing: 16) {
                Text("About the shot")
                    .font(.system(size: 20, weight: .bold))
                
                if let photo = location.primaryPhoto {
                    VStack(spacing: 16) {
                        HStack {
                            MetadataItem(label: "Shutter Speed", value: photo.metadata.shutterSpeed)
                            Spacer()
                            MetadataItem(label: "Aperture", value: photo.metadata.aperture)
                        }
                        
                        Divider()
                        
                        HStack {
                            MetadataItem(label: "Focal Length", value: photo.metadata.focalLength)
                            Spacer()
                            MetadataItem(label: "ISO", value: photo.metadata.iso)
                        }
                        
                        Divider()
                        
                        HStack {
                            MetadataItem(label: "Captured", value: formatCaptureDate(photo.dateCaptured, timeOfDay: photo.timeOfDay))
                            Spacer()
                        }
                    }
                    .padding(16)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(20)
    }
    
    private func formatCaptureDate(_ date: Date, timeOfDay: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy"
        return "\(timeOfDay) on \(formatter.string(from: date))"
    }
}

// MARK: - Gear Tab

struct GearTabView: View {
    let location: PhotoLocation
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let photo = location.primaryPhoto {
                // Camera Body
                VStack(alignment: .leading, spacing: 12) {
                    Text("Camera")
                        .font(.system(size: 20, weight: .bold))
                    
                    GearDetailCard(
                        imageName: photo.gear.cameraBodyImage,
                        name: photo.gear.cameraBody,
                        description: "Full-frame mirrorless camera"
                    )
                }
                
                Divider()
                
                // Lens
                VStack(alignment: .leading, spacing: 12) {
                    Text("Lens")
                        .font(.system(size: 20, weight: .bold))
                    
                    GearDetailCard(
                        imageName: photo.gear.lensImage,
                        name: photo.gear.lens,
                        description: "Telephoto zoom lens"
                    )
                }
                
                Divider()
                
                // Accessories
                if !photo.gear.accessories.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Accessories")
                            .font(.system(size: 20, weight: .bold))
                        
                        ForEach(photo.gear.accessories, id: \.self) { accessory in
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(Color(hex: "2DD4BF"))
                                Text(accessory)
                                    .font(.system(size: 15))
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
    }
}

// MARK: - Supporting Views

struct DetailChip: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct CoordinateView: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(label) \(value)")
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(.primary)
        }
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 15))
                .foregroundColor(.primary)
        }
    }
}

struct MetadataItem: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.primary)
        }
    }
}

struct GearItemRow: View {
    let imageName: String
    let title: String
    let showArrow: Bool
    
    var body: some View {
        HStack(spacing: 16) {
            // Gear image placeholder
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.systemGray6))
                    .frame(width: 60, height: 60)
                
                if !imageName.isEmpty {
                    Image(imageName)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 50, height: 50)
                } else {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.secondary)
                }
            }
            
            Text(title)
                .font(.system(size: 15, weight: .medium))
            
            Spacer()
            
            if showArrow {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
        }
        .padding(12)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct GearDetailCard: View {
    let imageName: String
    let name: String
    let description: String
    
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6))
                    .frame(width: 80, height: 80)
                
                if !imageName.isEmpty {
                    Image(imageName)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 70, height: 70)
                } else {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.secondary)
                }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 16, weight: .semibold))
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(16)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct WeatherCardView: View {
    let weather: WeatherData
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Current Weather")
                .font(.system(size: 20, weight: .bold))
            
            VStack(spacing: 16) {
                // Current conditions
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: "cloud.sun.fill")
                                .font(.system(size: 24))
                                .symbolRenderingMode(.multicolor)
                            Text(weather.location)
                                .font(.system(size: 17, weight: .semibold))
                        }
                        Text(weather.condition)
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Text("\(weather.temperature)°F")
                        .font(.system(size: 32, weight: .light))
                }
                
                Divider()
                
                // 5-day forecast
                HStack(spacing: 0) {
                    ForEach(weather.forecast) { day in
                        VStack(spacing: 8) {
                            Text(day.day)
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            
                            Image(systemName: day.condition.rawValue)
                                .font(.system(size: 20))
                                .symbolRenderingMode(.multicolor)
                            
                            Text("\(day.highTemp)°")
                                .font(.system(size: 14, weight: .medium))
                            Text("\(day.lowTemp)°")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [Color(hex: "2DD4BF").opacity(0.15), Color(hex: "06B6D4").opacity(0.1)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}

struct CommunityPhotosSection: View {
    let photos: [PhotoData]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Community Photos")
                .font(.system(size: 20, weight: .bold))
            
            // Photo grid
            HStack(spacing: 8) {
                ForEach(photos.prefix(3)) { photo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray5))
                            .aspectRatio(1, contentMode: .fit)
                        
                        if !photo.imageName.isEmpty {
                            Image(photo.imageName)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else {
                            // Placeholder
                            Image(systemName: "photo.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            
            Text("Help others by sharing your own creative perspective at this location")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            
            Button(action: { /* Add photo action */ }) {
                Text("Add Photo")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(.systemGray5))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

struct MiniMapView: View {
    let coordinate: CLLocationCoordinate2D
    let locationName: String
    
    var body: some View {
        Map {
            Marker(locationName, coordinate: coordinate)
                .tint(.red)
        }
        .mapStyle(.standard)
        .disabled(true)
        .overlay(alignment: .bottomLeading) {
            Text("Google")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .padding(8)
        }
    }
}

struct TabBarView: View {
    @State private var selectedTab = 0
    
    var body: some View {
        HStack(spacing: 0) {
            TabBarButton(icon: "house.fill", isSelected: selectedTab == 0) { selectedTab = 0 }
            TabBarButton(icon: "person.fill", isSelected: selectedTab == 1) { selectedTab = 1 }
            TabBarButton(icon: "book.fill", isSelected: selectedTab == 2) { selectedTab = 2 }
            TabBarButton(icon: "person.2.fill", isSelected: selectedTab == 3) { selectedTab = 3 }
            TabBarButton(icon: "person.crop.circle.badge.magnifyingglass", isSelected: selectedTab == 4) { selectedTab = 4 }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }
}

struct TabBarButton: View {
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundColor(isSelected ? .primary : .secondary)
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Helper Shapes

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - View Model

@MainActor
class PhotoMapViewModel: ObservableObject {
    @Published var locations: [PhotoLocation] = []
    
    let sampleWeather = WeatherData(
        location: "Manarola",
        condition: "Rain, Partially cloudy",
        temperature: 52,
        forecast: [
            DayForecast(day: "Thu", condition: .cloudy, highTemp: 58, lowTemp: 46),
            DayForecast(day: "Fri", condition: .partlyCloudy, highTemp: 57, lowTemp: 50),
            DayForecast(day: "Sat", condition: .cloudy, highTemp: 52, lowTemp: 48),
            DayForecast(day: "Sun", condition: .sunny, highTemp: 54, lowTemp: 49),
            DayForecast(day: "Mon", condition: .sunny, highTemp: 54, lowTemp: 48)
        ]
    )
    
    init() {
        loadSampleLocations()
    }
    
    private func loadSampleLocations() {
        // Sample data - replace with your actual data source
        locations = [
            PhotoLocation(
                name: "Lands End, San Francisco",
                subtitle: "Coastal trail with stunning views",
                coordinate: CLLocationCoordinate2D(latitude: 37.7847, longitude: -122.5058),
                photos: [
                    PhotoData(
                        imageName: "GoldenGateBridgeViewpoint",
                        photographer: "John Smith",
                        dateCaptured: Date(),
                        timeOfDay: "Late-Afternoon",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/125 sec",
                            aperture: "f/5.6",
                            focalLength: "150mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony Alpha 7 III",
                            cameraBodyImage: "SonyAlpha7III",
                            lens: "Sony FE 70-200mm f/4 G OSS Lens",
                            lensImage: "Sony70-200mm",
                            accessories: ["Tripod", "Polarizing Filter", "Remote Shutter"]
                        )
                    )
                ],
                difficulty: .easy,
                locationType: .publicLocation,
                bestTime: .anytime,
                entranceFee: .free,
                gearSuggestions: [
                    "Telephoto lens (150mm)",
                    "Tripod",
                    "Good walking shoes",
                    "Sunscreen (in summer)",
                    "Model (optional)"
                ],
                directions: DirectionsInfo(
                    coordinates: "37.7847° N, 122.5058° W",
                    description: "This photo was taken from Lands End. The area is easily accessible by car or public transit.",
                    parkingInfo: "Street parking available along Point Lobos Ave",
                    publicTransit: "Take the 38 Geary bus to the end of the line, then walk north."
                )
            ),
            PhotoLocation(
                name: "Golden Gate Bridge Vista",
                subtitle: "Classic San Francisco viewpoint",
                coordinate: CLLocationCoordinate2D(latitude: 37.8199, longitude: -122.4783),
                photos: [
                    PhotoData(
                        imageName: "GoldenGateBridgeVertical",
                        photographer: "Jane Doe",
                        dateCaptured: Date(),
                        timeOfDay: "Sunrise",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/250 sec",
                            aperture: "f/8",
                            focalLength: "24mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R5",
                            cameraBodyImage: "CanonEOSR5",
                            lens: "Canon RF 24-70mm f/2.8L IS USM",
                            lensImage: "CanonRF20mm",
                            accessories: ["Tripod", "ND Filter"]
                        )
                    )
                ],
                difficulty: .easy,
                locationType: .publicLocation,
                bestTime: .sunrise,
                entranceFee: .free,
                gearSuggestions: [
                    "Wide-angle lens",
                    "Tripod",
                    "ND filters for long exposures",
                    "Warm layers (foggy mornings)"
                ],
                directions: DirectionsInfo(
                    coordinates: "37.8199° N, 122.4783° W",
                    description: "Battery Spencer offers one of the most iconic views of the Golden Gate Bridge.",
                    parkingInfo: "Limited parking at Battery Spencer",
                    publicTransit: "Take Golden Gate Transit bus 30 from downtown SF"
                )
            ),
            PhotoLocation(
                name: "Fisherman's Wharf",
                subtitle: "Iconic waterfront destination",
                coordinate: CLLocationCoordinate2D(latitude: 37.8080, longitude: -122.4177),
                photos: [
                    PhotoData(
                        imageName: "FishermansWharf",
                        photographer: "Mike Wilson",
                        dateCaptured: Date(),
                        timeOfDay: "Golden Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/500 sec",
                            aperture: "f/4",
                            focalLength: "85mm",
                            iso: "400"
                        ),
                        gear: GearInfo(
                            cameraBody: "Nikon Z6 II",
                            cameraBodyImage: "SonyAlpha7III",
                            lens: "Nikon Z 85mm f/1.8 S",
                            lensImage: "CanonRF85mm",
                            accessories: ["None required"]
                        )
                    )
                ],
                difficulty: .easy,
                locationType: .publicLocation,
                bestTime: .goldenHour,
                entranceFee: .free,
                gearSuggestions: [
                    "Portrait lens (85mm)",
                    "Street photography setup",
                    "Comfortable walking shoes"
                ],
                directions: DirectionsInfo(
                    coordinates: "37.8080° N, 122.4177° W",
                    description: "Located along the northern waterfront, Fisherman's Wharf is easily accessible.",
                    parkingInfo: "Multiple parking garages nearby",
                    publicTransit: "Take F-line streetcar or cable car Powell-Hyde line"
                )
            ),
            PhotoLocation(
                name: "Presidio Overlook",
                subtitle: "Historic park with bay views",
                coordinate: CLLocationCoordinate2D(latitude: 37.7989, longitude: -122.4662),
                photos: [
                    PhotoData(
                        imageName: "GoldenGateBridgeScenic",
                        photographer: "Sarah Chen",
                        dateCaptured: Date(),
                        timeOfDay: "Late-Afternoon",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/320 sec",
                            aperture: "f/11",
                            focalLength: "35mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Fujifilm X-T5",
                            cameraBodyImage: "SonyAlpha7III",
                            lens: "Fujifilm XF 23mm f/1.4 R LM WR",
                            lensImage: "CanonRF20mm",
                            accessories: ["Polarizing filter"]
                        )
                    )
                ],
                difficulty: .moderate,
                locationType: .publicLocation,
                bestTime: .sunset,
                entranceFee: .free,
                gearSuggestions: [
                    "Wide to normal lens",
                    "Polarizing filter",
                    "Hiking boots for trails"
                ],
                directions: DirectionsInfo(
                    coordinates: "37.7989° N, 122.4662° W",
                    description: "The Presidio offers numerous scenic overlooks with views of the bay and bridge.",
                    parkingInfo: "Free parking throughout the Presidio",
                    publicTransit: "PresidiGo shuttle runs throughout the park"
                )
            ),
            PhotoLocation(
                name: "Baker Beach",
                subtitle: "Beach with bridge backdrop",
                coordinate: CLLocationCoordinate2D(latitude: 37.7936, longitude: -122.4836),
                photos: [
                    PhotoData(
                        imageName: "GoldenGateBridgeSunset",
                        photographer: "David Park",
                        dateCaptured: Date(),
                        timeOfDay: "Sunset",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/60 sec",
                            aperture: "f/16",
                            focalLength: "16mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony Alpha 7R V",
                            cameraBodyImage: "SonyAlpha7III",
                            lens: "Sony FE 16-35mm f/2.8 GM",
                            lensImage: "SonyLens70mm",
                            accessories: ["Tripod", "ND Grad filter", "Lens cloth for spray"]
                        )
                    )
                ],
                difficulty: .easy,
                locationType: .publicLocation,
                bestTime: .sunset,
                entranceFee: .free,
                gearSuggestions: [
                    "Ultra-wide lens",
                    "Tripod for long exposures",
                    "ND Graduated filter",
                    "Weather protection for gear"
                ],
                directions: DirectionsInfo(
                    coordinates: "37.7936° N, 122.4836° W",
                    description: "Baker Beach provides a unique ground-level perspective of the Golden Gate Bridge.",
                    parkingInfo: "Free parking lot at the beach",
                    publicTransit: "Take bus 29 Sunset to Bowley St & Gibson Rd"
                )
            ),
            PhotoLocation(
                name: "Marin Headlands",
                subtitle: "Dramatic coastal cliffs",
                coordinate: CLLocationCoordinate2D(latitude: 37.8270, longitude: -122.4994),
                photos: [
                    PhotoData(
                        imageName: "GoldenGateBridgeBlueHour",
                        photographer: "Emily Torres",
                        dateCaptured: Date(),
                        timeOfDay: "Blue Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "30 sec",
                            aperture: "f/8",
                            focalLength: "24mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R6 Mark II",
                            cameraBodyImage: "CanonEOSR6MarkII",
                            lens: "Canon RF 15-35mm f/2.8L IS USM",
                            lensImage: "CanonRF20mm",
                            accessories: ["Sturdy tripod", "Remote trigger", "Headlamp"]
                        )
                    )
                ],
                difficulty: .moderate,
                locationType: .publicLocation,
                bestTime: .blueHour,
                entranceFee: .free,
                gearSuggestions: [
                    "Wide-angle lens",
                    "Sturdy tripod",
                    "Remote shutter release",
                    "Warm clothing",
                    "Flashlight for trails"
                ],
                directions: DirectionsInfo(
                    coordinates: "37.8270° N, 122.4994° W",
                    description: "Cross the Golden Gate Bridge and take the first exit to Marin Headlands.",
                    parkingInfo: "Parking at various viewpoints along Conzelman Road",
                    publicTransit: "Limited transit options; car recommended"
                )
            )
        ]
    }
}

// MARK: - Preview

#Preview {
    PhotoMapView()
}
