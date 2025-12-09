import SwiftUI
import ARKit
import RealityKit
import CoreLocation
import Combine
import os.log

// MARK: - Logging
private extension Logger {
    static let solarAR = Logger(subsystem: "com.pictour.solarAR", category: "SolarAR")
    static let location = Logger(subsystem: "com.pictour.solarAR", category: "Location")
    static let arSession = Logger(subsystem: "com.pictour.solarAR", category: "ARSession")
}

// MARK: - Solar Calculator Engine
/// High-precision solar position calculator using NOAA algorithms
/// Thread-safe, optimized for real-time calculations
@MainActor
final class SolarCalculator {
    
    // MARK: - Solar Position
    /// Calculates sun position with sub-degree accuracy using NOAA Solar Position Algorithm
    static func sunPosition(for date: Date, latitude: Double, longitude: Double) -> SolarPosition {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        
        // Safe unwrapping with fallback values
        let year = Double(components.year ?? 2024)
        let month = Double(components.month ?? 1)
        let day = Double(components.day ?? 1)
        let hour = Double(components.hour ?? 12) + Double(components.minute ?? 0) / 60.0 + Double(components.second ?? 0) / 3600.0
        
        // Calculate Julian Day
        let a = floor((14 - month) / 12)
        let y = year + 4800 - a
        let m = month + 12 * a - 3
        let jdn = day + floor((153 * m + 2) / 5) + 365 * y + floor(y / 4) - floor(y / 100) + floor(y / 400) - 32045
        let jd = Double(jdn) + (hour - 12) / 24
        
        // Julian centuries from J2000.0
        let T = (jd - 2451545.0) / 36525.0
        
        // Geometric mean longitude of the sun (degrees)
        var L0 = 280.46646 + 36000.76983 * T + 0.0003032 * T * T
        L0 = L0.truncatingRemainder(dividingBy: 360)
        
        // Geometric mean anomaly of the sun (degrees)
        var M = 357.52911 + 35999.05029 * T - 0.0001537 * T * T
        M = M.truncatingRemainder(dividingBy: 360)
        
        let Mrad = M * .pi / 180
        
        // Equation of center
        let C = (1.914602 - 0.004817 * T - 0.000014 * T * T) * sin(Mrad)
            + (0.019993 - 0.000101 * T) * sin(2 * Mrad)
            + 0.000289 * sin(3 * Mrad)
        
        // True longitude of the sun
        let theta = L0 + C
        
        // Apparent longitude of the sun
        let omega = 125.04 - 1934.136 * T
        var lambda = theta - 0.00569 - 0.00478 * sin(omega * .pi / 180)
        lambda = lambda.truncatingRemainder(dividingBy: 360)
        
        // Obliquity of the ecliptic
        let epsilon0 = 23.439291 - 0.0130042 * T - 0.00000016 * T * T + 0.000000504 * T * T * T
        let epsilon = epsilon0 + 0.00256 * cos(omega * .pi / 180)
        let epsilonRad = epsilon * .pi / 180
        
        // Right ascension
        let lambdaRad = lambda * .pi / 180
        let alpha = atan2(cos(epsilonRad) * sin(lambdaRad), cos(lambdaRad))
        
        // Declination
        let delta = asin(sin(epsilonRad) * sin(lambdaRad))
        
        // Greenwich mean sidereal time
        let gmst = 280.46061837 + 360.98564736629 * (jd - 2451545.0) + 0.000387933 * T * T - T * T * T / 38710000
        
        // Local sidereal time
        let lmst = (gmst + longitude).truncatingRemainder(dividingBy: 360)
        
        // Hour angle
        let H = (lmst * .pi / 180) - alpha
        
        // Local coordinates
        let lat = latitude * .pi / 180
        
        // Altitude angle
        let altitudeRad = asin(sin(lat) * sin(delta) + cos(lat) * cos(delta) * cos(H))
        let altitude = altitudeRad * 180 / .pi
        
        // Azimuth angle (from North)
        let azimuthRad = atan2(sin(H), cos(H) * sin(lat) - tan(delta) * cos(lat))
        let azimuth = (azimuthRad * 180 / .pi + 180).truncatingRemainder(dividingBy: 360)
        
        // Atmospheric refraction correction
        let correctedAltitude: Double
        if altitude > 85.0 {
            correctedAltitude = altitude
        } else {
            let te = tan(altitudeRad)
            let refraction: Double
            if altitude > 5.0 {
                refraction = 58.1 / te - 0.07 / (te * te * te) + 0.000086 / (te * te * te * te * te)
            } else if altitude > -0.575 {
                refraction = 1735.0 + altitude * (-518.2 + altitude * (103.4 + altitude * (-12.79 + altitude * 0.711)))
            } else {
                refraction = -20.772 / te
            }
            correctedAltitude = altitude + refraction / 3600.0
        }
        
        return SolarPosition(
            azimuth: azimuth,
            altitude: correctedAltitude,
            date: date,
            isVisible: correctedAltitude > -18 // Include astronomical twilight
        )
    }
    
    // MARK: - Solar Events
    static func solarEvents(for date: Date, latitude: Double, longitude: Double) -> SolarEvents {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        
        var sunrise: Date?
        var sunset: Date?
        var solarNoon: Date?
        var civilDawnStart: Date?
        var civilDawnEnd: Date?
        var goldenHourMorningStart: Date?
        var goldenHourMorningEnd: Date?
        var goldenHourEveningStart: Date?
        var goldenHourEveningEnd: Date?
        var blueHourMorningStart: Date?
        var blueHourMorningEnd: Date?
        var blueHourEveningStart: Date?
        var blueHourEveningEnd: Date?
        var maxAltitude = -90.0
        
        // Sample every 2 minutes for performance
        for minute in stride(from: 0, to: 24 * 60, by: 2) {
            guard let testDate = calendar.date(byAdding: .minute, value: minute, to: startOfDay) else { continue }
            let position = sunPosition(for: testDate, latitude: latitude, longitude: longitude)
            
            // Track solar noon
            if position.altitude > maxAltitude {
                maxAltitude = position.altitude
                solarNoon = testDate
            }
            
            let hour = calendar.component(.hour, from: testDate)
            
            // Sunrise/Sunset (0°)
            if position.altitude >= -0.5 && position.altitude <= 0.5 {
                if hour < 12 && sunrise == nil {
                    sunrise = testDate
                } else if hour >= 12 && sunset == nil {
                    sunset = testDate
                }
            }
            
            // Civil twilight (-6°)
            if position.altitude >= -6.5 && position.altitude <= -5.5 {
                if hour < 12 && civilDawnStart == nil {
                    civilDawnStart = testDate
                } else if hour < 12 {
                    civilDawnEnd = testDate
                }
            }
            
            // Golden hour (-4° to 6°)
            if position.altitude >= -4 && position.altitude <= 6 {
                if hour < 12 {
                    if goldenHourMorningStart == nil {
                        goldenHourMorningStart = testDate
                    }
                    goldenHourMorningEnd = testDate
                } else if hour >= 12 {
                    if goldenHourEveningStart == nil {
                        goldenHourEveningStart = testDate
                    }
                    goldenHourEveningEnd = testDate
                }
            }
            
            // Blue hour (-6° to -4°)
            if position.altitude >= -6 && position.altitude <= -4 {
                if hour < 12 {
                    if blueHourMorningStart == nil {
                        blueHourMorningStart = testDate
                    }
                    blueHourMorningEnd = testDate
                } else if hour >= 12 {
                    if blueHourEveningStart == nil {
                        blueHourEveningStart = testDate
                    }
                    blueHourEveningEnd = testDate
                }
            }
        }
        
        return SolarEvents(
            sunrise: sunrise,
            sunset: sunset,
            solarNoon: solarNoon,
            civilDawn: civilDawnStart != nil && civilDawnEnd != nil ? (civilDawnStart!, civilDawnEnd!) : nil,
            goldenHourMorning: goldenHourMorningStart != nil && goldenHourMorningEnd != nil ? (goldenHourMorningStart!, goldenHourMorningEnd!) : nil,
            goldenHourEvening: goldenHourEveningStart != nil && goldenHourEveningEnd != nil ? (goldenHourEveningStart!, goldenHourEveningEnd!) : nil,
            blueHourMorning: blueHourMorningStart != nil && blueHourMorningEnd != nil ? (blueHourMorningStart!, blueHourMorningEnd!) : nil,
            blueHourEvening: blueHourEveningStart != nil && blueHourEveningEnd != nil ? (blueHourEveningStart!, blueHourEveningEnd!) : nil
        )
    }
    
    // MARK: - Sun Path Generation
    /// Generates smooth sun path arc for visualization
    static func generateSunPath(for date: Date, latitude: Double, longitude: Double, intervalMinutes: Int = 10) -> [SolarPosition] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        var positions: [SolarPosition] = []
        
        for minute in stride(from: 0, to: 24 * 60, by: intervalMinutes) {
            guard let testDate = calendar.date(byAdding: .minute, value: minute, to: startOfDay) else { continue }
            let position = sunPosition(for: testDate, latitude: latitude, longitude: longitude)
            if position.altitude > -18 { // Only include visible path
                positions.append(position)
            }
        }
        
        return positions
    }
}

// MARK: - Data Models
struct SolarPosition: Identifiable, Equatable {
    let id = UUID()
    let azimuth: Double      // 0° = North, 90° = East, 180° = South, 270° = West
    let altitude: Double     // Angle above horizon (-90° to 90°)
    let date: Date
    let isVisible: Bool
    
    var timeString: String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    var compassDirection: String {
        switch azimuth {
        case 0..<22.5, 337.5...360: return "N"
        case 22.5..<67.5: return "NE"
        case 67.5..<112.5: return "E"
        case 112.5..<157.5: return "SE"
        case 157.5..<202.5: return "S"
        case 202.5..<247.5: return "SW"
        case 247.5..<292.5: return "W"
        case 292.5..<337.5: return "NW"
        default: return "N"
        }
    }
}

struct SolarEvents: Equatable {
    let sunrise: Date?
    let sunset: Date?
    let solarNoon: Date?
    let civilDawn: (start: Date, end: Date)?
    let goldenHourMorning: (start: Date, end: Date)?
    let goldenHourEvening: (start: Date, end: Date)?
    let blueHourMorning: (start: Date, end: Date)?
    let blueHourEvening: (start: Date, end: Date)?
    
    static func == (lhs: SolarEvents, rhs: SolarEvents) -> Bool {
        lhs.sunrise == rhs.sunrise &&
        lhs.sunset == rhs.sunset &&
        lhs.solarNoon == rhs.solarNoon
    }
}

// MARK: - Virtual Camera Model
/// Represents a virtual camera placement in AR space
/// Uses value semantics for thread safety
struct VirtualCamera: Identifiable, Codable, Equatable {
    let id: UUID
    let position: CodableVector3
    let rotation: CodableQuaternion
    var name: String
    let timestamp: Date
    var notes: String
    let sunPosition: CodableSolarPosition?
    
    init(
        id: UUID = UUID(),
        position: SIMD3<Float>,
        rotation: simd_quatf,
        name: String = "Camera",
        timestamp: Date = Date(),
        notes: String = "",
        sunPosition: SolarPosition? = nil
    ) {
        self.id = id
        self.position = CodableVector3(vector: position)
        self.rotation = CodableQuaternion(quaternion: rotation)
        self.name = name
        self.timestamp = timestamp
        self.notes = notes
        self.sunPosition = sunPosition.map { CodableSolarPosition(solarPosition: $0) }
    }
    
    /// Creates an updated copy with new name
    func withName(_ newName: String) -> VirtualCamera {
        VirtualCamera(
            id: id,
            position: position.vector,
            rotation: rotation.quaternion,
            name: newName,
            timestamp: timestamp,
            notes: notes,
            sunPosition: sunPosition.map { SolarPosition(azimuth: $0.azimuth, altitude: $0.altitude, date: $0.date, isVisible: true) }
        )
    }
    
    /// Creates an updated copy with new notes
    func withNotes(_ newNotes: String) -> VirtualCamera {
        VirtualCamera(
            id: id,
            position: position.vector,
            rotation: rotation.quaternion,
            name: name,
            timestamp: timestamp,
            notes: newNotes,
            sunPosition: sunPosition.map { SolarPosition(azimuth: $0.azimuth, altitude: $0.altitude, date: $0.date, isVisible: true) }
        )
    }
    
    static func == (lhs: VirtualCamera, rhs: VirtualCamera) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Codable Helpers
struct CodableVector3: Codable {
    let x: Float
    let y: Float
    let z: Float
    
    init(vector: SIMD3<Float>) {
        self.x = vector.x
        self.y = vector.y
        self.z = vector.z
    }
    
    var vector: SIMD3<Float> {
        SIMD3<Float>(x, y, z)
    }
}

struct CodableQuaternion: Codable {
    let x: Float
    let y: Float
    let z: Float
    let w: Float
    
    init(quaternion: simd_quatf) {
        self.x = quaternion.imag.x
        self.y = quaternion.imag.y
        self.z = quaternion.imag.z
        self.w = quaternion.real
    }
    
    var quaternion: simd_quatf {
        simd_quatf(ix: x, iy: y, iz: z, r: w)
    }
}

struct CodableSolarPosition: Codable {
    let azimuth: Double
    let altitude: Double
    let date: Date
    
    init(solarPosition: SolarPosition) {
        self.azimuth = solarPosition.azimuth
        self.altitude = solarPosition.altitude
        self.date = solarPosition.date
    }
}

// MARK: - AR View Model
/// Main view model for Solar AR functionality
/// Thread-safe, optimized for iOS 17+
@MainActor
final class SunARViewModel: NSObject, ObservableObject {
    // MARK: - Published Properties
    @Published var currentDate = Date()
    @Published var selectedDate = Date()
    @Published var currentPosition: SolarPosition?
    @Published var solarEvents: SolarEvents?
    @Published var sunPath: [SolarPosition] = []
    @Published var isARSessionRunning = false
    @Published var showingTimeline = false
    @Published var placedCameras: [VirtualCamera] = []
    @Published var selectedCamera: VirtualCamera?
    @Published var trackingState: String = "Initializing..."
    @Published var showingSolarInfo = true
    @Published var showingSunPath = true
    @Published var animationSpeed: Double = 1.0
    @Published var isPlacingCamera = false
    @Published var locationAuthorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var locationError: LocationError?
    @Published var viewMode: ViewMode = .ar
    @Published var currentLocationName: String = ""
    @Published var currentTimeZone: String = ""
    
    enum ViewMode {
        case ar
        case monolitt
        case map
    }
    
    // MARK: - Location Error
    enum LocationError: LocalizedError {
        case denied
        case restricted
        case unknown
        
        var errorDescription: String? {
            switch self {
            case .denied:
                return "Location access denied. Please enable location services in Settings."
            case .restricted:
                return "Location access is restricted on this device."
            case .unknown:
                return "Unable to determine location. Please try again."
            }
        }
    }
    
    // MARK: - Private Properties
    private let locationManager = CLLocationManager()
    private var currentLocation: CLLocationCoordinate2D?
    private var updateTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastSolarUpdate: Date?
    
    // MARK: - Constants
    private let updateInterval: TimeInterval = 0.5
    private let maxCameras = 20
    private let solarUpdateThrottle: TimeInterval = 0.1 // Throttle solar calculations
    
    // MARK: - User Defaults Keys
    private let camerasKey = "com.pictour.placedCameras"
    
    // MARK: - Initialization
    override init() {
        super.init()
        setupLocationManager()
        loadSavedCameras()
        setupDateObserver()
        startRealTimeUpdates()
    }
    
    // MARK: - Setup
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10 // Update only when moved 10 meters
        locationAuthorizationStatus = locationManager.authorizationStatus
        
        // Request authorization if needed
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if locationManager.authorizationStatus == .authorizedWhenInUse || 
                  locationManager.authorizationStatus == .authorizedAlways {
            locationManager.startUpdatingLocation()
        }
    }
    
    private func startRealTimeUpdates() {
        updateTimer?.invalidate()
        updateTimer = Timer.scheduledTimer(withTimeInterval: updateInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateSolarData()
            }
        }
        if let timer = updateTimer {
            RunLoop.current.add(timer, forMode: .common)
        }
        updateSolarData()
    }
    
    private func setupDateObserver() {
        $selectedDate
            .debounce(for: .milliseconds(200), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateSolarData()
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Solar Calculations
    func updateSolarData() {
        // Throttle updates to prevent excessive calculations
        let now = Date()
        if let lastUpdate = lastSolarUpdate,
           now.timeIntervalSince(lastUpdate) < solarUpdateThrottle {
            return
        }
        lastSolarUpdate = now
        
        guard let location = currentLocation else {
            return
        }
        
        // Perform calculations synchronously on main actor for simplicity
        // Solar calculations are fast enough to run on main thread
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
            longitude: longitude
        )
    }
    
    func updateLocation(_ coordinate: CLLocationCoordinate2D) {
        // Only update if location changed significantly (privacy consideration)
        if let current = currentLocation {
            let distance = CLLocation(latitude: current.latitude, longitude: current.longitude)
                .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
            
            // Only update if moved more than 10 meters
            if distance < 10 {
                return
            }
        }
        
        currentLocation = coordinate
        locationError = nil
        updateLocationName(coordinate: coordinate)
        updateSolarData()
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
    
    // MARK: - Camera Management
    func addCamera(at position: SIMD3<Float>, rotation: simd_quatf) {
        guard placedCameras.count < maxCameras else {
            let notification = UINotificationFeedbackGenerator()
            notification.notificationOccurred(.warning)
            return
        }
        
        let camera = VirtualCamera(
            position: position,
            rotation: rotation,
            name: "Camera \(placedCameras.count + 1)",
            sunPosition: currentPosition
        )
        
        placedCameras.append(camera)
        selectedCamera = camera
        saveCameras()
        
        // Haptic feedback
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.impactOccurred()
    }
    
    func updateCamera(_ camera: VirtualCamera) {
        guard let index = placedCameras.firstIndex(where: { $0.id == camera.id }) else {
            return
        }
        placedCameras[index] = camera
        saveCameras()
        
        // Update selected camera if it's the one being updated
        if selectedCamera?.id == camera.id {
            selectedCamera = camera
        }
    }
    
    func updateCameraName(_ camera: VirtualCamera, name: String) {
        let updated = camera.withName(name)
        updateCamera(updated)
    }
    
    func updateCameraNotes(_ camera: VirtualCamera, notes: String) {
        let updated = camera.withNotes(notes)
        updateCamera(updated)
    }
    
    func removeCamera(_ camera: VirtualCamera) {
        placedCameras.removeAll { $0.id == camera.id }
        if selectedCamera?.id == camera.id {
            selectedCamera = nil
        }
        saveCameras()
    }
    
    func clearAllCameras() {
        placedCameras.removeAll()
        selectedCamera = nil
        saveCameras()
        
        let notification = UINotificationFeedbackGenerator()
        notification.notificationOccurred(.success)
    }
    
    // MARK: - Persistence
    private func saveCameras() {
        if let encoded = try? JSONEncoder().encode(placedCameras) {
            UserDefaults.standard.set(encoded, forKey: camerasKey)
        }
    }
    
    private func loadSavedCameras() {
        guard let data = UserDefaults.standard.data(forKey: camerasKey) else {
            return
        }
        
        if let cameras = try? JSONDecoder().decode([VirtualCamera].self, from: data) {
            placedCameras = cameras
        } else {
            // Clear corrupted data
            UserDefaults.standard.removeObject(forKey: camerasKey)
        }
    }
    
    // MARK: - Time Controls
    func jumpToTime(_ date: Date) {
        selectedDate = date
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    
    func resetToCurrentTime() {
        selectedDate = Date()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    
    func advanceTime(by minutes: Int) {
        if let newDate = Calendar.current.date(byAdding: .minute, value: minutes, to: selectedDate) {
            selectedDate = newDate
        }
    }
    
    deinit {
        updateTimer?.invalidate()
        locationManager.stopUpdatingLocation()
        cancellables.removeAll()
    }
}

// MARK: - CLLocationManagerDelegate
extension SunARViewModel: CLLocationManagerDelegate {
        nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            updateLocation(location.coordinate)
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.locationAuthorizationStatus = status
            
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                manager.startUpdatingLocation()
                self.locationError = nil
            case .denied:
                self.locationError = .denied
            case .restricted:
                self.locationError = .restricted
            case .notDetermined:
                self.locationError = nil
            @unknown default:
                self.locationError = .unknown
            }
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.locationError = .unknown
        }
    }
}

// MARK: - Main AR View
struct SunARView: View {
    @StateObject private var viewModel = SunARViewModel()
    @State private var showingCameraList = false
    @State private var showingSettings = false
    @State private var showingCameraEditor = false
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        ZStack {
            // AR View, Monolitt View, or Map View
            switch viewModel.viewMode {
            case .ar:
                ARViewContainer(viewModel: viewModel)
                    .edgesIgnoringSafeArea(.all)
            case .monolitt:
                MonolittView(viewModel: viewModel)
                    .edgesIgnoringSafeArea(.all)
            case .map:
                SunlittMapView()
                    .edgesIgnoringSafeArea(.all)
            }
            
            // UI Overlays
            VStack(spacing: 0) {
                // Top Bar
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                
                Spacer()
                
                // Sunlitt-style Time Controls (Rise/Now/Set buttons)
                if viewModel.viewMode == .ar {
                    sunlittTimeControls
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                }
                
                // Solar Info Panel (Azimuth/Altitude)
                if viewModel.showingSolarInfo && viewModel.viewMode == .ar {
                    if let position = viewModel.currentPosition {
                        sunlittSolarInfoPanel(position: position)
                            .padding(.horizontal, 20)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else if viewModel.locationError != nil {
                        locationErrorPanel
                            .padding(.horizontal, 20)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        locationLoadingPanel
                            .padding(.horizontal, 20)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                
                // Timeline Control
                if viewModel.showingTimeline {
                    timelineControl
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                
                // Bottom Controls with Location (Sunlitt-style)
                bottomControlsWithLocation
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
            }
            
            // Camera Placement Indicator
            if viewModel.isPlacingCamera && viewModel.viewMode == .ar {
                cameraPlacementIndicator
            }
        }
        .statusBar(hidden: false)
        .sheet(isPresented: $showingCameraList) {
            cameraListSheet
        }
        .sheet(isPresented: $showingCameraEditor) {
            if let camera = viewModel.selectedCamera {
                cameraEditorSheet(camera: camera)
            }
        }
        .alert("Location Access Required", isPresented: Binding(
            get: { viewModel.locationError != nil },
            set: { if !$0 { viewModel.locationError = nil } }
        )) {
            if let error = viewModel.locationError {
                if error == .denied {
                    Button("Settings") {
                        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(settingsUrl)
                        }
                        viewModel.locationError = nil
                    }
                    Button("Cancel", role: .cancel) {
                        viewModel.locationError = nil
                    }
                } else {
                    Button("OK") {
                        viewModel.locationError = nil
                    }
                }
            }
        } message: {
            if let error = viewModel.locationError {
                Text(error.localizedDescription)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: viewModel.showingTimeline)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: viewModel.showingSolarInfo)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: viewModel.isPlacingCamera)
    }
    
    // MARK: - Top Bar
    private var topBar: some View {
        HStack {
            // Back Button
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3)
                    .foregroundColor(.primary)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            
            // Logo
            Text("PicTour")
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
            
            // Tracking Status
            HStack(spacing: 6) {
                Circle()
                    .fill(viewModel.isARSessionRunning ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                    .animation(.easeInOut(duration: 1).repeatForever(autoreverses: true), value: viewModel.isARSessionRunning)
                
                Text(viewModel.trackingState)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
        }
    }
    
    // MARK: - Location Status Panels
    private var locationErrorPanel: some View {
        VStack(spacing: 12) {
            Image(systemName: "location.slash.fill")
                .font(.title)
                .foregroundColor(.orange)
            
            Text("Location Unavailable")
                .font(.headline)
            
            Text("Enable location services to see sun position")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            if viewModel.locationError == .denied {
                Button("Open Settings") {
                    if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsUrl)
                    }
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
    }
    
    private var locationLoadingPanel: some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(1.2)
            
            Text("Getting Location...")
                .font(.headline)
            
            Text("Please wait while we determine your location")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
    }
    
    // MARK: - Sunlitt-style Time Controls
    private var sunlittTimeControls: some View {
        HStack {
            Spacer()
            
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
            }
        }
    }
    
    // MARK: - Circular Time Selector (Sunlitt-style)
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
                
                // Inner solid arc (sun path)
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
        // Sunlitt shows sun path from sunrise to sunset
        let minutesInDay = 24 * 60
        let angle = (Double(totalMinutes) / Double(minutesInDay)) * 360 - 90 // Start at top
        return angle
    }
    
    // MARK: - Sunlitt-style Solar Info Panel
    private func sunlittSolarInfoPanel(position: SolarPosition) -> some View {
        HStack(spacing: 12) {
            // Azimuth PRO
            Button {
                // Toggle azimuth display
            } label: {
                VStack(spacing: 4) {
                    Text("Azimuth")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text("PRO")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(String(format: "%.0f°", position.azimuth))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.primary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            
            // Altitude PRO
            Button {
                // Toggle altitude display
            } label: {
                VStack(spacing: 4) {
                    Text("Altitude")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text("PRO")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(String(format: "%.0f°", position.altitude))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.primary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
    }
    
    // MARK: - Solar Info Panel
    private func solarInfoPanel(position: SolarPosition) -> some View {
        VStack(spacing: 14) {
            // Current Sun Position
            HStack(spacing: 0) {
                sunMetric(
                    title: "Azimuth",
                    value: String(format: "%.1f°", position.azimuth),
                    subtitle: position.compassDirection,
                    icon: "location.north.fill"
                )
                
                Divider()
                    .frame(height: 50)
                
                sunMetric(
                    title: "Altitude",
                    value: String(format: "%.1f°", position.altitude),
                    subtitle: position.altitude > 0 ? "Above" : "Below",
                    icon: "arrow.up.circle.fill"
                )
                
                Divider()
                    .frame(height: 50)
                
                sunMetric(
                    title: "Time",
                    value: position.timeString,
                    subtitle: viewModel.selectedDate != viewModel.currentDate ? "Simulated" : "Live",
                    icon: "clock.fill"
                )
            }
            .padding()
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
            
            // Solar Events
            if let events = viewModel.solarEvents {
                solarEventsRow(events: events)
            }
        }
    }
    
    private func sunMetric(title: String, value: String, subtitle: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.orange, Color.yellow],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .orange.opacity(0.3), radius: 4)
            
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            
            Text(subtitle)
                .font(.caption2)
                .foregroundColor(.secondary)
                .opacity(0.7)
        }
        .frame(maxWidth: .infinity)
    }
    
    private func solarEventsRow(events: SolarEvents) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                if let sunrise = events.sunrise {
                    eventChip(title: "Sunrise", time: sunrise, color: .orange, icon: "sunrise.fill")
                }
                
                if let golden = events.goldenHourMorning {
                    eventChip(title: "Golden AM", time: golden.start, color: .yellow, icon: "sun.max.fill")
                }
                
                if let noon = events.solarNoon {
                    eventChip(title: "Solar Noon", time: noon, color: .yellow, icon: "sun.max.circle.fill")
                }
                
                if let golden = events.goldenHourEvening {
                    eventChip(title: "Golden PM", time: golden.start, color: .orange, icon: "sun.haze.fill")
                }
                
                if let blue = events.blueHourEvening {
                    eventChip(title: "Blue Hour", time: blue.start, color: .blue, icon: "moon.stars.fill")
                }
                
                if let sunset = events.sunset {
                    eventChip(title: "Sunset", time: sunset, color: .red, icon: "sunset.fill")
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 80)
    }
    
    private func eventChip(title: String, time: Date, color: Color, icon: String) -> some View {
        Button {
            viewModel.jumpToTime(time)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                    .shadow(color: color.opacity(0.5), radius: 4)
                
                Text(title)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text(time, style: .time)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(color.opacity(0.15))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(color.opacity(0.4), lineWidth: 1.5)
            )
            .shadow(color: color.opacity(0.2), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Timeline Control
    private var timelineControl: some View {
        VStack(spacing: 16) {
            // Date Navigation
            HStack {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        viewModel.selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: viewModel.selectedDate) ?? viewModel.selectedDate
                    }
                } label: {
                    Image(systemName: "chevron.left.circle.fill")
                        .font(.title)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.blue, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 50, height: 50)
                        .background(.ultraThinMaterial, in: Circle())
                }
                
                Spacer()
                
                VStack(spacing: 4) {
                    Text(viewModel.selectedDate, style: .date)
                        .font(.headline)
                    
                    Text(viewModel.selectedDate, style: .time)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        viewModel.selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: viewModel.selectedDate) ?? viewModel.selectedDate
                    }
                } label: {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.title)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.blue, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 50, height: 50)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .padding(.horizontal)
            
            // Time Slider
            TimelineSlider(selectedDate: $viewModel.selectedDate)
                .padding(.horizontal)
            
            // Quick Time Controls
            HStack(spacing: 10) {
                quickTimeButton(title: "Now", icon: "clock.arrow.circlepath", highlighted: true) {
                    viewModel.resetToCurrentTime()
                }
                
                if let sunrise = viewModel.solarEvents?.sunrise {
                    quickTimeButton(title: "Sunrise", icon: "sunrise.fill") {
                        viewModel.jumpToTime(sunrise)
                    }
                }
                
                if let noon = viewModel.solarEvents?.solarNoon {
                    quickTimeButton(title: "Noon", icon: "sun.max.fill") {
                        viewModel.jumpToTime(noon)
                    }
                }
                
                if let sunset = viewModel.solarEvents?.sunset {
                    quickTimeButton(title: "Sunset", icon: "sunset.fill") {
                        viewModel.jumpToTime(sunset)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.vertical, 16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 20, y: 10)
    }
    
    private func quickTimeButton(title: String, icon: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
            Group {
                if highlighted {
                    Image(systemName: icon)
                        .font(.body)
                        .foregroundStyle(
                            LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                } else {
                    Image(systemName: icon)
                        .font(.body)
                        .foregroundColor(.primary)
                }
            }
                
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .foregroundColor(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                highlighted ?
                Color.blue.opacity(0.15) :
                Color.primary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(highlighted ? Color.blue.opacity(0.5) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Bottom Controls with Location (Sunlitt-style)
    private var bottomControlsWithLocation: some View {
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
                // View Mode Toggle (AR/Monolitt/Map)
                Menu {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            viewModel.viewMode = .ar
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Label("AR View", systemImage: "camera.viewfinder")
                        if viewModel.viewMode == .ar {
                            Image(systemName: "checkmark")
                        }
                    }
                    
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            viewModel.viewMode = .monolitt
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Label("Monolitt", systemImage: "cube.fill")
                        if viewModel.viewMode == .monolitt {
                            Image(systemName: "checkmark")
                        }
                    }
                    
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            viewModel.viewMode = .map
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Label("Map View", systemImage: "map.fill")
                        if viewModel.viewMode == .map {
                            Image(systemName: "checkmark")
                        }
                    }
                } label: {
                    Group {
                        switch viewModel.viewMode {
                        case .ar:
                            Image(systemName: "camera.viewfinder")
                        case .monolitt:
                            Image(systemName: "cube.fill")
                        case .map:
                            Image(systemName: "map.fill")
                        }
                    }
                    .font(.title2)
                    .foregroundColor(.primary)
                    .frame(width: 50, height: 50)
                    .background(.ultraThinMaterial, in: Circle())
                }
                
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
                
                // Set button
                if let sunset = viewModel.solarEvents?.sunset {
                    Button {
                        viewModel.jumpToTime(sunset)
                    } label: {
                        Text("Set")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                
                Spacer()
                
                // Timeline Toggle
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        viewModel.showingTimeline.toggle()
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: viewModel.showingTimeline ? "timeline.selection" : "slider.horizontal.3")
                        .font(.title2)
                        .foregroundColor(viewModel.showingTimeline ? .blue : .primary)
                        .frame(width: 50, height: 50)
                        .background(.ultraThinMaterial, in: Circle())
                }
                
                // Sun Path Toggle
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        viewModel.showingSunPath.toggle()
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: viewModel.showingSunPath ? "sun.max.fill" : "sun.max")
                        .font(.title2)
                        .foregroundColor(viewModel.showingSunPath ? .orange : .primary)
                        .frame(width: 50, height: 50)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
        }
    }
    
    // MARK: - Bottom Controls
    private var bottomControls: some View {
        HStack(spacing: 16) {
            // Timeline Toggle
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    viewModel.showingTimeline.toggle()
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: viewModel.showingTimeline ? "timeline.selection" : "slider.horizontal.3")
                    .font(.title2)
                    .foregroundColor(viewModel.showingTimeline ? .blue : .primary)
                    .frame(width: 60, height: 60)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(
                        Circle()
                            .stroke(viewModel.showingTimeline ? Color.blue : Color.clear, lineWidth: 2.5)
                    )
                    .shadow(color: viewModel.showingTimeline ? .blue.opacity(0.3) : .clear, radius: 8)
            }
            
            // Camera Placement Toggle
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    viewModel.isPlacingCamera.toggle()
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } label: {
                ZStack {
                    Image(systemName: "camera.fill")
                        .font(.title2)
                        .foregroundColor(viewModel.isPlacingCamera ? .white : .primary)
                        .frame(width: 60, height: 60)
                        .background(
                            viewModel.isPlacingCamera ?
                                AnyShapeStyle(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)) :
                            AnyShapeStyle(.ultraThinMaterial),
                            in: Circle()
                        )
                        .overlay(
                            Circle()
                                .stroke(viewModel.isPlacingCamera ? Color.white.opacity(0.5) : Color.clear, lineWidth: 2)
                        )
                        .shadow(color: viewModel.isPlacingCamera ? .blue.opacity(0.4) : .clear, radius: 12)
                    
                    if !self.viewModel.placedCameras.isEmpty && !self.viewModel.isPlacingCamera {
                        Text("\(self.viewModel.placedCameras.count)")
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .frame(width: 22, height: 22)
                            .background(Color.blue, in: Circle())
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .offset(x: 18, y: -18)
                    }
                }
            }
            
            // Camera List
            Button {
                showingCameraList = true
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title2)
                    .foregroundColor(.primary)
                    .frame(width: 60, height: 60)
                    .background(.ultraThinMaterial, in: Circle())
            }
            
            Spacer()
            
            // Sun Path Toggle
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    viewModel.showingSunPath.toggle()
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: viewModel.showingSunPath ? "sun.max.trianglebadge.exclamationmark.fill" : "sun.max.trianglebadge.exclamationmark")
                    .font(.title2)
                    .foregroundColor(viewModel.showingSunPath ? .orange : .primary)
                    .frame(width: 60, height: 60)
                    .background(.ultraThinMaterial, in: Circle())
                    .shadow(color: viewModel.showingSunPath ? .orange.opacity(0.3) : .clear, radius: 8)
            }
            
            // Info Toggle
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    viewModel.showingSolarInfo.toggle()
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: viewModel.showingSolarInfo ? "info.circle.fill" : "info.circle")
                    .font(.title2)
                    .foregroundColor(viewModel.showingSolarInfo ? .blue : .primary)
                    .frame(width: 60, height: 60)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
    }
    
    // MARK: - Camera Placement Indicator
    private var cameraPlacementIndicator: some View {
        VStack {
            Text("Tap to Place Camera")
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .shadow(color: .blue.opacity(0.3), radius: 10)
            
            Image(systemName: "plus.viewfinder")
                .font(.system(size: 60))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.blue, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .blue.opacity(0.5), radius: 15)
        }
    }
    
    // MARK: - Camera List Sheet
    private var cameraListSheet: some View {
        NavigationStack {
            Group {
                if viewModel.placedCameras.isEmpty {
                    ContentUnavailableView {
                        Label("No Cameras Placed", systemImage: "camera.metering.none")
                    } description: {
                        Text("Tap the camera button and place cameras in your AR view to mark shooting positions")
                    }
                } else {
                    List {
                        ForEach(viewModel.placedCameras) { camera in
                            cameraRow(camera: camera)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        withAnimation {
                                            viewModel.removeCamera(camera)
                                        }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button {
                                        viewModel.selectedCamera = camera
                                        showingCameraEditor = true
                                    } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                    .tint(.blue)
                                }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Camera Positions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        showingCameraList = false
                    }
                    .fontWeight(.semibold)
                }
                
                if !viewModel.placedCameras.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(role: .destructive) {
                            viewModel.clearAllCameras()
                            showingCameraList = false
                        } label: {
                            Text("Clear All")
                                .foregroundColor(.red)
                        }
                    }
                }
            }
        }
    }
    
    private func cameraRow(camera: VirtualCamera) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "camera.fill")
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .font(.title3)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(camera.name)
                        .font(.headline)
                    
                    Text(camera.timestamp, style: .relative)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button {
                    viewModel.selectedCamera = camera
                    showingCameraEditor = true
                } label: {
                    Image(systemName: "info.circle")
                        .foregroundColor(.blue)
                }
            }
            
            if !camera.notes.isEmpty {
                Text(camera.notes)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.top, 4)
            }
            
            if let sunPos = camera.sunPosition {
                HStack(spacing: 16) {
                    Label(String(format: "%.0f°", sunPos.azimuth), systemImage: "location.north.fill")
                    Label(String(format: "%.0f°", sunPos.altitude), systemImage: "arrow.up.circle.fill")
                    Text(sunPos.date, style: .time)
                }
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 8)
    }
    
    // MARK: - Camera Editor Sheet
    private func cameraEditorSheet(camera: VirtualCamera) -> some View {
        NavigationStack {
            Form {
                Section("Camera Details") {
                    TextField("Name", text: .init(
                        get: { camera.name },
                        set: { newName in
                            viewModel.updateCameraName(camera, name: newName)
                        }
                    ))
                    
                    TextField("Notes", text: .init(
                        get: { camera.notes },
                        set: { newNotes in
                            viewModel.updateCameraNotes(camera, notes: newNotes)
                        }
                    ), axis: .vertical)
                    .lineLimit(3...6)
                }
                
                Section("Position") {
                    LabeledContent("X", value: String(format: "%.3f m", camera.position.x))
                    LabeledContent("Y", value: String(format: "%.3f m", camera.position.y))
                    LabeledContent("Z", value: String(format: "%.3f m", camera.position.z))
                }
                
                if let sunPos = camera.sunPosition {
                    Section("Sun Position") {
                        LabeledContent("Azimuth", value: String(format: "%.1f°", sunPos.azimuth))
                        LabeledContent("Altitude", value: String(format: "%.1f°", sunPos.altitude))
                        LabeledContent("Time", value: sunPos.date, format: .dateTime)
                    }
                }
                
                Section {
                    Button(role: .destructive) {
                        viewModel.removeCamera(camera)
                        showingCameraEditor = false
                    } label: {
                        Label("Delete Camera", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Edit Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        showingCameraEditor = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Timeline Slider
struct TimelineSlider: View {
    @Binding var selectedDate: Date
    
    private let hoursInDay: Double = 24
    
    var body: some View {
        VStack(spacing: 8) {
            Slider(value: Binding(
                get: {
                    let calendar = Calendar.current
                    let components = calendar.dateComponents([.hour, .minute], from: selectedDate)
                    let hours = Double(components.hour ?? 0)
                    let minutes = Double(components.minute ?? 0)
                    return (hours + minutes / 60) / hoursInDay
                },
                set: { newValue in
                    let calendar = Calendar.current
                    let hours = Int(newValue * hoursInDay)
                    let minutes = Int((newValue * hoursInDay - Double(hours)) * 60)
                    
                    var components = calendar.dateComponents([.year, .month, .day], from: selectedDate)
                    components.hour = hours
                    components.minute = minutes
                    
                    if let newDate = calendar.date(from: components) {
                        selectedDate = newDate
                    }
                }
            ))
            .tint(
                LinearGradient(
                    colors: [.indigo, .blue, .cyan, .yellow, .orange, .red, .purple, .indigo],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            
            HStack {
                Text("00:00")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("06:00")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("12:00")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("18:00")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("23:59")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - AR View Container
struct ARViewContainer: UIViewRepresentable {
    @ObservedObject var viewModel: SunARViewModel
    
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        
        // High-quality AR configuration optimized for iOS 17+
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        
        // Use automatic environment texturing for better realism
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            configuration.sceneReconstruction = .mesh
        }
        
        // Enable environment texturing for realistic lighting
        configuration.environmentTexturing = .automatic
        
        // Enable depth for better occlusion
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            configuration.frameSemantics.insert(.sceneDepth)
        }
        
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics.insert(.smoothedSceneDepth)
        }
        
        // Enable people occlusion if available (iOS 15+)
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            configuration.frameSemantics.insert(.personSegmentationWithDepth)
        }
        
        // Run session
        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        arView.session.delegate = context.coordinator
        
        // Rendering optimizations for performance
        arView.renderOptions = [.disableDepthOfField, .disableMotionBlur]
        arView.environment.sceneUnderstanding.options = [.occlusion, .physics, .collision]
        
        // Add tap gesture
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        arView.addGestureRecognizer(tapGesture)
        
        context.coordinator.arView = arView
        context.coordinator.setupScene()
        
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.updateSunPosition()
        context.coordinator.updateCameras()
        context.coordinator.updateSunPath()
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }
    
    // MARK: - Coordinator
    class Coordinator: NSObject, ARSessionDelegate {
        var viewModel: SunARViewModel
        weak var arView: ARView?
        
        private var sunAnchor: AnchorEntity?
        private var sunEntity: ModelEntity?
        private var sunGlowEntity: ModelEntity?
        private var sunPathEntities: [ModelEntity] = []
        private var sunPathLineEntity: ModelEntity?
        private var sunPathAnchor: AnchorEntity?
        private var cameraAnchors: [UUID: AnchorEntity] = [:]
        private var lastUpdateTime: Date = Date()
        private var sunPathUpdateTask: Task<Void, Never>?
        private var timeMarkerEntities: [ModelEntity] = []
        
        private let sunDistance: Float = 100.0
        private let sunRadius: Float = 3.0
        private let updateThreshold: TimeInterval = 0.016 // ~60 FPS
        private let pathLineRadius: Float = 0.15
        
        init(viewModel: SunARViewModel) {
            self.viewModel = viewModel
            super.init()
        }
        
        deinit {
            sunPathUpdateTask?.cancel()
        }
        
        // MARK: - Scene Setup
        func setupScene() {
            guard let arView = arView else { return }
            
            // Create sun anchor at world origin
            sunAnchor = AnchorEntity(world: .zero)
            arView.scene.addAnchor(sunAnchor!)
            
            // Create realistic sun sphere with emission
            let sunMesh = MeshResource.generateSphere(radius: sunRadius)
            var sunMaterial = UnlitMaterial()
            sunMaterial.color = .init(tint: .white)
            
            sunEntity = ModelEntity(mesh: sunMesh, materials: [sunMaterial])
            sunAnchor?.addChild(sunEntity!)
            
            // Add atmospheric glow
            let glowMesh = MeshResource.generateSphere(radius: sunRadius * 2.5)
            var glowMaterial = UnlitMaterial()
            glowMaterial.color = .init(tint: UIColor(red: 1.0, green: 0.95, blue: 0.8, alpha: 0.4))
            glowMaterial.blending = .transparent(opacity: .init(floatLiteral: 0.4))
            
            sunGlowEntity = ModelEntity(mesh: glowMesh, materials: [glowMaterial])
            sunEntity?.addChild(sunGlowEntity!)
            
            // Add subtle pulse animation to glow
            animateSunGlow()
            
            // Create sun path anchor
            sunPathAnchor = AnchorEntity(world: .zero)
            arView.scene.addAnchor(sunPathAnchor!)
        }
        
        // MARK: - Sun Position Update
        func updateSunPosition() {
            guard Date().timeIntervalSince(lastUpdateTime) > updateThreshold,
                  let position = viewModel.currentPosition,
                  let arView = arView,
                  let frame = arView.session.currentFrame else { return }
            
            lastUpdateTime = Date()
            
            let camera = frame.camera
            let cameraTransform = camera.transform
            let cameraPosition = SIMD3<Float>(
                cameraTransform.columns.3.x,
                cameraTransform.columns.3.y,
                cameraTransform.columns.3.z
            )
            
            // Convert solar coordinates to 3D position
            let azimuthRad = Float(position.azimuth * .pi / 180)
            let altitudeRad = Float(position.altitude * .pi / 180)
            
            // Calculate sun position in world space
            let x = cos(altitudeRad) * sin(azimuthRad) * sunDistance
            let y = sin(altitudeRad) * sunDistance
            let z = -cos(altitudeRad) * cos(azimuthRad) * sunDistance
            
            let sunPosition = cameraPosition + SIMD3<Float>(x, y, z)
            
            // Smooth transition
            if let currentPos = sunEntity?.position {
                let smoothingFactor: Float = 0.1
                let interpolatedPos = currentPos + (sunPosition - currentPos) * smoothingFactor
                sunEntity?.position = interpolatedPos
            } else {
                sunEntity?.position = sunPosition
            }
            
            // Update sun appearance based on altitude
            updateSunAppearance(altitude: position.altitude)
        }
        
        private func updateSunAppearance(altitude: Double) {
            guard let sunEntity = sunEntity,
                  let glowEntity = sunGlowEntity else { return }
            
            let color: UIColor
            let glowColor: UIColor
            let intensity: Float
            
            if altitude > 20 {
                // High sun - bright white/yellow
                color = UIColor(red: 1.0, green: 1.0, blue: 0.98, alpha: 1.0)
                glowColor = UIColor(red: 1.0, green: 0.95, blue: 0.85, alpha: 0.5)
                intensity = 1.0
            } else if altitude > 10 {
                // Mid-high sun
                let factor = Float((altitude - 10) / 10)
                color = UIColor(red: 1.0, green: 0.95 + CGFloat(factor) * 0.05, blue: 0.85 + CGFloat(factor) * 0.13, alpha: 1.0)
                glowColor = UIColor(red: 1.0, green: 0.92, blue: 0.8, alpha: CGFloat(0.4 + factor * 0.1))
                intensity = 0.9 + factor * 0.1
            } else if altitude > 0 {
                // Low sun - golden hour
                let factor = Float(altitude / 10)
                color = UIColor(
                    red: 1.0,
                    green: 0.75 + CGFloat(factor) * 0.2,
                    blue: 0.4 + CGFloat(factor) * 0.45,
                    alpha: 1.0
                )
                glowColor = UIColor(red: 1.0, green: 0.7 + CGFloat(factor) * 0.2, blue: 0.4 + CGFloat(factor) * 0.4, alpha: CGFloat(0.4 + factor * 0.05))
                intensity = 0.7 + factor * 0.2
            } else if altitude > -6 {
                // Twilight - orange to deep blue
                let factor = Float((altitude + 6) / 6)
                color = UIColor(
                    red: 0.9 + CGFloat(factor) * 0.1,
                    green: 0.4 + CGFloat(factor) * 0.35,
                    blue: 0.5,
                    alpha: CGFloat(0.5 + factor * 0.5)
                )
                glowColor = UIColor(red: 0.85, green: 0.5 + CGFloat(factor) * 0.2, blue: 0.6, alpha: CGFloat(0.2 + factor * 0.2))
                intensity = 0.3 + factor * 0.4
            } else if altitude > -12 {
                // Civil twilight
                let factor = Float((altitude + 12) / 6)
                color = UIColor(red: 0.6, green: 0.4, blue: 0.7, alpha: CGFloat(0.3 + factor * 0.2))
                glowColor = UIColor(red: 0.5, green: 0.4, blue: 0.6, alpha: CGFloat(0.1 + factor * 0.1))
                intensity = 0.2 + factor * 0.1
            } else {
                // Night - very dim
                color = UIColor(red: 0.3, green: 0.3, blue: 0.5, alpha: 0.2)
                glowColor = UIColor(red: 0.3, green: 0.3, blue: 0.5, alpha: 0.05)
                intensity = 0.1
            }
            
            // Update materials with smooth transitions
            if var material = sunEntity.model?.materials.first as? UnlitMaterial {
                material.color = .init(tint: color)
                sunEntity.model?.materials = [material]
            }
            
            if var glowMaterial = glowEntity.model?.materials.first as? UnlitMaterial {
                glowMaterial.color = .init(tint: glowColor)
                glowMaterial.blending = .transparent(opacity: .init(floatLiteral: Float(intensity * 0.4)))
                glowEntity.model?.materials = [glowMaterial]
            }
        }
        
        private func animateSunGlow() {
            guard let glowEntity = sunGlowEntity else { return }
            
            // Subtle pulsing animation
            let transform = glowEntity.transform
            
            glowEntity.move(
                to: Transform(scale: [1.2, 1.2, 1.2], rotation: transform.rotation, translation: transform.translation),
                relativeTo: glowEntity.parent,
                duration: 2.0,
                timingFunction: .easeInOut
            )
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.reverseSunGlowAnimation()
            }
        }
        
        private func reverseSunGlowAnimation() {
            guard let glowEntity = sunGlowEntity else { return }
            
            let transform = glowEntity.transform
            
            glowEntity.move(
                to: Transform(scale: [1.0, 1.0, 1.0], rotation: transform.rotation, translation: transform.translation),
                relativeTo: glowEntity.parent,
                duration: 2.0,
                timingFunction: .easeInOut
            )
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.animateSunGlow()
            }
        }
        
        // MARK: - Sun Path Visualization
        func updateSunPath() {
            // Cancel previous update task
            sunPathUpdateTask?.cancel()
            
            guard viewModel.showingSunPath,
                  !viewModel.sunPath.isEmpty,
                  let arView = arView,
                  let frame = arView.session.currentFrame else {
                // Remove all path entities
                sunPathLineEntity?.removeFromParent()
                sunPathLineEntity = nil
                sunPathEntities.forEach { $0.removeFromParent() }
                sunPathEntities.removeAll()
                timeMarkerEntities.forEach { $0.removeFromParent() }
                timeMarkerEntities.removeAll()
                return
            }
            
            // Clear existing path entities
            sunPathLineEntity?.removeFromParent()
            sunPathLineEntity = nil
            sunPathEntities.forEach { $0.removeFromParent() }
            sunPathEntities.removeAll()
            timeMarkerEntities.forEach { $0.removeFromParent() }
            timeMarkerEntities.removeAll()
            
            let camera = frame.camera
            let cameraPosition = SIMD3<Float>(
                camera.transform.columns.3.x,
                camera.transform.columns.3.y,
                camera.transform.columns.3.z
            )
            
            // Generate path points
            var pathPoints: [SIMD3<Float>] = []
            let pathDistance = sunDistance * 0.85
            
            for position in viewModel.sunPath {
                let azimuthRad = Float(position.azimuth * .pi / 180)
                let altitudeRad = Float(position.altitude * .pi / 180)
                
                let x = cos(altitudeRad) * sin(azimuthRad) * pathDistance
                let y = sin(altitudeRad) * pathDistance
                let z = -cos(altitudeRad) * cos(azimuthRad) * pathDistance
                
                pathPoints.append(cameraPosition + SIMD3<Float>(x, y, z))
            }
            
            // Create smooth sun path line (like Sunlitt)
            if pathPoints.count >= 2 {
                createSmoothSunPathLine(points: pathPoints, positions: viewModel.sunPath)
            }
        }
        
        private func createSmoothSunPathLine(points: [SIMD3<Float>], positions: [SolarPosition]) {
            guard points.count >= 2 else { return }
            
            // Create a smooth tube/line connecting all points
            // Use multiple segments to create a smooth curve
            var allSegments: [ModelEntity] = []
            
            for i in 0..<(points.count - 1) {
                let start = points[i]
                let end = points[i + 1]
                let direction = normalize(end - start)
                let distance = length(end - start)
                
                // Create a cylinder segment
                let cylinderMesh: MeshResource
                if #available(iOS 18.0, *) {
                    cylinderMesh = MeshResource.generateCylinder(
                        height: distance,
                        radius: pathLineRadius
                    )
                } else {
                    // Fallback for iOS < 18: use a thin box as cylinder approximation
                    cylinderMesh = MeshResource.generateBox(
                        size: [pathLineRadius * 2, distance, pathLineRadius * 2]
                    )
                }
                
                var material = UnlitMaterial()
                let progress = Float(i) / Float(max(points.count - 1, 1))
                
                // Color gradient: blue (dawn) -> yellow (noon) -> orange (dusk)
                let pathColor: UIColor
                if progress < 0.3 {
                    // Dawn - blue to yellow
                    let t = progress / 0.3
                    pathColor = UIColor(
                        red: CGFloat(0.3 + t * 0.7),
                        green: CGFloat(0.5 + t * 0.5),
                        blue: CGFloat(0.9 - t * 0.4),
                        alpha: 0.7
                    )
                } else if progress < 0.7 {
                    // Day - yellow
                    pathColor = UIColor(red: 1.0, green: 0.9, blue: 0.3, alpha: 0.7)
                } else {
                    // Dusk - yellow to orange
                    let t = (progress - 0.7) / 0.3
                    pathColor = UIColor(
                        red: CGFloat(1.0),
                        green: CGFloat(0.9 - t * 0.4),
                        blue: CGFloat(0.3 - t * 0.2),
                        alpha: 0.7
                    )
                }
                
                material.color = .init(tint: pathColor)
                material.blending = .transparent(opacity: 0.7)
                
                let segmentEntity = ModelEntity(mesh: cylinderMesh, materials: [material])
                
                // Position and orient the cylinder
                let midpoint = (start + end) / 2
                segmentEntity.position = midpoint
                
                // Calculate rotation to align with direction
                let up = SIMD3<Float>(0, 1, 0)
                let rotationAxis = cross(up, direction)
                let rotationAngle = acos(dot(up, direction))
                
                if length(rotationAxis) > 0.001 {
                    segmentEntity.orientation = simd_quatf(angle: rotationAngle, axis: normalize(rotationAxis))
                }
                
                sunPathAnchor?.addChild(segmentEntity)
                allSegments.append(segmentEntity)
            }
            
            sunPathEntities = allSegments
            
            // Add time markers at key points (every hour or at sunrise/sunset)
            addTimeMarkers(points: points, positions: positions)
        }
        
        private func addTimeMarkers(points: [SIMD3<Float>], positions: [SolarPosition]) {
            let calendar = Calendar.current
            var lastHour = -1
            
            for (index, position) in positions.enumerated() {
                guard index < points.count else { continue }
                
                let hour = calendar.component(.hour, from: position.date)
                let minute = calendar.component(.minute, from: position.date)
                
                // Add markers at sunrise, sunset, noon, and every 3 hours
                let shouldAddMarker: Bool
                if let sunrise = viewModel.solarEvents?.sunrise,
                   abs(position.date.timeIntervalSince(sunrise)) < 300 { // Within 5 minutes
                    shouldAddMarker = true
                } else if let sunset = viewModel.solarEvents?.sunset,
                          abs(position.date.timeIntervalSince(sunset)) < 300 {
                    shouldAddMarker = true
                } else if let noon = viewModel.solarEvents?.solarNoon,
                          abs(position.date.timeIntervalSince(noon)) < 300 {
                    shouldAddMarker = true
                } else if hour != lastHour && hour % 3 == 0 && minute < 30 {
                    shouldAddMarker = true
                } else {
                    shouldAddMarker = false
                }
                
                if shouldAddMarker {
                    let point = points[index]
                    
                    // Create marker sphere
                    let markerMesh = MeshResource.generateSphere(radius: 0.5)
                    var markerMaterial = UnlitMaterial()
                    markerMaterial.color = .init(tint: .white)
                    markerMaterial.blending = .transparent(opacity: 0.9)
                    
                    let markerEntity = ModelEntity(mesh: markerMesh, materials: [markerMaterial])
                    markerEntity.position = point
                    sunPathAnchor?.addChild(markerEntity)
                    timeMarkerEntities.append(markerEntity)
                    
                    lastHour = hour
                }
            }
        }
        
        // MARK: - Camera Management
        func updateCameras() {
            guard let arView = arView else { return }
            
            let currentCameraIDs = Set(viewModel.placedCameras.map { $0.id })
            
            // Remove deleted cameras
            for (id, anchor) in cameraAnchors {
                if !currentCameraIDs.contains(id) {
                    arView.scene.removeAnchor(anchor)
                    cameraAnchors.removeValue(forKey: id)
                }
            }
            
            // Add new cameras
            for camera in viewModel.placedCameras {
                if cameraAnchors[camera.id] == nil {
                    if #available(iOS 18.0, *) {
                        addCameraVisualization(camera: camera)
                    }
                }
            }
        }
        
        @available(iOS 18.0, *)
        private func addCameraVisualization(camera: VirtualCamera) {
            guard let arView = arView else { return }
            
            let anchor = AnchorEntity(world: camera.position.vector)
            
            // Camera body
            let bodyMesh = MeshResource.generateBox(size: [0.1, 0.06, 0.14], cornerRadius: 0.01)
            var bodyMaterial = SimpleMaterial(color: .black, isMetallic: true)
            bodyMaterial.roughness = .init(floatLiteral: 0.3)
            let bodyEntity = ModelEntity(mesh: bodyMesh, materials: [bodyMaterial])
            
            // Lens - iOS 18+ API (function is already @available(iOS 18.0, *))
            let lensMesh = MeshResource.generateCylinder(height: 0.05, radius: 0.03)
            var lensMaterial = SimpleMaterial(color: .darkGray, isMetallic: true)
            lensMaterial.roughness = .init(floatLiteral: 0.1)
            let lensEntity = ModelEntity(mesh: lensMesh, materials: [lensMaterial])
            lensEntity.position = [0, 0, 0.095]
            lensEntity.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            
            // Lens glass - iOS 18+ API (function is already @available(iOS 18.0, *))
            let glassMesh = MeshResource.generateCylinder(height: 0.01, radius: 0.025)
            var glassMaterial = SimpleMaterial(color: UIColor(white: 0.2, alpha: 0.3), isMetallic: false)
            glassMaterial.roughness = .init(floatLiteral: 0.05)
            let glassEntity = ModelEntity(mesh: glassMesh, materials: [glassMaterial])
            glassEntity.position = [0, 0, 0.025]
            lensEntity.addChild(glassEntity)
            
            bodyEntity.addChild(lensEntity)
            
            // Viewfinder
            let viewfinderMesh = MeshResource.generateBox(size: [0.03, 0.03, 0.02])
            let viewfinderMaterial = SimpleMaterial(color: .black, isMetallic: false)
            let viewfinderEntity = ModelEntity(mesh: viewfinderMesh, materials: [viewfinderMaterial])
            viewfinderEntity.position = [0, 0.045, -0.05]
            bodyEntity.addChild(viewfinderEntity)
            
            // Label background
            let labelBackgroundMesh = MeshResource.generatePlane(width: 0.15, depth: 0.04, cornerRadius: 0.008)
            let labelBackgroundMaterial = SimpleMaterial(color: UIColor(white: 0.1, alpha: 0.9), isMetallic: false)
            let labelBackgroundEntity = ModelEntity(mesh: labelBackgroundMesh, materials: [labelBackgroundMaterial])
            labelBackgroundEntity.position = [0, 0.08, 0]
            labelBackgroundEntity.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            bodyEntity.addChild(labelBackgroundEntity)
            
            // Label text
            let textMesh = MeshResource.generateText(
                camera.name,
                extrusionDepth: 0.002,
                font: .systemFont(ofSize: 0.022, weight: .semibold),
                containerFrame: .zero,
                alignment: .center,
                lineBreakMode: .byTruncatingTail
            )
            let textMaterial = SimpleMaterial(color: .white, isMetallic: false)
            let textEntity = ModelEntity(mesh: textMesh, materials: [textMaterial])
            textEntity.position = [-0.055, 0.081, -0.001]
            textEntity.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            bodyEntity.addChild(textEntity)
            
            // Selection highlight
            if viewModel.selectedCamera?.id == camera.id {
                let highlightMesh = MeshResource.generateBox(size: [0.12, 0.08, 0.16], cornerRadius: 0.015)
                let highlightMaterial = SimpleMaterial(color: UIColor.systemBlue.withAlphaComponent(0.3), isMetallic: false)
                let highlightEntity = ModelEntity(mesh: highlightMesh, materials: [highlightMaterial])
                bodyEntity.addChild(highlightEntity)
            }
            
            // Apply camera rotation
            bodyEntity.orientation = camera.rotation.quaternion
            
            // Add subtle hover animation
            animateCameraEntity(bodyEntity)
            
            anchor.addChild(bodyEntity)
            arView.scene.addAnchor(anchor)
            
            cameraAnchors[camera.id] = anchor
        }
        
        private func animateCameraEntity(_ entity: ModelEntity) {
            let transform = entity.transform
            let originalY = transform.translation.y
            var newTransform = transform
            newTransform.translation.y = originalY + 0.01
            
            entity.move(
                to: transform,
                relativeTo: entity.parent,
                duration: 1.5,
                timingFunction: .easeInOut
            )
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak entity] in
                guard let self = self, let entity = entity else { return }
                self.reverseCameraAnimation(entity, originalY: originalY)
            }
        }
        
        private func reverseCameraAnimation(_ entity: ModelEntity, originalY: Float) {
            let transform = entity.transform
            var newTransform = transform
            newTransform.translation.y = originalY
            
            entity.move(
                to: newTransform,
                relativeTo: entity.parent,
                duration: 1.5,
                timingFunction: .easeInOut
            )
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak entity] in
                guard let self = self, let entity = entity else { return }
                self.animateCameraEntity(entity)
            }
        }
        
        // MARK: - Tap Gesture
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard viewModel.isPlacingCamera,
                  let arView = arView else { return }
            
            let location = gesture.location(in: arView)
            
            // Raycast for surface with better error handling
            let results = arView.raycast(from: location, allowing: .estimatedPlane, alignment: .any)
            
            if let firstResult = results.first {
                let position = SIMD3<Float>(
                    firstResult.worldTransform.columns.3.x,
                    firstResult.worldTransform.columns.3.y,
                    firstResult.worldTransform.columns.3.z
                )
                
                // Get camera orientation
                guard let cameraTransform = arView.session.currentFrame?.camera.transform else {
                    return
                }
                let rotation = simd_quatf(cameraTransform)
                
                Task { @MainActor in
                    viewModel.addCamera(at: position, rotation: rotation)
                    viewModel.isPlacingCamera = false
                }
                
                // Haptic feedback for successful placement
                let impact = UIImpactFeedbackGenerator(style: .medium)
                impact.impactOccurred()
            } else {
                // Provide feedback when no surface found
                let notification = UINotificationFeedbackGenerator()
                notification.notificationOccurred(.warning)
            }
        }
        
        // MARK: - AR Session Delegate
        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            Task { @MainActor in
                viewModel.isARSessionRunning = true
                
                switch frame.camera.trackingState {
                case .normal:
                    viewModel.trackingState = "Tracking"
                case .limited(let reason):
                    switch reason {
                    case .initializing:
                        viewModel.trackingState = "Initializing..."
                    case .excessiveMotion:
                        viewModel.trackingState = "Move Slower"
                    case .insufficientFeatures:
                        viewModel.trackingState = "Point at Details"
                    case .relocalizing:
                        viewModel.trackingState = "Relocalizing..."
                    @unknown default:
                        viewModel.trackingState = "Limited Tracking"
                    }
                case .notAvailable:
                    viewModel.trackingState = "Unavailable"
                }
            }
        }
        
        func session(_ session: ARSession, didFailWithError error: Error) {
            Task { @MainActor in
                viewModel.trackingState = "Session Failed"
                viewModel.isARSessionRunning = false
            }
        }
        
        func sessionWasInterrupted(_ session: ARSession) {
            Task { @MainActor in
                viewModel.trackingState = "Interrupted"
                viewModel.isARSessionRunning = false
            }
        }
        
        func sessionInterruptionEnded(_ session: ARSession) {
            Task { @MainActor in
                viewModel.trackingState = "Resuming..."
            }
        }
    }
}


// MARK: - Monolitt View (3D Cube Visualization)
struct MonolittView: View {
    @ObservedObject var viewModel: SunARViewModel
    
    var body: some View {
        ZStack {
            // Background gradient (warm colors like Sunlitt)
            LinearGradient(
                colors: [
                    Color(red: 1.0, green: 0.85, blue: 0.6),
                    Color(red: 1.0, green: 0.75, blue: 0.5)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // 3D Scene
            MonolittRealityView(viewModel: viewModel)
                .edgesIgnoringSafeArea(.all)
            
            // Time display
            VStack {
                Spacer()
                
                if let position = viewModel.currentPosition {
                    Text(position.timeString)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 100)
                }
            }
        }
    }
}

struct MonolittRealityView: UIViewRepresentable {
    @ObservedObject var viewModel: SunARViewModel
    
    func makeUIView(context: Context) -> UIView {
        let containerView = UIView()
        containerView.backgroundColor = .clear
        
        // Create RealityKit view
        let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        arView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(arView)
        
        NSLayoutConstraint.activate([
            arView.topAnchor.constraint(equalTo: containerView.topAnchor),
            arView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            arView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            arView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        context.coordinator.arView = arView
        context.coordinator.setupScene()
        
        return containerView
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.updateScene()
    }
    
    func makeCoordinator() -> MonolittCoordinator {
        MonolittCoordinator(viewModel: viewModel)
    }
    
    class MonolittCoordinator {
        var viewModel: SunARViewModel
        weak var arView: ARView?
        private var cubeAnchor: AnchorEntity?
        private var sunPathEntities: [ModelEntity] = []
        private var sunEntity: ModelEntity?
        
        init(viewModel: SunARViewModel) {
            self.viewModel = viewModel
        }
        
        func setupScene() {
            guard let arView = arView else { return }
            
            // Create cube anchor
            cubeAnchor = AnchorEntity(world: .zero)
            
            // Create white cube
            let cubeSize: Float = 0.3
            let cubeMesh = MeshResource.generateBox(size: cubeSize, cornerRadius: 0.02)
            var cubeMaterial = SimpleMaterial(color: .white, isMetallic: false)
            cubeMaterial.roughness = .init(floatLiteral: 0.3)
            let cubeEntity = ModelEntity(mesh: cubeMesh, materials: [cubeMaterial])
            
            // Add shadow plane
            let shadowMesh = MeshResource.generatePlane(width: 1.0, depth: 1.0)
            var shadowMaterial = SimpleMaterial(color: .black, isMetallic: false)
            shadowMaterial.roughness = .init(floatLiteral: 1.0)
            shadowMaterial.color = .init(tint: UIColor.black.withAlphaComponent(0.3))
            let shadowEntity = ModelEntity(mesh: shadowMesh, materials: [shadowMaterial])
            shadowEntity.position = [0, -0.2, 0]
            shadowEntity.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            
            cubeEntity.addChild(shadowEntity)
            cubeAnchor?.addChild(cubeEntity)
            
            // Set up camera
            let camera = PerspectiveCamera()
            camera.position = [0, 0.3, 1.2]
            camera.look(at: [0, 0, 0], from: camera.position, relativeTo: nil)
            cubeAnchor?.addChild(camera)
            
            arView.scene.addAnchor(cubeAnchor!)
            
            updateScene()
        }
        
        func updateScene() {
            guard let anchor = cubeAnchor else { return }
            
            // Clear existing path
            sunPathEntities.forEach { $0.removeFromParent() }
            sunPathEntities.removeAll()
            sunEntity?.removeFromParent()
            sunEntity = nil
            
            // Create sun path arc
            createSunPathArc(anchor: anchor)
        }
        
        private func createSunPathArc(anchor: AnchorEntity) {
            guard !viewModel.sunPath.isEmpty else { return }
            
            // Create semi-circular arc for sun path
            let arcRadius: Float = 0.6
            
            var pathPoints: [SIMD3<Float>] = []
            
            for position in viewModel.sunPath {
                // Convert altitude to angle on arc (0° = bottom, 90° = top)
                let altitude = Float(position.altitude)
                let normalizedAltitude = max(-90, min(90, altitude))
                let angle = (normalizedAltitude + 90) * .pi / 180 // 0 to π
                
                // Create arc in XZ plane
                let x = sin(angle) * arcRadius
                let y = cos(angle) * arcRadius - arcRadius // Center at bottom
                let z: Float = 0
                
                pathPoints.append([x, y, z])
            }
            
            // Create path line
            if pathPoints.count >= 2 {
                for i in 0..<(pathPoints.count - 1) {
                    let start = pathPoints[i]
                    let end = pathPoints[i + 1]
                    let direction = normalize(end - start)
                    let distance = length(end - start)
                    
                    if distance > 0.001 {
                        let cylinderMesh: MeshResource
                        if #available(iOS 18.0, *) {
                            cylinderMesh = MeshResource.generateCylinder(
                                height: distance,
                                radius: 0.01
                            )
                        } else {
                            // Fallback for iOS < 18: use a thin box as cylinder approximation
                            cylinderMesh = MeshResource.generateBox(
                                size: [0.02, distance, 0.02]
                            )
                        }
                        
                        var material = SimpleMaterial(color: .white, isMetallic: false)
                        material.roughness = .init(floatLiteral: 0.5)
                        
                        let segmentEntity = ModelEntity(mesh: cylinderMesh, materials: [material])
                        
                        let midpoint = (start + end) / 2
                        segmentEntity.position = midpoint
                        
                        let up = SIMD3<Float>(0, 1, 0)
                        let rotationAxis = cross(up, direction)
                        let rotationAngle = acos(dot(up, direction))
                        
                        if length(rotationAxis) > 0.001 {
                            segmentEntity.orientation = simd_quatf(angle: rotationAngle, axis: normalize(rotationAxis))
                        }
                        
                        anchor.addChild(segmentEntity)
                        sunPathEntities.append(segmentEntity)
                    }
                }
            }
            
            // Add current sun position indicator
            if let currentPos = viewModel.currentPosition {
                let altitude = Float(currentPos.altitude)
                let normalizedAltitude = max(-90, min(90, altitude))
                let angle = (normalizedAltitude + 90) * .pi / 180
                
                let x = sin(angle) * arcRadius
                let y = cos(angle) * arcRadius - arcRadius
                let z: Float = 0
                
                let sunMesh = MeshResource.generateSphere(radius: 0.04)
                var sunMaterial = SimpleMaterial(color: .yellow, isMetallic: false)
                sunMaterial.roughness = .init(floatLiteral: 0.2)
                sunEntity = ModelEntity(mesh: sunMesh, materials: [sunMaterial])
                sunEntity?.position = [x, y, z]
                
                anchor.addChild(sunEntity!)
            }
        }
    }
}

// MARK: - Preview
#Preview {
    SunARView()
}
