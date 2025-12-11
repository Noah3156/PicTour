//
//  MainTabView.swift
//  PicTour
//
//  Main tab navigation for the app
//

import SwiftUI
import MapKit
import CoreLocation
import Combine
import UIKit
import WeatherKit
import FirebaseAuth

struct MainTabView: View {
    @State private var selectedTab: Tab = .explore
    @StateObject private var postsStore = UserPostsStore.shared
    var onSignIn: (() -> Void)? = nil
    
    enum Tab: String, CaseIterable {
        case explore = "Explore"
        case profile = "Profile"
        case create = "Create"
        case community = "Community"
        case discover = "Discover"
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Tab Content
            Group {
                switch selectedTab {
                case .explore:
                    PhotoMapViewWithUserPosts(postsStore: postsStore)
                case .profile:
                    ProfilePlaceholderView(postsStore: postsStore, onSignIn: onSignIn)
                case .create:
                    CreatePostView(postsStore: postsStore, onPostComplete: {
                        // Switch to explore tab after posting
                        withAnimation {
                            selectedTab = .explore
                        }
                    })
                case .community:
                    CommunityPlaceholderView(postsStore: postsStore, onSignIn: onSignIn)
                case .discover:
                    DiscoverComingSoonView()
                }
            }
            
            // Custom Tab Bar with BIG center plus button
            CustomTabBar(selectedTab: $selectedTab)
        }
    }
}

// MARK: - Custom Tab Bar with Prominent Plus Button

struct CustomTabBar: View {
    @Binding var selectedTab: MainTabView.Tab
    
    var body: some View {
        ZStack {
            // Tab bar background
            HStack(spacing: 0) {
                TabBarItem(
                    icon: "map.fill",
                    title: "Explore",
                    isSelected: selectedTab == .explore
                ) {
                    selectedTab = .explore
                }
                
                TabBarItem(
                    icon: "person.fill",
                    title: "Profile",
                    isSelected: selectedTab == .profile
                ) {
                    selectedTab = .profile
                }
                
                // Spacer for the center button
                Spacer()
                    .frame(width: 80)
                
                TabBarItem(
                    icon: "person.2.fill",
                    title: "Community",
                    isSelected: selectedTab == .community
                ) {
                    selectedTab = .community
                }
                
                TabBarItem(
                    icon: "book.fill",
                    title: "Learning",
                    isSelected: selectedTab == .discover
                ) {
                    selectedTab = .discover
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .background(
                Rectangle()
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: -5)
                    .ignoresSafeArea(edges: .bottom)
            )
            
            // BIG Center Plus Button - Floating above the tab bar
            Button(action: { selectedTab = .create }) {
                ZStack {
                    // Outer glow ring
                    Circle()
                        .fill(Color(hex: "2DD4BF").opacity(0.2))
                        .frame(width: 80, height: 80)
                    
                    // Main button
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "2DD4BF"), Color(hex: "06B6D4")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 68, height: 68)
                        .shadow(color: Color(hex: "2DD4BF").opacity(0.5), radius: 12, x: 0, y: 6)
                    
                    // Plus icon
                    Image(systemName: "plus")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .offset(y: -36)
            .scaleEffect(selectedTab == .create ? 1.1 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: selectedTab)
        }
    }
}

struct TabBarItem: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundColor(isSelected ? Color(hex: "2DD4BF") : .secondary)
                
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(isSelected ? Color(hex: "2DD4BF") : .secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Location Manager for User Location

class UserLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var userLocation: CLLocationCoordinate2D?
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        authorizationStatus = manager.authorizationStatus
    }
    
    func requestLocationAccess() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        case .denied, .restricted:
            // Could show an alert here to guide user to settings
            break
        @unknown default:
            break
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        userLocation = locations.last?.coordinate
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
}

// MARK: - Photo Map View With User Posts

struct PhotoMapViewWithUserPosts: View {
    @ObservedObject var postsStore: UserPostsStore
    @StateObject private var viewModel = PhotoMapViewModel()
    @StateObject private var locationManager = UserLocationManager()
    @State private var selectedLocation: PhotoLocation?
    @State private var selectedUserPost: UserPost?
    @State private var showingDetail = false
    @State private var showingUserPostDetail = false
    @State private var showingSearch = false
    @State private var showingFilter = false
    @State private var showingSunTracker = false
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var currentZoom: Double = 0.15
    
    // Filter states
    @State private var selectedDifficulties: Set<PhotoLocation.Difficulty> = []
    @State private var selectedBestTimes: Set<PhotoLocation.BestTime> = []
    @State private var selectedEntranceFees: Set<PhotoLocation.EntranceFee> = []
    
    private let zoomThreshold: Double = 0.08
    
    // Filtered locations
    private var filteredLocations: [PhotoLocation] {
        viewModel.locations.filter { location in
            let difficultyMatch = selectedDifficulties.isEmpty || selectedDifficulties.contains(location.difficulty)
            let timeMatch = selectedBestTimes.isEmpty || selectedBestTimes.contains(location.bestTime)
            let feeMatch = selectedEntranceFees.isEmpty || selectedEntranceFees.contains(location.entranceFee)
            return difficultyMatch && timeMatch && feeMatch
        }
    }
    
    private var hasActiveFilters: Bool {
        !selectedDifficulties.isEmpty || !selectedBestTimes.isEmpty || !selectedEntranceFees.isEmpty
    }
    
    private var locationIcon: String {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            return "location"
        case .authorizedWhenInUse, .authorizedAlways:
            return "location.fill"
        case .denied, .restricted:
            return "location.slash"
        @unknown default:
            return "location"
        }
    }
    
    private var locationButtonColor: Color {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            return .secondary
        case .authorizedWhenInUse, .authorizedAlways:
            return locationManager.userLocation != nil ? Color(hex: "2DD4BF") : .secondary
        case .denied, .restricted:
            return .red
        @unknown default:
            return .secondary
        }
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            // Map
            Map(position: $cameraPosition) {
                // User's current location (blue circle)
                UserAnnotation()
                
                // Existing photo locations (filtered)
                ForEach(filteredLocations) { location in
                    Annotation(location.name, coordinate: location.coordinate, anchor: .bottom) {
                        PhotoPinView(
                            location: location,
                            showPhoto: currentZoom < zoomThreshold,
                            isSelected: selectedLocation?.id == location.id
                        )
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3)) {
                                selectedLocation = location
                                selectedUserPost = nil
                                // Update camera position to center on selected location
                                cameraPosition = .region(
                                    MKCoordinateRegion(
                                        center: location.coordinate,
                                        span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                                    )
                                )
                                showingDetail = true
                            }
                        }
                    }
                }
                
                // User-posted locations
                ForEach(postsStore.posts) { post in
                    Annotation(post.locationName, coordinate: post.coordinate, anchor: .bottom) {
                        UserPostPinView(
                            post: post,
                            showPhoto: currentZoom < zoomThreshold,
                            isSelected: selectedUserPost?.id == post.id
                        )
                        .onTapGesture {
                            print("🗺 Tapped post: \(post.locationName) at \(post.coordinate.latitude), \(post.coordinate.longitude)")
                            withAnimation(.spring(response: 0.3)) {
                                selectedUserPost = post
                                selectedLocation = nil
                                // Update camera position to center on selected post
                                let newRegion = MKCoordinateRegion(
                                    center: post.coordinate,
                                    span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                                )
                                print("🗺 Moving camera to: \(newRegion.center.latitude), \(newRegion.center.longitude)")
                                cameraPosition = .region(newRegion)
                                showingUserPostDetail = true
                            }
                        }
                    }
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
                    // Posts count badge / Filter indicator
                    if hasActiveFilters {
                        HStack(spacing: 6) {
                            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                                .font(.system(size: 12))
                            Text("\(filteredLocations.count) of \(viewModel.locations.count)")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Color(hex: "F97316"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        .onTapGesture {
                            showingFilter = true
                        }
                    } else if !postsStore.posts.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.fill")
                                .font(.system(size: 12))
                            Text("\(postsStore.posts.count) post\(postsStore.posts.count == 1 ? "" : "s")")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Color(hex: "2DD4BF"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                    }
                    
                    Spacer()
                    
                    // Center on my location button
                    Button(action: {
                        // If not authorized yet, request access
                        if locationManager.authorizationStatus == .notDetermined {
                            locationManager.requestLocationAccess()
                        } else if let userLocation = locationManager.userLocation {
                            // If already authorized and we have a location, center on it
                            withAnimation {
                                cameraPosition = .region(
                                    MKCoordinateRegion(
                                        center: userLocation,
                                        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
                                    )
                                )
                            }
                        } else if locationManager.authorizationStatus == .authorizedWhenInUse || 
                                  locationManager.authorizationStatus == .authorizedAlways {
                            // Authorized but no location yet, request it
                            locationManager.requestLocationAccess()
                        }
                    }) {
                        Image(systemName: locationIcon)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(locationButtonColor)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    
                    // Search button
                    Button(action: { showingSearch = true }) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    
                    // Sun tracker button
                    Button(action: { showingSunTracker = true }) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(Color(red: 1.0, green: 0.55, blue: 0.0)) // Orange sun color
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    
                    // Filter button
                    Button(action: { showingFilter = true }) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(hasActiveFilters ? Color(hex: "F97316") : .primary)
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                            
                            if hasActiveFilters {
                                Circle()
                                    .fill(Color(hex: "F97316"))
                                    .frame(width: 12, height: 12)
                                    .offset(x: 2, y: -2)
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                
                Spacer()
            }
            
            // Location Callout for existing locations
            if let location = selectedLocation, !showingDetail {
                VStack {
                    Spacer()
                    LocationCalloutView(location: location) {
                        showingDetail = true
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 120)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            
            // User Post Callout
            if let post = selectedUserPost, !showingUserPostDetail {
                VStack {
                    Spacer()
                    UserPostCalloutView(post: post) {
                        showingUserPostDetail = true
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 120)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .sheet(isPresented: $showingDetail) {
            if let location = selectedLocation,
               let index = viewModel.locations.firstIndex(where: { $0.id == location.id }) {
                LocationDetailView(location: $viewModel.locations[index], weather: viewModel.sampleWeather, postsStore: postsStore)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingUserPostDetail) {
            if let post = selectedUserPost {
                UserPostDetailView(post: post)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingSearch) {
            MapSearchView(
                locations: viewModel.locations,
                userPosts: postsStore.posts,
                onSelectLocation: { location in
                    showingSearch = false
                    withAnimation {
                        cameraPosition = .region(
                            MKCoordinateRegion(
                                center: location.coordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                            )
                        )
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        selectedLocation = location
                        selectedUserPost = nil
                        showingDetail = true
                    }
                },
                onSelectUserPost: { post in
                    showingSearch = false
                    withAnimation {
                        cameraPosition = .region(
                            MKCoordinateRegion(
                                center: post.coordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                            )
                        )
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        selectedUserPost = post
                        selectedLocation = nil
                        showingUserPostDetail = true
                    }
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingFilter) {
            FilterView(
                selectedDifficulties: $selectedDifficulties,
                selectedBestTimes: $selectedBestTimes,
                selectedEntranceFees: $selectedEntranceFees,
                totalLocations: viewModel.locations.count,
                filteredCount: filteredLocations.count
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingSunTracker) {
            SunTrackerComingSoonView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Map Search View

struct MapSearchView: View {
    let locations: [PhotoLocation]
    let userPosts: [UserPost]
    let onSelectLocation: (PhotoLocation) -> Void
    let onSelectUserPost: (UserPost) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    
    private var filteredLocations: [PhotoLocation] {
        if searchText.isEmpty {
            return locations
        }
        return locations.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.subtitle.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    private var filteredUserPosts: [UserPost] {
        if searchText.isEmpty {
            return userPosts
        }
        return userPosts.filter {
            $0.locationName.localizedCaseInsensitiveContains(searchText) ||
            $0.caption.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Search Bar
                HStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        
                        TextField("Search locations...", text: $searchText)
                            .focused($isSearchFocused)
                        
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(12)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding()
                
                // Results
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // User Posts Section
                        if !filteredUserPosts.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Your Posts")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.secondary)
                                    .padding(.horizontal, 20)
                                    .padding(.top, 16)
                                
                                ForEach(filteredUserPosts) { post in
                                    MapSearchResultRow(
                                        title: post.locationName,
                                        subtitle: post.caption,
                                        uiImage: post.image,
                                        imageURL: post.imageURL,
                                        iconColor: Color(hex: "2DD4BF"),
                                        isUserPost: true
                                    )
                                    .onTapGesture {
                                        onSelectUserPost(post)
                                    }
                                }
                            }
                        }
                        
                        // Featured Locations Section
                        if !filteredLocations.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Featured Spots")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.secondary)
                                    .padding(.horizontal, 20)
                                    .padding(.top, 16)
                                
                                ForEach(filteredLocations) { location in
                                    MapSearchResultRow(
                                        title: location.name,
                                        subtitle: location.subtitle,
                                        assetName: location.photos.first?.imageName,
                                        iconColor: Color(hex: "F97316"),
                                        isUserPost: false
                                    )
                                    .onTapGesture {
                                        onSelectLocation(location)
                                    }
                                }
                            }
                        }
                        
                        // No results
                        if filteredLocations.isEmpty && filteredUserPosts.isEmpty && !searchText.isEmpty {
                            VStack(spacing: 16) {
                                Image(systemName: "mappin.slash")
                                    .font(.system(size: 48))
                                    .foregroundColor(.secondary)
                                
                                Text("No locations found")
                                    .font(.system(size: 17, weight: .semibold))
                                
                                Text("Try searching for something else")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.top, 60)
                        }
                    }
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            isSearchFocused = true
        }
    }
}

struct MapSearchResultRow: View {
    let title: String
    let subtitle: String
    var uiImage: UIImage? = nil
    var imageURL: String? = nil
    var assetName: String? = nil
    let iconColor: Color
    let isUserPost: Bool
    
    var body: some View {
        HStack(spacing: 14) {
            // Thumbnail
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 56, height: 56)
                
                if uiImage != nil || imageURL != nil {
                    AsyncImageView(image: uiImage, imageURL: imageURL)
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else if let assetName = assetName, !assetName.isEmpty {
                    Image(assetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(iconColor)
                }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    
                    if isUserPost {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(iconColor)
                    }
                }
                
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

// MARK: - Filter View

struct FilterView: View {
    @Binding var selectedDifficulties: Set<PhotoLocation.Difficulty>
    @Binding var selectedBestTimes: Set<PhotoLocation.BestTime>
    @Binding var selectedEntranceFees: Set<PhotoLocation.EntranceFee>
    let totalLocations: Int
    let filteredCount: Int
    
    @Environment(\.dismiss) private var dismiss
    
    private var hasActiveFilters: Bool {
        !selectedDifficulties.isEmpty || !selectedBestTimes.isEmpty || !selectedEntranceFees.isEmpty
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Results indicator
                    HStack {
                        Text("Showing \(filteredCount) of \(totalLocations) locations")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        if hasActiveFilters {
                            Button("Clear All") {
                                withAnimation {
                                    selectedDifficulties.removeAll()
                                    selectedBestTimes.removeAll()
                                    selectedEntranceFees.removeAll()
                                }
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color(hex: "F97316"))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    
                    // Difficulty Filter
                    FilterSection(title: "Difficulty", icon: "figure.hiking") {
                        FlowLayout(spacing: 10) {
                            ForEach(PhotoLocation.Difficulty.allCases, id: \.self) { difficulty in
                                FilterChip(
                                    title: difficulty.rawValue,
                                    isSelected: selectedDifficulties.contains(difficulty),
                                    color: difficultyColor(difficulty)
                                ) {
                                    withAnimation(.spring(response: 0.3)) {
                                        if selectedDifficulties.contains(difficulty) {
                                            selectedDifficulties.remove(difficulty)
                                        } else {
                                            selectedDifficulties.insert(difficulty)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Best Time Filter
                    FilterSection(title: "Best Time", icon: "sun.and.horizon") {
                        FlowLayout(spacing: 10) {
                            ForEach(PhotoLocation.BestTime.allCases, id: \.self) { time in
                                FilterChip(
                                    title: time.rawValue,
                                    isSelected: selectedBestTimes.contains(time),
                                    color: Color(hex: "F59E0B")
                                ) {
                                    withAnimation(.spring(response: 0.3)) {
                                        if selectedBestTimes.contains(time) {
                                            selectedBestTimes.remove(time)
                                        } else {
                                            selectedBestTimes.insert(time)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Entrance Fee Filter
                    FilterSection(title: "Entrance Fee", icon: "dollarsign.circle") {
                        FlowLayout(spacing: 10) {
                            ForEach(PhotoLocation.EntranceFee.allCases, id: \.self) { fee in
                                FilterChip(
                                    title: fee.rawValue,
                                    isSelected: selectedEntranceFees.contains(fee),
                                    color: Color(hex: "10B981")
                                ) {
                                    withAnimation(.spring(response: 0.3)) {
                                        if selectedEntranceFees.contains(fee) {
                                            selectedEntranceFees.remove(fee)
                                        } else {
                                            selectedEntranceFees.insert(fee)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    Spacer(minLength: 40)
                }
            }
            .navigationTitle("Filter Locations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
    
    private func difficultyColor(_ difficulty: PhotoLocation.Difficulty) -> Color {
        switch difficulty {
        case .easy: return Color(hex: "10B981")
        case .moderate: return Color(hex: "F59E0B")
        case .challenging: return Color(hex: "EF4444")
        }
    }
}

struct FilterSection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
            }
            
            content()
        }
        .padding(.horizontal, 20)
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .white : .primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    isSelected ? color : Color(.systemGray6)
                )
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? color : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// Flow Layout for filter chips
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                      y: bounds.minY + result.positions[index].y),
                         proposal: .unspecified)
        }
    }
    
    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxX: CGFloat = 0
        
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            
            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            maxX = max(maxX, currentX)
        }
        
        return (CGSize(width: maxX, height: currentY + lineHeight), positions)
    }
}

// MARK: - User Post Pin View

struct UserPostPinView: View {
    let post: UserPost
    let showPhoto: Bool
    let isSelected: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            if showPhoto {
                // Expanded pin with photo
                VStack(spacing: 0) {
                    ZStack {
                        // User post indicator ring
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(hex: "2DD4BF"))
                            .frame(width: 74, height: 74)
                        
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.white)
                            .frame(width: 70, height: 70)
                        
                        AsyncImageView(image: post.image, imageURL: post.imageURL)
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .shadow(color: Color(hex: "2DD4BF").opacity(0.3), radius: 8, x: 0, y: 4)
                    
                    // Pin stem
                    Triangle()
                        .fill(Color(hex: "2DD4BF"))
                        .frame(width: 16, height: 10)
                }
                .scaleEffect(isSelected ? 1.1 : 1.0)
                .animation(.spring(response: 0.3), value: isSelected)
            } else {
                // Simple pin marker with teal color for user posts
                ZStack {
                    Circle()
                        .fill(.white)
                        .frame(width: 32, height: 32)
                        .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
                    
                    Circle()
                        .fill(Color(hex: "2DD4BF"))
                        .frame(width: 24, height: 24)
                    
                    Image(systemName: "camera.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.white)
                }
                .scaleEffect(isSelected ? 1.2 : 1.0)
                .animation(.spring(response: 0.3), value: isSelected)
            }
        }
    }
}

// MARK: - User Post Callout View

struct UserPostCalloutView: View {
    let post: UserPost
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Photo thumbnail
                AsyncImageView(image: post.image, imageURL: post.imageURL)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 80, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: "2DD4BF"))
                        Text("User Photo")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color(hex: "2DD4BF"))
                    }
                    
                    Text(post.locationName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(post.caption.isEmpty ? "No caption" : post.caption)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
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

// MARK: - User Post Detail View

struct UserPostDetailView: View {
    let post: UserPost
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: PostDetailTab = .plan
    
    enum PostDetailTab: String, CaseIterable {
        case plan = "Plan"
        case tips = "Tips"
        case gear = "Gear"
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Tab Selector
                HStack(spacing: 32) {
                    ForEach(PostDetailTab.allCases, id: \.self) { tab in
                        Button(action: { 
                            withAnimation(.spring(response: 0.3)) {
                                selectedTab = tab
                            }
                        }) {
                            Text(tab.rawValue)
                                .font(.system(size: 16, weight: selectedTab == tab ? .semibold : .regular))
                                .foregroundColor(selectedTab == tab ? Color(hex: "2DD4BF") : .secondary)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                
                Divider()
                
                // Tab Content with Swipe Gesture
                TabView(selection: $selectedTab) {
                    PostPlanTabView(post: post)
                        .tag(PostDetailTab.plan)
                    
                    PostTipsTabView(post: post)
                        .tag(PostDetailTab.tips)
                    
                    PostGearTabView(post: post)
                        .tag(PostDetailTab.gear)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .navigationTitle("Photo Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Post Plan Tab

struct PostPlanTabView: View {
    let post: UserPost
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Photo
                AsyncImageView(image: post.image, imageURL: post.imageURL)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Location info
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(Color(hex: "F97316"))
                        
                        Text(post.locationName)
                            .font(.system(size: 18, weight: .semibold))
                    }
                    
                    // Coordinates
                    HStack(spacing: 8) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        Text("\(String(format: "%.4f", post.coordinate.latitude))°, \(String(format: "%.4f", post.coordinate.longitude))°")
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Caption
                if !post.caption.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Caption")
                            .font(.system(size: 17, weight: .semibold))
                        
                        Text(post.caption)
                            .font(.system(size: 15))
                            .foregroundColor(.secondary)
                            .lineSpacing(4)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                
                // Posted info
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    Text("Posted \(post.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                
                // Mini map
                Map {
                    Marker(post.locationName, coordinate: post.coordinate)
                        .tint(Color(hex: "2DD4BF"))
                }
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .disabled(true)
                
                Spacer(minLength: 40)
            }
            .padding(20)
        }
    }
}

// MARK: - Post Tips Tab

struct PostTipsTabView: View {
    let post: UserPost
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Photography Tips")
                    .font(.system(size: 20, weight: .bold))
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                
                // Empty state for now - can be extended later
                VStack(spacing: 12) {
                    Image(systemName: "lightbulb")
                        .font(.system(size: 32))
                        .foregroundColor(Color(hex: "2DD4BF").opacity(0.5))
                    
                    Text("No tips yet")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text("Tips for this location will appear here")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                
                Spacer(minLength: 40)
            }
        }
    }
}

// MARK: - Post Gear Tab

struct PostGearTabView: View {
    let post: UserPost
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Gear")
                    .font(.system(size: 20, weight: .bold))
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                
                // Empty state for now - can be extended later
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 32))
                        .foregroundColor(Color(hex: "2DD4BF").opacity(0.5))
                    
                    Text("No gear information")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text("Gear details for this photo will appear here")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                
                Spacer(minLength: 40)
            }
        }
    }
}

// MARK: - Profile View

struct ProfilePlaceholderView: View {
    @ObservedObject var postsStore: UserPostsStore
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var savedStore = SavedPostsStore.shared
    @StateObject private var locationManager = ProfileLocationManager()
    var onSignIn: (() -> Void)? = nil
    
    // Check if user is logged in (has Firebase account, not just guest mode)
    private var isLoggedIn: Bool {
        authViewModel.currentUser != nil
    }
    
    private var userName: String {
        if let user = authViewModel.currentUser {
            return user.displayName ?? user.email ?? user.uid
        }
        return "Guest"
    }
    
    private var userEmail: String {
        if let user = authViewModel.currentUser {
            return user.email ?? user.uid
        }
        return ""
    }
    
    private var userInitial: String {
        String(userName.prefix(1)).uppercased()
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Profile Header - Different for logged in vs guest
                    if isLoggedIn {
                        // Logged In Profile Header
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hex: "8B5CF6").opacity(0.3), Color(hex: "EC4899").opacity(0.3)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 100, height: 100)
                                
                                Text(userInitial)
                                    .font(.system(size: 40, weight: .bold))
                                    .foregroundColor(Color(hex: "8B5CF6"))
                            }
                            
                            VStack(spacing: 4) {
                                Text(userName)
                                    .font(.system(size: 24, weight: .bold))
                                
                                Text(userEmail)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            
                            // Current Location
                            if let location = locationManager.currentLocationName {
                                HStack(spacing: 6) {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(Color(hex: "2DD4BF"))
                                    
                                    Text(location)
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color(hex: "2DD4BF").opacity(0.1))
                                .clipShape(Capsule())
                            }
                            
                            // Edit Profile Button
                            Button(action: {}) {
                                Text("Edit Profile")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 10)
                                    .background(Color(.systemGray5))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(.top, 20)
                    } else {
                        // Guest Profile Header
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hex: "2DD4BF").opacity(0.2), Color(hex: "06B6D4").opacity(0.2)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 100, height: 100)
                                
                                Image(systemName: "person.fill")
                                    .font(.system(size: 40))
                                    .foregroundColor(Color(hex: "2DD4BF"))
                            }
                            
                            VStack(spacing: 4) {
                                Text("Guest")
                                    .font(.system(size: 24, weight: .bold))
                                
                                if !userEmail.isEmpty {
                                    Text(userEmail)
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                } else {
                                    Text("Sign in to save your photos and profile")
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                }
                            }
                            
                            // Current Location for guests too
                            if let location = locationManager.currentLocationName {
                                HStack(spacing: 6) {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(Color(hex: "2DD4BF"))
                                    
                                    Text(location)
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color(hex: "2DD4BF").opacity(0.1))
                                .clipShape(Capsule())
                            }
                            
                            Button(action: { onSignIn?() }) {
                                Text("Sign In")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 32)
                                    .padding(.vertical, 12)
                                    .background(
                                        LinearGradient(
                                            colors: [Color(hex: "2DD4BF"), Color(hex: "06B6D4")],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding(.top, 20)
                    }
                    
                    // Stats
                    HStack(spacing: 40) {
                        VStack(spacing: 4) {
                            Text("\(postsStore.posts.count)")
                                .font(.system(size: 22, weight: .bold))
                            Text("Posts")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 4) {
                            Text("\(savedStore.savedPosts.count)")
                                .font(.system(size: 22, weight: .bold))
                            Text("Saved")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 4) {
                            Text("0")
                                .font(.system(size: 22, weight: .bold))
                            Text("Likes")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 20)
                    
                    // Your Posts Section
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Your Posts")
                            .font(.system(size: 20, weight: .bold))
                            .padding(.horizontal, 20)
                        
                        if postsStore.posts.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 40))
                                    .foregroundColor(.secondary.opacity(0.5))
                                
                                Text("No posts yet")
                                    .font(.system(size: 15))
                                    .foregroundColor(.secondary)
                                
                                Text("Tap the + button to share your first photo!")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary.opacity(0.7))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                        } else {
                            // Grid of user's posts
                            LazyVGrid(columns: [
                                GridItem(.flexible(), spacing: 2),
                                GridItem(.flexible(), spacing: 2),
                                GridItem(.flexible(), spacing: 2)
                            ], spacing: 2) {
                                ForEach(postsStore.posts) { post in
                                    AsyncImageView(image: post.image, imageURL: post.imageURL)
                                        .aspectRatio(1, contentMode: .fill)
                                        .clipped()
                                }
                            }
                        }
                    }
                    
                    // Sign Out Button (only when logged in)
                    if isLoggedIn {
                        Button(action: {
                            authViewModel.signOut()
                            onSignIn?()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                Text("Sign Out")
                            }
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.red)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(Color.red.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    Spacer(minLength: 120)
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isLoggedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: {}) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 18))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Profile Location Manager

class ProfileLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    @Published var currentLocationName: String?
    
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        
        // Only geocode once
        manager.stopUpdatingLocation()
        
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            DispatchQueue.main.async {
                if let placemark = placemarks?.first {
                    if let city = placemark.locality, let state = placemark.administrativeArea {
                        self?.currentLocationName = "\(city), \(state)"
                    } else if let city = placemark.locality {
                        self?.currentLocationName = city
                    } else if let area = placemark.administrativeArea {
                        self?.currentLocationName = area
                    }
                }
            }
        }
    }
}

// MARK: - Community User Model

struct CommunityUser: Identifiable {
    let id = UUID()
    let username: String
    let displayName: String
    let bio: String
    let profileColor: Color
    let postCount: Int
    let followerCount: Int
    let followingCount: Int
    let isVerified: Bool
    
    static let sampleUsers: [CommunityUser] = [
        CommunityUser(username: "adventure_mike", displayName: "Mike Chen", bio: "📸 Landscape photographer | SF Bay Area\n🌄 Chasing golden hours", profileColor: Color(hex: "F97316"), postCount: 47, followerCount: 2340, followingCount: 189, isVerified: true),
        CommunityUser(username: "sunset_sara", displayName: "Sara Williams", bio: "Nature lover 🌿 | Always exploring\nDM for photo collabs!", profileColor: Color(hex: "8B5CF6"), postCount: 123, followerCount: 8920, followingCount: 456, isVerified: true),
        CommunityUser(username: "photo_alex", displayName: "Alex Rivera", bio: "Street & urban photography\n📍 San Francisco", profileColor: Color(hex: "EC4899"), postCount: 89, followerCount: 1567, followingCount: 234, isVerified: false),
        CommunityUser(username: "nature_lens", displayName: "Jordan Park", bio: "Wildlife & nature shots 🦅\nCanon shooter", profileColor: Color(hex: "10B981"), postCount: 201, followerCount: 12400, followingCount: 98, isVerified: true),
        CommunityUser(username: "golden_hour_hunter", displayName: "Taylor Kim", bio: "🌅 If it's golden hour, I'm shooting\nNikon Z9 | Bay Area", profileColor: Color(hex: "F59E0B"), postCount: 67, followerCount: 3210, followingCount: 312, isVerified: false),
    ]
}

struct CommunityPost: Identifiable {
    let id: UUID
    let user: CommunityUser
    let imageName: String
    let caption: String
    let locationName: String
    let likes: Int
    let comments: Int
    let timeAgo: String
    var isLiked: Bool = false
    var isSaved: Bool = false
    
    init(id: UUID = UUID(), user: CommunityUser, imageName: String, caption: String, locationName: String, likes: Int, comments: Int, timeAgo: String, isLiked: Bool = false, isSaved: Bool = false) {
        self.id = id
        self.user = user
        self.imageName = imageName
        self.caption = caption
        self.locationName = locationName
        self.likes = likes
        self.comments = comments
        self.timeAgo = timeAgo
        self.isLiked = isLiked
        self.isSaved = isSaved
    }
}

// MARK: - Community Feed View

struct CommunityPlaceholderView: View {
    @StateObject private var viewModel = PhotoMapViewModel()
    @StateObject private var locationManager = ProfileLocationManager()
    @ObservedObject var postsStore: UserPostsStore
    var onSignIn: (() -> Void)? = nil
    
    @State private var selectedUser: CommunityUser?
    @State private var showingProfile = false
    @State private var communityPosts: [CommunityPost] = []
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Header with location
                    VStack(spacing: 0) {
                        if let location = locationManager.currentLocationName {
                            HStack(spacing: 8) {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "EC4899"))
                                
                                Text("Discovering near \(location)")
                                    .font(.system(size: 14, weight: .medium))
                                
                                Spacer()
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(Color(hex: "EC4899").opacity(0.1))
                        }
                        
                        // Featured photographers section
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(CommunityUser.sampleUsers.prefix(5)) { user in
                                    Button(action: {
                                        selectedUser = user
                                        showingProfile = true
                                    }) {
                                        VStack(spacing: 6) {
                                            Circle()
                                                .fill(user.profileColor.opacity(0.2))
                                                .frame(width: 50, height: 50)
                                                .overlay {
                                                    Text(String(user.displayName.prefix(1)))
                                                        .font(.system(size: 18, weight: .semibold))
                                                        .foregroundColor(user.profileColor)
                                                }
                                            
                                            Text(user.username.prefix(10))
                                                .font(.system(size: 11))
                                                .foregroundColor(.primary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                        }
                    }
                    .padding(.top, 8)
                    
                    // Your Posts (if any)
                    ForEach(postsStore.posts) { post in
                        SocialPostCard(
                            userPost: post,
                            onProfileTap: {
                                // Current user's post - could show own profile
                            }
                        )
                        .padding(.top, postsStore.posts.first?.id == post.id ? 8 : 0)
                    }
                    
                    // Community Posts
                    ForEach(communityPosts) { post in
                        SocialPostCard(
                            communityPost: post,
                            onProfileTap: {
                                selectedUser = post.user
                                showingProfile = true
                            }
                        )
                        .padding(.top, communityPosts.first?.id == post.id && postsStore.posts.isEmpty ? 8 : 0)
                    }
                    
                    // Sign in prompt at bottom
                    if onSignIn != nil {
                        VStack(spacing: 12) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 32))
                                .foregroundColor(Color(hex: "8B5CF6"))
                            
                            Text("Share Your Adventures")
                                .font(.system(size: 17, weight: .semibold))
                            
                            Text("Sign in to post your photos and connect with other photographers")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                            
                            Button(action: { onSignIn?() }) {
                                Text("Sign In to Post")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 12)
                                    .background(
                                        LinearGradient(
                                            colors: [Color(hex: "8B5CF6"), Color(hex: "EC4899")],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                        .background(Color(.systemGray6).opacity(0.5))
                        .padding(.top, 8)
                    }
                    
                    Spacer(minLength: 120)
                }
            }
            .navigationTitle("Community")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: {}) {
                        Image(systemName: "paperplane")
                            .font(.system(size: 18))
                    }
                }
            }
            .sheet(isPresented: $showingProfile) {
                if let user = selectedUser {
                    UserProfileSheet(user: user)
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                }
            }
            .onAppear {
                if communityPosts.isEmpty {
                    generateSamplePosts()
                }
            }
        }
    }
    
    private func generateSamplePosts() {
        let locations = viewModel.locations
        var posts: [CommunityPost] = []
        
        for (index, location) in locations.enumerated() {
            if let imageName = location.photos.first?.imageName, !imageName.isEmpty {
                let user = CommunityUser.sampleUsers[index % CommunityUser.sampleUsers.count]
                let captions = [
                    "Finally made it to \(location.name)! Worth the hike 🥾",
                    "Golden hour magic at its finest ✨",
                    "This spot never disappoints 📸",
                    "Early morning vibes hit different here",
                    "Bucket list: checked ✓"
                ]
                let post = CommunityPost(
                    user: user,
                    imageName: imageName,
                    caption: captions[index % captions.count],
                    locationName: location.name,
                    likes: Int.random(in: 45...890),
                    comments: Int.random(in: 3...67),
                    timeAgo: ["\(Int.random(in: 1...12))h", "\(Int.random(in: 1...6))d", "1w"][index % 3]
                )
                posts.append(post)
            }
        }
        
        communityPosts = posts.shuffled()
    }
}

// MARK: - Stories Row

struct StoriesRow: View {
    let users: [CommunityUser]
    let onUserTap: (CommunityUser) -> Void
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // Your Story
                VStack(spacing: 4) {
                    ZStack(alignment: .bottomTrailing) {
                        Circle()
                            .fill(Color(.systemGray5))
                            .frame(width: 60, height: 60)
                            .overlay {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(.secondary)
                            }
                        
                        Circle()
                            .fill(Color(hex: "2DD4BF"))
                            .frame(width: 20, height: 20)
                            .overlay {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .offset(x: 2, y: 2)
                    }
                    
                    Text("You")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                
                // Other users' stories
                ForEach(users) { user in
                    Button(action: { onUserTap(user) }) {
                        VStack(spacing: 4) {
                            Circle()
                                .stroke(
                                    LinearGradient(
                                        colors: [Color(hex: "F97316"), Color(hex: "EC4899"), Color(hex: "8B5CF6")],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 2.5
                                )
                                .frame(width: 64, height: 64)
                                .overlay {
                                    Circle()
                                        .fill(user.profileColor.opacity(0.15))
                                        .frame(width: 56, height: 56)
                                        .overlay {
                                            Text(String(user.displayName.prefix(1)))
                                                .font(.system(size: 20, weight: .semibold))
                                                .foregroundColor(user.profileColor)
                                        }
                                }
                            
                            Text(user.username.prefix(8) + (user.username.count > 8 ? "..." : ""))
                                .font(.system(size: 10))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
        }
    }
}

// MARK: - Travel Magazine Style Post Card

struct SocialPostCard: View {
    var userPost: UserPost? = nil
    var communityPost: CommunityPost? = nil
    let onProfileTap: () -> Void
    
    @StateObject private var savedStore = SavedPostsStore.shared
    @State private var isLiked = false
    @State private var showComments = false
    @State private var showFullScreenImage = false
    
    private var postId: String {
        if let post = communityPost {
            return post.id.uuidString
        } else if let post = userPost {
            return post.id
        }
        return ""
    }
    
    private var isSaved: Bool {
        savedStore.isSaved(postId: postId)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Magazine-style card with location overlay
            ZStack(alignment: .bottomLeading) {
                // Image container with background
                ZStack(alignment: .bottomLeading) {
                    // Background
                    Color.black.opacity(0.05)
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: 400)
                    
                    // Image - tappable and scaled to fit
                    Button(action: {
                        showFullScreenImage = true
                    }) {
                        Group {
                            if let post = communityPost {
                                Image(post.imageName)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .frame(maxHeight: 400)
                            } else if let post = userPost {
                                AsyncImageView(image: post.image, imageURL: post.imageURL)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .frame(maxHeight: 400)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    
                    // Gradient overlay - positioned at bottom of image
                    VStack {
                        Spacer()
                        LinearGradient(
                            colors: [Color.clear, Color.black.opacity(0.6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 120)
                    }
                }
                
                // Location badge at bottom
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: "mappin.circle.fill")
                                    .font(.system(size: 16))
                                    .foregroundColor(.white)
                                
                                Text(communityPost?.locationName ?? userPost?.locationName ?? "")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            
                            // Author info
                            Button(action: onProfileTap) {
                                HStack(spacing: 6) {
                                    if let post = communityPost {
                                        Circle()
                                            .fill(post.user.profileColor.opacity(0.3))
                                            .frame(width: 24, height: 24)
                                            .overlay {
                                                Text(String(post.user.displayName.prefix(1)))
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundColor(.white)
                                            }
                                        
                                        Text(post.user.displayName)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(.white.opacity(0.9))
                                        
                                        if post.user.isVerified {
                                            Image(systemName: "checkmark.seal.fill")
                                                .font(.system(size: 11))
                                                .foregroundColor(.white)
                                        }
                                    } else {
                                        Circle()
                                            .fill(Color(hex: "2DD4BF").opacity(0.3))
                                            .frame(width: 24, height: 24)
                                            .overlay {
                                                Image(systemName: "person.fill")
                                                    .font(.system(size: 11))
                                                    .foregroundColor(.white)
                                            }
                                        
                                        Text(userPost?.authorName ?? "You")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(.white.opacity(0.9))
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        
                        Spacer()
                        
                        // Save button (top right)
                        Button(action: {
                            withAnimation(.spring(response: 0.3)) {
                                savedStore.toggleSave(postId: postId)
                            }
                        }) {
                            ZStack {
                                Circle()
                                    .fill(Color.black.opacity(0.4))
                                    .frame(width: 40, height: 40)
                                
                                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(isSaved ? Color(hex: "F59E0B") : .white)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
            
            // Content section below image
            VStack(alignment: .leading, spacing: 12) {
                // Caption
                if let caption = communityPost?.caption ?? userPost?.caption, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 15))
                        .foregroundColor(.primary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                
                // Stats and actions row
                HStack(spacing: 20) {
                    // Like button
                    Button(action: {
                        withAnimation(.spring(response: 0.3)) {
                            isLiked.toggle()
                        }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 16))
                                .foregroundColor(isLiked ? .red : .secondary)
                            
                            if let post = communityPost {
                                Text("\(post.likes + (isLiked ? 1 : 0))")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    
                    // Comments button
                    Button(action: { showComments = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "bubble.right")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                            
                            if let post = communityPost, post.comments > 0 {
                                Text("\(post.comments)")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    // Time
                    Text(communityPost?.timeAgo ?? relativeTime(from: userPost?.createdAt ?? Date()))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .padding(.top, 4)
            }
            .padding(16)
            .background(Color(.systemBackground))
        }
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 0))
        .frame(maxWidth: .infinity)
        .padding(.bottom, 12)
        .sheet(isPresented: $showComments) {
            CommentsSheet()
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $showFullScreenImage) {
            FullScreenImageView(
                imageName: communityPost?.imageName,
                userPost: userPost,
                isPresented: $showFullScreenImage
            )
        }
    }
    
    private func relativeTime(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Full Screen Image View

struct FullScreenImageView: View {
    let imageName: String?
    let userPost: UserPost?
    @Binding var isPresented: Bool
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack {
                // Close button
                HStack {
                    Spacer()
                    Button(action: {
                        withAnimation {
                            isPresented = false
                        }
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(12)
                            .background(Color.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                    .padding()
                }
                
                Spacer()
                
                // Image with zoom and pan
                Group {
                    if let imageName = imageName {
                        Image(imageName)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else if let post = userPost {
                        AsyncImageView(image: post.image, imageURL: post.imageURL)
                            .aspectRatio(contentMode: .fit)
                    }
                }
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    SimultaneousGesture(
                        MagnificationGesture()
                            .onChanged { value in
                                let delta = value / lastScale
                                lastScale = value
                                let newScale = scale * delta
                                scale = min(max(newScale, 1.0), 4.0)
                            }
                            .onEnded { _ in
                                lastScale = 1.0
                                if scale < 1.0 {
                                    withAnimation(.spring()) {
                                        scale = 1.0
                                        offset = .zero
                                        lastOffset = .zero
                                    }
                                }
                            },
                        DragGesture()
                            .onChanged { value in
                                if scale > 1.0 {
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                }
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            }
                    )
                )
                .simultaneousGesture(
                    TapGesture(count: 2)
                        .onEnded {
                            withAnimation(.spring()) {
                                if scale > 1.0 {
                                    scale = 1.0
                                    offset = .zero
                                    lastOffset = .zero
                                } else {
                                    scale = 2.0
                                }
                            }
                        }
                )
                .simultaneousGesture(
                    TapGesture(count: 1)
                        .onEnded {
                            // Single tap to dismiss if not zoomed
                            if scale <= 1.0 {
                                withAnimation {
                                    isPresented = false
                                }
                            }
                        }
                )
                
                Spacer()
            }
        }
        .statusBarHidden()
    }
}

// MARK: - User Profile Sheet

struct UserProfileSheet: View {
    let user: CommunityUser
    @Environment(\.dismiss) private var dismiss
    @State private var isFollowing = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Profile Header
                    VStack(spacing: 16) {
                        // Avatar
                        Circle()
                            .fill(user.profileColor.opacity(0.15))
                            .frame(width: 96, height: 96)
                            .overlay {
                                Text(String(user.displayName.prefix(1)))
                                    .font(.system(size: 40, weight: .semibold))
                                    .foregroundColor(user.profileColor)
                            }
                        
                        // Name & Username
                        VStack(spacing: 4) {
                            HStack(spacing: 6) {
                                Text(user.displayName)
                                    .font(.system(size: 22, weight: .bold))
                                
                                if user.isVerified {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(Color(hex: "3B82F6"))
                                }
                            }
                            
                            Text("@\(user.username)")
                                .font(.system(size: 15))
                                .foregroundColor(.secondary)
                        }
                        
                        // Bio
                        Text(user.bio)
                            .font(.system(size: 14))
                            .multilineTextAlignment(.center)
                            .foregroundColor(.primary)
                            .padding(.horizontal, 32)
                    }
                    .padding(.top, 20)
                    
                    // Stats
                    HStack(spacing: 40) {
                        VStack(spacing: 4) {
                            Text("\(user.postCount)")
                                .font(.system(size: 18, weight: .bold))
                            Text("Posts")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 4) {
                            Text(formatCount(user.followerCount))
                                .font(.system(size: 18, weight: .bold))
                            Text("Followers")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 4) {
                            Text("\(user.followingCount)")
                                .font(.system(size: 18, weight: .bold))
                            Text("Following")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                    
                    // Follow Button
                    HStack(spacing: 12) {
                        Button(action: {
                            withAnimation(.spring(response: 0.3)) {
                                isFollowing.toggle()
                            }
                        }) {
                            Text(isFollowing ? "Following" : "Follow")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(isFollowing ? .primary : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    isFollowing ?
                                    AnyShapeStyle(Color(.systemGray5)) :
                                    AnyShapeStyle(LinearGradient(
                                        colors: [user.profileColor, user.profileColor.opacity(0.8)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ))
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        
                        Button(action: {}) {
                            Image(systemName: "paperplane")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                                .frame(width: 48, height: 44)
                                .background(Color(.systemGray5))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.horizontal, 20)
                    
                    Divider()
                        .padding(.top, 8)
                    
                    // Photo Grid
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 2),
                        GridItem(.flexible(), spacing: 2),
                        GridItem(.flexible(), spacing: 2)
                    ], spacing: 2) {
                        ForEach(0..<9) { index in
                            Rectangle()
                                .fill(user.profileColor.opacity(0.1 + Double(index) * 0.05))
                                .aspectRatio(1, contentMode: .fill)
                                .overlay {
                                    Image(systemName: "photo")
                                        .font(.system(size: 24))
                                        .foregroundColor(user.profileColor.opacity(0.5))
                                }
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 32, height: 32)
                            .background(Color(.systemGray6))
                            .clipShape(Circle())
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: {}) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16))
                    }
                }
            }
        }
    }
    
    private func formatCount(_ count: Int) -> String {
        if count >= 1000 {
            return String(format: "%.1fK", Double(count) / 1000)
        }
        return "\(count)"
    }
}

// MARK: - Comments Sheet

struct CommentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var commentText = ""
    
    var body: some View {
        NavigationStack {
            VStack {
                // Sample comments
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(0..<5) { index in
                            HStack(alignment: .top, spacing: 12) {
                                Circle()
                                    .fill(Color(.systemGray4))
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 14))
                                            .foregroundColor(.secondary)
                                    }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 4) {
                                        Text("user\(index + 1)")
                                            .font(.system(size: 14, weight: .semibold))
                                        Text("\(index + 1)h")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    
                                    Text(["Amazing shot! 📸", "Love this place!", "What camera did you use?", "So beautiful 😍", "Goals!! 🙌"][index])
                                        .font(.system(size: 14))
                                }
                                
                                Spacer()
                                
                                Button(action: {}) {
                                    Image(systemName: "heart")
                                        .font(.system(size: 12))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .padding()
                }
                
                Divider()
                
                // Comment input
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color(.systemGray5))
                        .frame(width: 36, height: 36)
                        .overlay {
                            Image(systemName: "person.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                    
                    TextField("Add a comment...", text: $commentText)
                        .font(.system(size: 14))
                    
                    if !commentText.isEmpty {
                        Button("Post") {
                            commentText = ""
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color(hex: "3B82F6"))
                    }
                }
                .padding()
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                    }
                }
            }
        }
    }
}

// MARK: - Sun Tracker Coming Soon View

struct SunTrackerComingSoonView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            // Gradient background - light blue to peach/orange
            LinearGradient(
                colors: [
                    Color(red: 0.85, green: 0.92, blue: 1.0), // Light blue
                    Color(red: 1.0, green: 0.90, blue: 0.80)  // Peach/orange
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Close button at top left
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(12)
                    }
                    .padding(.leading, 16)
                    .padding(.top, 16)
                    
                    Spacer()
                }
                
                Spacer()
                
                // Main content
                VStack(spacing: 32) {
                    // Sun icon with rays
                    ZStack {
                        // Rays (8 rays extending outward)
                        ForEach(0..<8) { index in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(red: 1.0, green: 0.55, blue: 0.0)) // Vibrant orange
                                .frame(width: 12, height: 40)
                                .offset(y: -80)
                                .rotationEffect(.degrees(Double(index) * 45))
                        }
                        
                        // Sun circle
                        Circle()
                            .fill(Color(red: 1.0, green: 0.55, blue: 0.0)) // Vibrant orange
                            .frame(width: 120, height: 120)
                    }
                    .padding(.bottom, 16)
                    
                    // Title
                    Text("AR Sun Position")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.black)
                    
                    // Description
                    Text("Visualize sun position and lighting conditions throughout the day")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                    
                    // Coming soon text
                    Text("AR feature coming soon")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary.opacity(0.8))
                }
                .padding(.horizontal, 20)
                
                Spacer()
            }
        }
    }
}

// MARK: - Discover Coming Soon View

struct DiscoverComingSoonView: View {
    var body: some View {
        ZStack {
            // Gradient background - light blue to peach/orange
            LinearGradient(
                colors: [
                    Color(red: 0.85, green: 0.92, blue: 1.0), // Light blue
                    Color(red: 1.0, green: 0.90, blue: 0.80)  // Peach/orange
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                Spacer()
                
                // Main content
                VStack(spacing: 32) {
                    // Book icon
                    ZStack {
                        Circle()
                            .fill(Color(hex: "2DD4BF").opacity(0.2))
                            .frame(width: 120, height: 120)
                        
                        Image(systemName: "book.fill")
                            .font(.system(size: 50, weight: .semibold))
                            .foregroundColor(Color(hex: "2DD4BF"))
                    }
                    .padding(.bottom, 16)
                    
                    // Title
                    Text("Learning Hub")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.black)
                    
                    // Description
                    Text("learn new skills and grow your photography")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                    
                    // Coming soon text
                    Text("Coming Soon")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary.opacity(0.8))
                }
                .padding(.horizontal, 20)
                
                Spacer()
            }
        }
    }
}

// MARK: - Discover View

struct DiscoverPlaceholderView: View {
    @StateObject private var viewModel = PhotoMapViewModel()
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Featured Section
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Trending Spots")
                            .font(.system(size: 20, weight: .bold))
                            .padding(.horizontal, 20)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(viewModel.locations.prefix(4)) { location in
                                    DiscoverSpotCard(location: location)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.top, 16)
                    
                    // Categories
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Explore by Time")
                            .font(.system(size: 20, weight: .bold))
                            .padding(.horizontal, 20)
                        
                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: 12) {
                            DiscoverCategoryCard(icon: "sunrise.fill", title: "Sunrise", color: Color(hex: "F97316"))
                            DiscoverCategoryCard(icon: "sun.max.fill", title: "Golden Hour", color: Color(hex: "EAB308"))
                            DiscoverCategoryCard(icon: "sunset.fill", title: "Sunset", color: Color(hex: "EC4899"))
                            DiscoverCategoryCard(icon: "moon.stars.fill", title: "Blue Hour", color: Color(hex: "6366F1"))
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    // All Spots List
                    VStack(alignment: .leading, spacing: 16) {
                        Text("All Photo Spots")
                            .font(.system(size: 20, weight: .bold))
                            .padding(.horizontal, 20)
                        
                        ForEach(viewModel.locations) { location in
                            DiscoverListItem(location: location)
                        }
                    }
                    
                    Spacer(minLength: 120)
                }
            }
            .navigationTitle("Discover")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Discover Spot Card

struct DiscoverSpotCard: View {
    let location: PhotoLocation
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Photo
            ZStack(alignment: .bottomLeading) {
                if let photo = location.primaryPhoto, !photo.imageName.isEmpty {
                    Image(photo.imageName)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 200, height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray5))
                        .frame(width: 200, height: 150)
                }
                
                // Difficulty badge
                Text(location.difficulty.rawValue)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Capsule())
                    .padding(8)
            }
            
            Text(location.name)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 11))
                Text(location.bestTime.rawValue)
                    .font(.system(size: 12))
            }
            .foregroundColor(.secondary)
        }
        .frame(width: 200)
    }
}

// MARK: - Discover Category Card

struct DiscoverCategoryCard: View {
    let icon: String
    let title: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundColor(color)
            
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Discover List Item

struct DiscoverListItem: View {
    let location: PhotoLocation
    
    var body: some View {
        HStack(spacing: 14) {
            // Photo
            if let photo = location.primaryPhoto, !photo.imageName.isEmpty {
                Image(photo.imageName)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 70, height: 70)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(.systemGray5))
                    .frame(width: 70, height: 70)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                Text(location.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 10))
                        Text(location.difficulty.rawValue)
                            .font(.system(size: 11))
                    }
                    
                    Text("•")
                    
                    HStack(spacing: 3) {
                        Image(systemName: "ticket")
                            .font(.system(size: 10))
                        Text(location.entranceFee.rawValue)
                            .font(.system(size: 11))
                    }
                }
                .foregroundColor(.secondary)
                
                HStack(spacing: 4) {
                    Image(systemName: "photo.fill")
                        .font(.system(size: 10))
                    Text("\(location.photos.count) community photos")
                        .font(.system(size: 11))
                }
                .foregroundColor(Color(hex: "2DD4BF"))
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
        .padding(.horizontal, 20)
    }
}

// MARK: - PhotoMapView Components and Data Models

// MARK: - Extensions

extension CLLocationCoordinate2D: Equatable {
    public static func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
    }
}

// MARK: - Data Models

/// A tip shared by the original poster to help other photographers
struct LocationTip: Identifiable, Hashable {
    let id: UUID
    let authorName: String
    let body: String
    let createdAt: Date
    let category: String?
    
    init(id: UUID = UUID(), authorName: String, body: String, createdAt: Date = Date(), category: String? = nil) {
        self.id = id
        self.authorName = authorName
        self.body = body
        self.createdAt = createdAt
        self.category = category
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    static func == (lhs: LocationTip, rhs: LocationTip) -> Bool {
        lhs.id == rhs.id
    }
}

struct PhotoLocation: Identifiable, Equatable, Hashable {
    let id: UUID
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
    var tips: [LocationTip]
    
    var primaryPhoto: PhotoData? { photos.first }
    
    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String,
        coordinate: CLLocationCoordinate2D,
        photos: [PhotoData],
        difficulty: Difficulty,
        locationType: LocationType,
        bestTime: BestTime,
        entranceFee: EntranceFee,
        gearSuggestions: [String],
        directions: DirectionsInfo,
        tips: [LocationTip] = []
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.coordinate = coordinate
        self.photos = photos
        self.difficulty = difficulty
        self.locationType = locationType
        self.bestTime = bestTime
        self.entranceFee = entranceFee
        self.gearSuggestions = gearSuggestions
        self.directions = directions
        self.tips = tips
    }
    
    enum Difficulty: String, Hashable, CaseIterable {
        case easy = "Easy"
        case moderate = "Moderate"
        case challenging = "Challenging"
    }
    
    enum LocationType: String, Hashable, CaseIterable {
        case publicLocation = "Public Location"
        case privateProperty = "Private Property"
        case permitRequired = "Permit Required"
    }
    
    enum BestTime: String, Hashable, CaseIterable {
        case anytime = "Anytime"
        case sunrise = "Sunrise"
        case sunset = "Sunset"
        case goldenHour = "Golden Hour"
        case blueHour = "Blue Hour"
        case night = "Night"
    }
    
    enum EntranceFee: String, Hashable, CaseIterable {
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
    var id = UUID()
    let imageName: String // Asset name - leave empty for placeholder
    let photographer: String
    let dateCaptured: Date
    let timeOfDay: String
    let metadata: PhotoMetadata
    let gear: GearInfo
    let userImage: UIImage? // For user-uploaded photos (not part of Hashable)
    let userImageURL: String? // URL for user-uploaded photos from Firebase Storage
    
    init(
        id: UUID = UUID(),
        imageName: String,
        photographer: String,
        dateCaptured: Date,
        timeOfDay: String,
        metadata: PhotoMetadata,
        gear: GearInfo,
        userImage: UIImage? = nil,
        userImageURL: String? = nil
    ) {
        self.id = id
        self.imageName = imageName
        self.photographer = photographer
        self.dateCaptured = dateCaptured
        self.timeOfDay = timeOfDay
        self.metadata = metadata
        self.gear = gear
        self.userImage = userImage
        self.userImageURL = userImageURL
    }
    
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
    let isToday: Bool
    
    enum WeatherCondition: String {
        case sunny = "sun.max.fill"
        case partlyCloudy = "cloud.sun.fill"
        case cloudy = "cloud.fill"
        case rainy = "cloud.rain.fill"
        case stormy = "cloud.bolt.rain.fill"
    }
}

// MARK: - Location Manager for User Location (PhotoMapView)

class PhotoMapLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var userLocation: CLLocationCoordinate2D?
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        authorizationStatus = manager.authorizationStatus
    }
    
    func requestLocationPermission() {
        // Check current status from manager
        let currentStatus = manager.authorizationStatus
        authorizationStatus = currentStatus
        
        if currentStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if currentStatus == .authorizedWhenInUse || currentStatus == .authorizedAlways {
            // Permission already granted, start getting location
            startUpdatingLocation()
        }
    }
    
    func startUpdatingLocation() {
        let currentStatus = manager.authorizationStatus
        authorizationStatus = currentStatus
        
        guard currentStatus == .authorizedWhenInUse || currentStatus == .authorizedAlways else {
            print("Location permission not granted")
            return
        }
        
        // Check if location services are enabled
        guard CLLocationManager.locationServicesEnabled() else {
            print("Location services are disabled")
            return
        }
        
        // Request a fresh location update (one-time request)
        manager.requestLocation()
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let location = locations.last else { return }
            self.userLocation = location.coordinate
            print("Location updated: \(location.coordinate.latitude), \(location.coordinate.longitude)")
        }
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let newStatus = manager.authorizationStatus
            self.authorizationStatus = newStatus
            if newStatus == .authorizedWhenInUse || newStatus == .authorizedAlways {
                // Permission granted, request location
                self.startUpdatingLocation()
            }
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            print("Location error: \(error.localizedDescription)")
            
            // If it's a CLError, handle specific cases
            if let clError = error as? CLError {
                switch clError.code {
                case .denied:
                    print("Location access denied by user")
                case .locationUnknown:
                    print("Location unknown - retrying...")
                    // Retry after a short delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        self.startUpdatingLocation()
                    }
                case .network:
                    print("Network error - retrying...")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        self.startUpdatingLocation()
                    }
                default:
                    print("Location error: \(clError.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - Main Map View

struct PhotoMapView: View {
    @StateObject private var viewModel = PhotoMapViewModel()
    @StateObject private var locationManager = PhotoMapLocationManager()
    @ObservedObject private var postsStore = UserPostsStore.shared
    @State private var selectedLocation: PhotoLocation?
    @State private var showingDetail = false
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var currentZoom: Double = 0.15
    
    private let zoomThreshold: Double = 0.08 // Show photos when zoomed in past this
    
    var body: some View {
        ZStack(alignment: .top) {
            mapView
            navigationHeader
            locationCalloutView
        }
        .sheet(isPresented: $showingDetail) {
            detailSheet
        }
        .onChange(of: locationManager.userLocation) { oldValue, newValue in
            handleUserLocationChange(newValue)
        }
        .onChange(of: locationManager.authorizationStatus) { oldValue, newValue in
            handleAuthorizationStatusChange(oldValue: oldValue, newValue: newValue)
        }
    }
    
    // MARK: - View Components
    
    private var mapView: some View {
        Map(position: $cameraPosition, selection: $selectedLocation) {
            UserAnnotation()
            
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
                            // Update camera position to center on selected location
                            cameraPosition = .region(
                                MKCoordinateRegion(
                                    center: location.coordinate,
                                    span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                                )
                            )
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
    }
    
    private var navigationHeader: some View {
        VStack {
            HStack {
                backButton
                Spacer()
                locationButton
                searchButton
                filterButton
            }
            .padding(.horizontal)
            .padding(.top, 8)
            
            Spacer()
        }
    }
    
    private var backButton: some View {
        Button(action: { /* Navigate back */ }) {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.primary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
        }
    }
    
    private var locationButton: some View {
        Button(action: handleLocationButtonTap) {
            Image(systemName: "location.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(locationButtonColor)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
        }
    }
    
    private var locationButtonColor: Color {
        if locationManager.authorizationStatus == .authorizedWhenInUse ||
           locationManager.authorizationStatus == .authorizedAlways {
            return Color(hex: "2DD4BF")
        }
        return .secondary
    }
    
    private var searchButton: some View {
        Button(action: { /* Open search */ }) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.primary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
        }
    }
    
    private var filterButton: some View {
        Button(action: { /* Open filters */ }) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.primary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
        }
    }
    
    @ViewBuilder
    private var locationCalloutView: some View {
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
    
    @ViewBuilder
    private var detailSheet: some View {
        if let location = selectedLocation,
           let index = viewModel.locations.firstIndex(where: { $0.id == location.id }) {
            LocationDetailView(
                location: $viewModel.locations[index],
                weather: viewModel.sampleWeather,
                postsStore: postsStore
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
    
    // MARK: - Helper Methods
    
    private func handleUserLocationChange(_ newValue: CLLocationCoordinate2D?) {
        if let location = newValue,
           (locationManager.authorizationStatus == .authorizedWhenInUse || 
            locationManager.authorizationStatus == .authorizedAlways) {
            centerOnUserLocation(location)
        }
    }
    
    private func handleAuthorizationStatusChange(oldValue: CLAuthorizationStatus, newValue: CLAuthorizationStatus) {
        if (newValue == .authorizedWhenInUse || newValue == .authorizedAlways) {
            if oldValue == .notDetermined {
                locationManager.startUpdatingLocation()
            }
        }
    }
    
    private func handleLocationButtonTap() {
        // Always refresh the authorization status first
        let currentStatus = locationManager.authorizationStatus
        
        switch currentStatus {
        case .notDetermined:
            // First time - request permission
            locationManager.requestLocationPermission()
        case .authorizedWhenInUse, .authorizedAlways:
            // Permission granted - center on current location
            if let userLocation = locationManager.userLocation {
                // We have location, center on it immediately
                centerOnUserLocation(userLocation)
            } else {
                // Location not available yet, request it
                locationManager.startUpdatingLocation()
                // The onChange handler will center when location is received
            }
        case .denied, .restricted:
            // Permission denied - show alert to user
            print("Location permission denied. Please enable location access in Settings.")
            // Could show an alert here to guide user to Settings
        @unknown default:
            break
        }
    }
    
    private func centerOnUserLocation(_ coordinate: CLLocationCoordinate2D) {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
                )
            )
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
    @Binding var location: PhotoLocation
    let weather: WeatherData
    @ObservedObject var postsStore: UserPostsStore
    
    @State private var selectedTab: DetailTab = .plan
    @Environment(\.dismiss) private var dismiss
    
    enum DetailTab: String, CaseIterable {
        case plan = "Plan"
        case tips = "Tips"
        case gear = "Gear"
    }
    
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // Tab Selector
                        HStack(spacing: 0) {
                            ForEach(DetailTab.allCases, id: \.self) { tab in
                                Button(action: { 
                                    selectedTab = tab
                                    // Scroll to top when tab changes
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                        withAnimation(.easeInOut(duration: 0.3)) {
                                            proxy.scrollTo("tabContent", anchor: .top)
                                        }
                                    }
                                }) {
                                    VStack(spacing: 8) {
                                        Text(tab.rawValue)
                                            .font(.system(size: 16, weight: selectedTab == tab ? .semibold : .regular))
                                            .foregroundColor(selectedTab == tab ? Color(hex: "2DD4BF") : .secondary)
                                        
                                        // Tips count badge (only for Tips tab)
                                        if tab == .tips && !location.tips.isEmpty {
                                            Text("\(location.tips.count)")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color(hex: "2DD4BF"))
                                                .clipShape(Capsule())
                                        } else {
                                            // Invisible spacer to maintain consistent height
                                            Text(" ")
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .hidden()
                                        }
                                        
                                        // Underline indicator
                                        Rectangle()
                                            .fill(selectedTab == tab ? Color(hex: "2DD4BF") : Color.clear)
                                            .frame(height: 2)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                        
                        Divider()
                        
                        // Tab Content - Only show selected tab
                        Group {
                            switch selectedTab {
                            case .plan:
                                PlanTabView(location: location, weather: weather, postsStore: postsStore)
                                    .id("planTab")
                            case .tips:
                                TipsTabView(location: $location)
                                    .id("tipsTab")
                            case .gear:
                                GearTabView(location: location)
                                    .id("gearTab")
                            }
                        }
                        .id("tabContent")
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
    @State private var selectedPhotoIndex: Int? = nil
    @State private var showingProfile = false
    @State private var selectedUser: CommunityUser? = nil
    @StateObject private var weatherService = LocationWeatherService()
    @State private var currentWeather: WeatherData? = nil
    @State private var isLoadingWeather = false
    @ObservedObject var postsStore: UserPostsStore
    
    // Get the main photo - either the original location photo or the user post that created this location
    private var mainPhoto: PhotoData? {
        let locationCoord = location.coordinate
        
        // First, try to find a user post that matches this location exactly (within 1 meter)
        // This would be the original post that created this location
        for post in postsStore.posts {
            let distance = calculateDistance(from: locationCoord, to: post.coordinate)
            if distance <= 1.0 { // Within 1 meter - this is the original post
                return convertUserPostToPhotoData(post)
            }
        }
        
        // If no matching user post, use the location's original photo
        return location.photos.first
    }
    
    // Filter photos to only show those within 5-100ft (1.5-30.5 meters) of the location
    // Excludes the main photo, shows one photo per post
    private var filteredCommunityPhotos: [PhotoData] {
        var photos: [PhotoData] = []
        
        let locationCoord = location.coordinate
        let minDistance: CLLocationDistance = 1.5 // 5 feet in meters
        let maxDistance: CLLocationDistance = 30.5 // 100 feet in meters
        
        // Check if main photo is from a user post (within 1m) to exclude it
        let mainPhotoIsUserPost: Bool = {
            for post in postsStore.posts {
                let distance = calculateDistance(from: locationCoord, to: post.coordinate)
                if distance <= 1.0 {
                    return true
                }
            }
            return false
        }()
        
        // Get unique posts (one photo per post) within distance range
        var seenPostIds: Set<String> = []
        
        for post in postsStore.posts {
            // Skip if we've already added a photo from this post (only one photo per post)
            if seenPostIds.contains(post.id) {
                continue
            }
            
            // Skip if this is the main photo (within 1m of location)
            let distanceToLocation = calculateDistance(from: locationCoord, to: post.coordinate)
            if distanceToLocation <= 1.0 && mainPhotoIsUserPost {
                continue
            }
            
            // Calculate distance from location coordinate
            let distance = distanceToLocation
            
            // Only include if within 5-100ft range
            if distance >= minDistance && distance <= maxDistance {
                // Convert UserPost to PhotoData
                let photoData = convertUserPostToPhotoData(post)
                photos.append(photoData)
                seenPostIds.insert(post.id)
            }
        }
        
        return photos
    }
    
    // All photos including main photo for the enlarged view
    private var allPhotos: [PhotoData] {
        var photos: [PhotoData] = []
        
        // Add main photo first
        if let main = mainPhoto {
            photos.append(main)
        }
        
        // Add community photos
        photos.append(contentsOf: filteredCommunityPhotos)
        
        return photos
    }
    
    // Calculate distance between two coordinates in meters
    private func calculateDistance(from coord1: CLLocationCoordinate2D, to coord2: CLLocationCoordinate2D) -> CLLocationDistance {
        let loc1 = CLLocation(latitude: coord1.latitude, longitude: coord1.longitude)
        let loc2 = CLLocation(latitude: coord2.latitude, longitude: coord2.longitude)
        return loc1.distance(from: loc2)
    }
    
    // Convert UserPost to PhotoData
    private func convertUserPostToPhotoData(_ post: UserPost) -> PhotoData {
        // Determine time of day from date
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: post.createdAt)
        let timeOfDay: String
        switch hour {
        case 5..<8: timeOfDay = "Sunrise"
        case 8..<12: timeOfDay = "Morning"
        case 12..<17: timeOfDay = "Afternoon"
        case 17..<20: timeOfDay = "Late-Afternoon"
        case 20..<22: timeOfDay = "Sunset"
        default: timeOfDay = "Night"
        }
        
        return PhotoData(
            id: UUID(uuidString: post.id) ?? UUID(),
            imageName: "", // Empty for user posts, we'll use userImage
            photographer: post.authorName,
            dateCaptured: post.createdAt,
            timeOfDay: timeOfDay,
            metadata: PhotoMetadata(
                shutterSpeed: "1/125 sec",
                aperture: "f/5.6",
                focalLength: "50mm",
                iso: "100"
            ),
            gear: GearInfo(
                cameraBody: "Unknown",
                cameraBodyImage: "",
                lens: "Unknown",
                lensImage: "",
                accessories: []
            ),
            userImage: post.image,
            userImageURL: post.imageURL
        )
    }
    
    private func openInMaps(coordinate: CLLocationCoordinate2D, locationName: String) {
        let latitude = coordinate.latitude
        let longitude = coordinate.longitude
        
        if let appleMapsURL = URL(string: "http://maps.apple.com/?daddr=\(latitude),\(longitude)&dirflg=d") {
            UIApplication.shared.open(appleMapsURL)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Main Photo - Compact, tappable, shows the original location photo or the post that created it
            if let main = mainPhoto {
                Button(action: {
                    // Find the index of main photo in allPhotos array
                    if let index = allPhotos.firstIndex(where: { $0.id == main.id }) {
                        selectedPhotoIndex = index
                    }
                }) {
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray5))
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                        
                        if main.userImage != nil || main.userImageURL != nil {
                            AsyncImageView(image: main.userImage, imageURL: main.userImageURL)
                                .aspectRatio(contentMode: .fill)
                                .frame(maxWidth: .infinity)
                                .frame(height: 220)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else if !main.imageName.isEmpty {
                            Image(main.imageName)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(maxWidth: .infinity)
                                .frame(height: 220)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else {
                            VStack {
                                Image(systemName: "photo.fill")
                                    .font(.system(size: 40))
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                        }
                        
                        // Tap indicator - subtle expand icon
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(7)
                            .background(Color.black.opacity(0.4))
                            .clipShape(Circle())
                            .padding(10)
                    }
                }
                .buttonStyle(.plain)
            }
            
            // Details Section - Right after main photo
            VStack(alignment: .leading, spacing: 10) {
                Text("Details")
                    .font(.system(size: 18, weight: .bold))
                
                // Info Grid
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        DetailChip(icon: "figure.walk", text: location.difficulty.rawValue)
                        DetailChip(icon: "mappin.circle", text: location.locationType.rawValue)
                    }
                    
                    HStack(spacing: 8) {
                        DetailChip(icon: "clock", text: location.bestTime.rawValue)
                        DetailChip(icon: "ticket", text: location.entranceFee.rawValue)
                    }
                }
                
                // Gear Suggestions
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.badge.ellipsis")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(location.gearSuggestions, id: \.self) { suggestion in
                                Text("• \(suggestion)")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            
            Divider()
                .padding(.vertical, 4)
            
            // How to Get There Section
            VStack(alignment: .leading, spacing: 12) {
                Text("How to get there")
                    .font(.system(size: 18, weight: .bold))
                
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
                
                // Mini Map - Tappable to open Apple Maps
                Button(action: {
                    openInMaps(coordinate: location.coordinate, locationName: location.name)
                }) {
                    MiniMapView(coordinate: location.coordinate, locationName: location.name)
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            
            Divider()
                .padding(.vertical, 4)
            
            // When to Go Section
            VStack(alignment: .leading, spacing: 12) {
                Text("When to go")
                    .font(.system(size: 18, weight: .bold))
                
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
                .padding(.vertical, 4)
            
            // Current Weather Section
            WeatherCardView(weather: currentWeather ?? weather)
            
            Divider()
                .padding(.vertical, 4)
            
            // Community Photos Section - Below Details
            VStack(alignment: .leading, spacing: 10) {
                Text("Community Photos")
                    .font(.system(size: 18, weight: .bold))
                
                if filteredCommunityPhotos.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 30))
                            .foregroundColor(.secondary.opacity(0.5))
                        
                        Text("No community photos yet")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(filteredCommunityPhotos.enumerated()), id: \.element.id) { index, photo in
                                Button(action: {
                                    // Adjust index to account for main photo being first in allPhotos
                                    let adjustedIndex = (mainPhoto != nil ? 1 : 0) + index
                                    selectedPhotoIndex = adjustedIndex
                                }) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Color(.systemGray5))
                                            .frame(width: 200, height: 250)
                                        
                                        if photo.userImage != nil || photo.userImageURL != nil {
                                            AsyncImageView(image: photo.userImage, imageURL: photo.userImageURL)
                                                .aspectRatio(contentMode: .fill)
                                                .frame(width: 200, height: 250)
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                        } else if !photo.imageName.isEmpty {
                                            Image(photo.imageName)
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                                .frame(width: 200, height: 250)
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                        } else {
                                            Image(systemName: "photo.fill")
                                                .font(.system(size: 30))
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 0)
                    }
                }
            }
            
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 20)
        .onAppear {
            loadWeatherForLocation()
        }
        .sheet(isPresented: $showingProfile) {
            if let user = selectedUser {
                UserProfileSheet(user: user)
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { selectedPhotoIndex != nil },
            set: { if !$0 { selectedPhotoIndex = nil } }
        )) {
            if let index = selectedPhotoIndex {
                EnlargedPhotoView(
                    photos: allPhotos,
                    selectedIndex: index,
                    onDismiss: { selectedPhotoIndex = nil },
                    onUserTap: { photographerName in
                        if let user = CommunityUser.sampleUsers.first(where: { $0.displayName == photographerName || $0.username == photographerName }) {
                            selectedPhotoIndex = nil
                            selectedUser = user
                            showingProfile = true
                        }
                    }
                )
            }
        }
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
    @Binding var location: PhotoLocation
    @State private var showingAddTipSheet = false
    
    // For this prototype, assume a simple current user
    private let currentUserName = "Current User"
    
    // The original poster is the photographer of the primary photo
    private var originalPosterName: String? {
        location.primaryPhoto?.photographer
    }
    
    // Check if current user can add tips
    private var canAddTip: Bool {
        currentUserName == originalPosterName
    }
    
    // Tips sorted by createdAt descending (newest first)
    private var sortedTips: [LocationTip] {
        location.tips.sorted { $0.createdAt > $1.createdAt }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Header with Add Tip button
            HStack {
                Text("Photography Tips")
                    .font(.system(size: 20, weight: .bold))
                
                Spacer()
                
                if canAddTip {
                    Button(action: { showingAddTipSheet = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                            Text("Add Tip")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color(hex: "2DD4BF"))
                    }
                }
            }
            
            // Tips List or Empty State
            if sortedTips.isEmpty {
                // Empty state - compact version
                VStack(spacing: 12) {
                    Image(systemName: "lightbulb")
                        .font(.system(size: 32))
                        .foregroundColor(Color(hex: "2DD4BF").opacity(0.5))
                    
                    Text("No tips for this spot yet")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Text("The original poster can add tips to help others shoot here.")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                // Tips list
                VStack(spacing: 12) {
                    ForEach(sortedTips) { tip in
                        LocationTipRow(tip: tip)
                    }
                }
            }
            
            Divider()
            
            // Gear Section (kept from original)
            VStack(alignment: .leading, spacing: 16) {
                Text("Gear Used")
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
        .sheet(isPresented: $showingAddTipSheet) {
            AddTipSheet(
                authorName: currentUserName,
                onSave: { newTip in
                    location.tips.append(newTip)
                }
            )
        }
    }
    
    private func formatCaptureDate(_ date: Date, timeOfDay: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy"
        return "\(timeOfDay) on \(formatter.string(from: date))"
    }
}

// MARK: - Location Tip Row

struct LocationTipRow: View {
    let tip: LocationTip
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Category tag (if present)
            if let category = tip.category, !category.isEmpty {
                Text(category)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "2DD4BF"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(hex: "2DD4BF").opacity(0.15))
                    .clipShape(Capsule())
            }
            
            // Tip body
            Text(tip.body)
                .font(.system(size: 15))
                .foregroundColor(.primary)
                .lineSpacing(4)
            
            // Author and time
            HStack(spacing: 4) {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                
                Text(tip.authorName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
                
                Text("•")
                    .foregroundColor(.secondary)
                
                Text(relativeTimeString(from: tip.createdAt))
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    
    private func relativeTimeString(from date: Date) -> String {
        let now = Date()
        let components = Calendar.current.dateComponents([.minute, .hour, .day, .weekOfYear], from: date, to: now)
        
        if let weeks = components.weekOfYear, weeks > 0 {
            return weeks == 1 ? "1w ago" : "\(weeks)w ago"
        } else if let days = components.day, days > 0 {
            return days == 1 ? "1d ago" : "\(days)d ago"
        } else if let hours = components.hour, hours > 0 {
            return hours == 1 ? "1h ago" : "\(hours)h ago"
        } else if let minutes = components.minute, minutes > 0 {
            return minutes == 1 ? "1m ago" : "\(minutes)m ago"
        } else {
            return "Just now"
        }
    }
}

// MARK: - Add Tip Sheet

struct AddTipSheet: View {
    let authorName: String
    let onSave: (LocationTip) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var tipBody: String = ""
    @State private var category: String = ""
    @FocusState private var isBodyFocused: Bool
    
    private var isValid: Bool {
        !tipBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Tip body
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your Tip")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.secondary)
                        
                        TextEditor(text: $tipBody)
                            .frame(minHeight: 120)
                            .padding(12)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .focused($isBodyFocused)
                            .overlay(alignment: .topLeading) {
                                if tipBody.isEmpty {
                                    Text("Share photography tips, best angles, timing advice...")
                                        .font(.system(size: 15))
                                        .foregroundColor(.secondary.opacity(0.5))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 20)
                                        .allowsHitTesting(false)
                                }
                            }
                    }
                    
                    // Category (optional)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Category")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.secondary)
                            
                            Text("(Optional)")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary.opacity(0.7))
                        }
                        
                        TextField("e.g. Sunset, Night, Portraits", text: $category)
                            .padding(14)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        
                        // Quick category suggestions
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["Sunrise", "Sunset", "Golden Hour", "Night", "Portraits", "Landscape"], id: \.self) { suggestion in
                                    Button(action: { category = suggestion }) {
                                        Text(suggestion)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(category == suggestion ? .white : Color(hex: "2DD4BF"))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(category == suggestion ? Color(hex: "2DD4BF") : Color(hex: "2DD4BF").opacity(0.15))
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Add Photography Tip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(.secondary)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        let newTip = LocationTip(
                            authorName: authorName,
                            body: tipBody.trimmingCharacters(in: .whitespacesAndNewlines),
                            createdAt: Date(),
                            category: category.isEmpty ? nil : category
                        )
                        onSave(newTip)
                        dismiss()
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(isValid ? Color(hex: "2DD4BF") : .secondary)
                    .disabled(!isValid)
                }
            }
            .onAppear {
                isBodyFocused = true
            }
        }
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
            } else {
                // Empty state if no photo
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 48))
                        .foregroundColor(Color(hex: "2DD4BF").opacity(0.5))
                    
                    Text("No gear information available")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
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
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                
                // 7-day forecast - scrollable
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(weather.forecast) { day in
                            VStack(spacing: 8) {
                                Text(day.day)
                                    .font(.system(size: 13, weight: day.isToday ? .bold : .medium))
                                    .foregroundColor(day.isToday ? .primary : .primary)
                                
                                Image(systemName: day.condition.rawValue)
                                    .font(.system(size: 24))
                                    .symbolRenderingMode(.multicolor)
                                
                                Text("\(day.highTemp)°")
                                    .font(.system(size: 15, weight: day.isToday ? .bold : .semibold))
                                Text("\(day.lowTemp)°")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                            }
                            .frame(width: 70)
                            .padding(.vertical, 8)
                            .padding(.horizontal, day.isToday ? 4 : 0)
                            .background(
                                day.isToday ? 
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.blue.opacity(0.15))
                                : nil
                            )
                        }
                    }
                    .padding(.horizontal, 4)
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

// MARK: - Community Photos Scroll View

struct CommunityPhotosScrollView: View {
    let photos: [PhotoData]
    let onPhotoTap: (Int) -> Void
    let onUserTap: (String) -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Community Photos")
                .font(.system(size: 20, weight: .bold))
                .padding(.horizontal, 0)
            
            if photos.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.5))
                    
                    Text("No community photos yet")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            Button(action: {
                                onPhotoTap(index)
                            }) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(Color(.systemGray5))
                                        .frame(width: 280, height: 350)
                                    
                                    if photo.userImage != nil || photo.userImageURL != nil {
                                        AsyncImageView(image: photo.userImage, imageURL: photo.userImageURL)
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 280, height: 350)
                                            .clipShape(RoundedRectangle(cornerRadius: 16))
                                    } else if !photo.imageName.isEmpty {
                                        Image(photo.imageName)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 280, height: 350)
                                            .clipShape(RoundedRectangle(cornerRadius: 16))
                                    } else {
                                        Image(systemName: "photo.fill")
                                            .font(.system(size: 40))
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 0)
                }
            }
        }
    }
}

// MARK: - Enlarged Photo View

struct EnlargedPhotoView: View {
    let photos: [PhotoData]
    let selectedIndex: Int
    let onDismiss: () -> Void
    let onUserTap: (String) -> Void
    
    @State private var currentIndex: Int
    @State private var dragOffset: CGFloat = 0
    
    init(photos: [PhotoData], selectedIndex: Int, onDismiss: @escaping () -> Void, onUserTap: @escaping (String) -> Void) {
        self.photos = photos
        self.selectedIndex = selectedIndex
        self.onDismiss = onDismiss
        self.onUserTap = onUserTap
        _currentIndex = State(initialValue: selectedIndex)
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if currentIndex < photos.count {
                let photo = photos[currentIndex]
                
                TabView(selection: $currentIndex) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        ZStack(alignment: .bottomLeading) {
                            if photo.userImage != nil || photo.userImageURL != nil {
                                AsyncImageView(image: photo.userImage, imageURL: photo.userImageURL)
                                    .aspectRatio(contentMode: .fit)
                                    .ignoresSafeArea()
                            } else if !photo.imageName.isEmpty {
                                Image(photo.imageName)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .ignoresSafeArea()
                            } else {
                                VStack {
                                    Image(systemName: "photo.fill")
                                        .font(.system(size: 60))
                                        .foregroundColor(.white.opacity(0.5))
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            
                            // User profile circle at bottom left
                            Button(action: {
                                onUserTap(photo.photographer)
                            }) {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(Color.white.opacity(0.2))
                                        .frame(width: 40, height: 40)
                                        .overlay {
                                            Text(String(photo.photographer.prefix(1)))
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(.white)
                                        }
                                    
                                    Text(photo.photographer)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                                .padding(12)
                                .background(Color.black.opacity(0.3))
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                            }
                            .padding(.leading, 20)
                            .padding(.bottom, 40)
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            
            // Close button
            VStack {
                HStack {
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.white.opacity(0.8))
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                    .padding(.trailing, 20)
                    .padding(.top, 20)
                }
                Spacer()
            }
        }
    }
}

struct MiniMapView: View {
    let coordinate: CLLocationCoordinate2D
    let locationName: String
    
    var body: some View {
        ZStack {
            Map {
                Marker(locationName, coordinate: coordinate)
                    .tint(.red)
            }
            .mapStyle(.standard)
            .disabled(true)
            
            // Overlay to indicate it's tappable
            VStack {
                Spacer()
                HStack {
                    Text("Tap for directions")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.6))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Spacer()
                }
                .padding(8)
            }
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

// MARK: - Weather Service
// Enhanced WeatherKit implementation for maximum accuracy
// Uses Apple's WeatherKit which provides:
// - Real-time, location-specific weather data
// - Hourly forecasts (up to 240 hours) for precise daily summaries
// - Daily forecasts (up to 10 days) with accurate high/low temperatures
// - Advanced weather models and satellite data for the most accurate predictions

@MainActor
class LocationWeatherService: ObservableObject {
    private let weatherKitService = WeatherService.shared
    
    func fetchWeather(for coordinate: CLLocationCoordinate2D, locationName: String) async throws -> WeatherData {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        // Fetch comprehensive weather data using WeatherKit's most accurate APIs
        // WeatherKit provides the most accurate, location-specific weather data available
        // This includes current weather, hourly forecast (240 hours), and daily forecast (10 days)
        // WeatherKit uses Apple's advanced weather models and real-time data for maximum accuracy
        let weather = try await weatherKitService.weather(for: location)
        
        // Get current conditions - use WeatherKit's most accurate current weather data
        // WeatherKit provides real-time, location-specific conditions
        let currentCondition = formatWeatherCondition(weather.currentWeather.condition)
        
        // Use WeatherKit's precise temperature with proper rounding for display
        // WeatherKit provides highly accurate temperature readings for the exact location
        let currentTemp = Int(round(weather.currentWeather.temperature.converted(to: .fahrenheit).value))
        
        // Get daily forecast - WeatherKit provides the most accurate 7-10 day forecasts
        // Using both daily forecast and hourly data for better accuracy
        let dailyForecasts = extractDailyForecasts(from: weather.dailyForecast, hourlyForecast: weather.hourlyForecast)
        
        return WeatherData(
            location: locationName,
            condition: currentCondition,
            temperature: currentTemp,
            forecast: dailyForecasts
        )
    }
    
    enum WeatherError: LocalizedError {
        case unavailable
        case fetchFailed
        
        var errorDescription: String? {
            switch self {
            case .unavailable:
                return "Weather data is not available for this location"
            case .fetchFailed:
                return "Failed to fetch weather data"
            }
        }
    }
    
    private func formatWeatherCondition(_ condition: WeatherCondition) -> String {
        // Use WeatherKit's built-in description for accurate, localized weather descriptions
        switch condition {
        case .clear:
            return "Clear"
        case .mostlyClear:
            return "Mostly Clear"
        case .partlyCloudy:
            return "Partly Cloudy"
        case .mostlyCloudy:
            return "Mostly Cloudy"
        case .cloudy:
            return "Cloudy"
        case .foggy:
            return "Foggy"
        case .haze:
            return "Hazy"
        case .rain:
            return "Rain"
        case .drizzle:
            return "Drizzle"
        case .freezingRain:
            return "Freezing Rain"
        case .snow:
            return "Snow"
        case .sleet:
            return "Sleet"
        case .blowingSnow:
            return "Blowing Snow"
        case .flurries:
            return "Flurries"
        case .thunderstorms:
            return "Thunderstorms"
        case .strongStorms:
            return "Strong Storms"
        case .hurricane:
            return "Hurricane"
        case .tropicalStorm:
            return "Tropical Storm"
        case .blizzard:
            return "Blizzard"
        case .breezy:
            return "Breezy"
        case .windy:
            return "Windy"
        case .frigid:
            return "Frigid"
        case .hot:
            return "Hot"
        case .sunShowers:
            return "Sun Showers"
        case .sunFlurries:
            return "Sun Flurries"
        case .wintryMix:
            return "Wintry Mix"
        case .blowingDust:
            return "Blowing Dust"
        @unknown default:
            return condition.description
        }
    }
    
    private func extractDailyForecasts(from dailyForecast: Forecast<DayWeather>, hourlyForecast: Forecast<HourWeather>) -> [DayForecast] {
        let calendar = Calendar.current
        let today = Date()
        let todayWeekday = calendar.component(.weekday, from: today) // 1=Sun, 2=Mon, ..., 7=Sat
        
        // Collect all forecasts with their weekday information
        var forecasts: [(weekday: Int, forecast: DayForecast)] = []
        
        // Get the first 7 days from the API - WeatherKit provides highly accurate daily forecasts
        for dayIndex in 0..<min(7, dailyForecast.forecast.count) {
            let dayWeather = dailyForecast.forecast[dayIndex]
            let date = dayWeather.date
            var weekday = calendar.component(.weekday, from: date) // 1=Sun, 2=Mon, ..., 7=Sat
            
            // Ensure weekday is valid (1-7)
            if weekday < 1 || weekday > 7 {
                // Fallback: calculate weekday manually if Calendar returns invalid value
                let components = calendar.dateComponents([.weekday], from: date)
                weekday = components.weekday ?? todayWeekday // Default to today if still invalid
            }
            
            // Check if this date is today by comparing year, month, and day
            let isToday = calendar.isDate(date, inSameDayAs: today)
            
            // Use WeatherKit's most accurate condition data
            // For better accuracy, we can also check hourly forecast for today
            var condition = mapWeatherCondition(condition: dayWeather.condition)
            
            // If this is today, use the most representative condition from hourly forecast
            if isToday && !hourlyForecast.forecast.isEmpty {
                // Get the most common condition from the next 12 hours for better accuracy
                condition = getMostRepresentativeCondition(from: hourlyForecast, for: date)
            }
            
            // Get high and low temps in Fahrenheit - WeatherKit provides precise temperature ranges
            // Using WeatherKit's daily forecast which includes accurate high/low predictions
            let highTemp = Int(round(dayWeather.highTemperature.converted(to: .fahrenheit).value))
            let lowTemp = Int(round(dayWeather.lowTemperature.converted(to: .fahrenheit).value))
            
            let dayForecast = DayForecast(
                day: getDayAbbreviation(for: weekday),
                condition: condition,
                highTemp: highTemp,
                lowTemp: lowTemp,
                isToday: isToday
            )
            
            forecasts.append((weekday: weekday, forecast: dayForecast))
        }
        
        // Sort starting from today's weekday, then continuing through the week
        // Example: If today is Tue(3), order is: Tue(3), Wed(4), Thu(5), Fri(6), Sat(7), Sun(1), Mon(2)
        forecasts.sort { first, second in
            let firstOrder = weekdayOrderFromToday(first.weekday, todayWeekday: todayWeekday)
            let secondOrder = weekdayOrderFromToday(second.weekday, todayWeekday: todayWeekday)
            return firstOrder < secondOrder
        }
        
        // Extract just the forecasts in the correct order
        return forecasts.map { $0.forecast }
    }
    
    // Get the most representative condition from hourly forecast for better accuracy
    private func getMostRepresentativeCondition(from hourlyForecast: Forecast<HourWeather>, for date: Date) -> DayForecast.WeatherCondition {
        let calendar = Calendar.current
        var conditionCounts: [DayForecast.WeatherCondition: Int] = [:]
        
        // Look at the next 12 hours for today to get the most representative condition
        for hourWeather in hourlyForecast.forecast.prefix(12) {
            if calendar.isDate(hourWeather.date, inSameDayAs: date) {
                let condition = mapWeatherCondition(condition: hourWeather.condition)
                conditionCounts[condition, default: 0] += 1
            }
        }
        
        // Return the most common condition, or fallback to the first one
        if let mostCommon = conditionCounts.max(by: { $0.value < $1.value }) {
            return mostCommon.key
        }
        
        // Fallback to the first hour's condition
        if let firstHour = hourlyForecast.forecast.first {
            return mapWeatherCondition(condition: firstHour.condition)
        }
        
        return .partlyCloudy
    }
    
    private func weekdayOrderFromToday(_ weekday: Int, todayWeekday: Int) -> Int {
        // Calculate the order starting from today
        // If weekday is today or later in the week, it's just the difference
        // If weekday is earlier in the week, it wraps around (add 7)
        if weekday >= todayWeekday {
            return weekday - todayWeekday
        } else {
            return (weekday + 7) - todayWeekday
        }
    }
    
    private func weekdayOrder(for weekday: Int) -> Int {
        // Map weekday to order: Mon=0, Tue=1, Wed=2, Thu=3, Fri=4, Sat=5, Sun=6
        switch weekday {
        case 2: return 0  // Monday
        case 3: return 1  // Tuesday
        case 4: return 2  // Wednesday
        case 5: return 3  // Thursday
        case 6: return 4  // Friday
        case 7: return 5  // Saturday
        case 1: return 6  // Sunday
        default: return 7
        }
    }
    
    private func getDayAbbreviation(for weekday: Int) -> String {
        switch weekday {
        case 1: return "Sun"
        case 2: return "Mon"
        case 3: return "Tue"
        case 4: return "Wed"
        case 5: return "Thu"
        case 6: return "Fri"
        case 7: return "Sat"
        default: return "Day"
        }
    }
    
    private func mapWeatherCondition(condition: WeatherCondition) -> DayForecast.WeatherCondition {
        switch condition {
        case .clear, .mostlyClear:
            return .sunny
        case .partlyCloudy, .mostlyCloudy, .breezy, .windy:
            return .partlyCloudy
        case .cloudy, .haze, .foggy, .blowingDust:
            return .cloudy
        case .rain, .drizzle, .freezingRain, .sunShowers:
            return .rainy
        case .thunderstorms, .strongStorms:
            return .stormy
        case .snow, .sleet, .blowingSnow, .flurries, .sunFlurries, .wintryMix, .blizzard:
            return .cloudy // Snow conditions shown as cloudy icon
        case .hot, .frigid, .hurricane, .tropicalStorm:
            return .partlyCloudy
        @unknown default:
            return .partlyCloudy
        }
    }
}

// MARK: - Maps Helper Functions

extension PlanTabView {
    func loadWeatherForLocation() {
        isLoadingWeather = true
        Task {
            do {
                // Use the actual location name (e.g., "Presidio") and exact coordinates
                let weather = try await weatherService.fetchWeather(for: location.coordinate, locationName: location.name)
                await MainActor.run {
                    currentWeather = weather
                    isLoadingWeather = false
                }
            } catch {
                print("Failed to load weather: \(error.localizedDescription)")
                print("Error details: \(error)")
                await MainActor.run {
                    isLoadingWeather = false
                    // Keep using the sample weather if API fails
                    // The sample weather now has proper weekday names (Mon-Sun)
                }
            }
        }
    }
}

// MARK: - View Model

@MainActor
class PhotoMapViewModel: ObservableObject {
    @Published var locations: [PhotoLocation] = []
    
    // Fallback sample weather (will be replaced by actual API data)
    var sampleWeather: WeatherData {
        let calendar = Calendar.current
        let today = Date()
        let todayWeekday = calendar.component(.weekday, from: today)
        let dayAbbrevs = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let todayAbbrev = dayAbbrevs[todayWeekday - 1]
        
        return WeatherData(
            location: "San Francisco",
            condition: "Partially cloudy",
            temperature: 58,
            forecast: [
                DayForecast(day: "Mon", condition: .partlyCloudy, highTemp: 58, lowTemp: 48, isToday: todayAbbrev == "Mon"),
                DayForecast(day: "Tue", condition: .sunny, highTemp: 60, lowTemp: 50, isToday: todayAbbrev == "Tue"),
                DayForecast(day: "Wed", condition: .cloudy, highTemp: 56, lowTemp: 49, isToday: todayAbbrev == "Wed"),
                DayForecast(day: "Thu", condition: .partlyCloudy, highTemp: 59, lowTemp: 51, isToday: todayAbbrev == "Thu"),
                DayForecast(day: "Fri", condition: .sunny, highTemp: 61, lowTemp: 52, isToday: todayAbbrev == "Fri"),
                DayForecast(day: "Sat", condition: .partlyCloudy, highTemp: 62, lowTemp: 53, isToday: todayAbbrev == "Sat"),
                DayForecast(day: "Sun", condition: .sunny, highTemp: 63, lowTemp: 54, isToday: todayAbbrev == "Sun")
            ]
        )
    }
    
    init() {
        loadSampleLocations()
    }
    
    private func loadSampleLocations() {
        // Sample data using actual asset images
        locations = [
            PhotoLocation(
                name: "Lands End, San Francisco",
                subtitle: "Coastal trail with stunning views",
                coordinate: CLLocationCoordinate2D(latitude: 37.7847, longitude: -122.5058),
                photos: [
                    PhotoData(
                        imageName: "Lands End",
                        photographer: "Current User",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 7),
                        timeOfDay: "Late-Afternoon",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/125 sec",
                            aperture: "f/5.6",
                            focalLength: "150mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony Alpha 7 III",
                            cameraBodyImage: "SonyA7iii",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Tripod", "Polarizing Filter", "Remote Shutter"]
                        )
                    ),
                    PhotoData(
                        imageName: "Golden Gate Bridge Vista",
                        photographer: "Alex Rivera",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 14),
                        timeOfDay: "Sunrise",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/250 sec",
                            aperture: "f/8",
                            focalLength: "24mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R5",
                            cameraBodyImage: "EOS R5 Cannon",
                            lens: "Canon RF 20mm f/1.8",
                            lensImage: "RF20mm-F1",
                            accessories: ["Tripod"]
                        )
                    ),
                    PhotoData(
                        imageName: "Marin Headlands",
                        photographer: "Jordan Lee",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 21),
                        timeOfDay: "Blue Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "30 sec",
                            aperture: "f/11",
                            focalLength: "35mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A1",
                            cameraBodyImage: "SonyA1",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Tripod", "ND Filter"]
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
                ),
                tips: [
                    LocationTip(
                        authorName: "Current User",
                        body: "Best to arrive 30 minutes before sunset to get set up. The light changes quickly here!",
                        createdAt: Date().addingTimeInterval(-3600 * 2),
                        category: "Sunset"
                    ),
                    LocationTip(
                        authorName: "Current User",
                        body: "Bring a telephoto lens to compress the bridge with the city skyline. 150-200mm works great.",
                        createdAt: Date().addingTimeInterval(-3600 * 24 * 3),
                        category: "Landscape"
                    )
                ]
            ),
            PhotoLocation(
                name: "Golden Gate Bridge Vista",
                subtitle: "Classic San Francisco viewpoint",
                coordinate: CLLocationCoordinate2D(latitude: 37.8199, longitude: -122.4783),
                photos: [
                    PhotoData(
                        imageName: "Golden Gate Bridge Vista",
                        photographer: "Jane Doe",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 5),
                        timeOfDay: "Sunrise",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/250 sec",
                            aperture: "f/8",
                            focalLength: "24mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R5",
                            cameraBodyImage: "EOS R5 Cannon",
                            lens: "Canon RF 20mm f/1.8 STM",
                            lensImage: "RF20mm-F1",
                            accessories: ["Tripod", "ND Filter"]
                        )
                    ),
                    PhotoData(
                        imageName: "Lands End",
                        photographer: "Mike Chen",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 10),
                        timeOfDay: "Golden Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/320 sec",
                            aperture: "f/5.6",
                            focalLength: "70mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A7 III",
                            cameraBodyImage: "SonyA7iii",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Polarizer"]
                        )
                    ),
                    PhotoData(
                        imageName: "Baker Beach",
                        photographer: "Sarah Kim",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 18),
                        timeOfDay: "Sunset",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/60 sec",
                            aperture: "f/11",
                            focalLength: "16mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R6 Mark II",
                            cameraBodyImage: "EOS R6 MKII",
                            lens: "Canon RF 85mm f/1.4L",
                            lensImage: "RF85mm-F1.4L",
                            accessories: ["Tripod", "ND Grad"]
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
                ),
                tips: [
                    LocationTip(
                        authorName: "Jane Doe",
                        body: "Arrive at least 45 minutes before sunrise to secure parking and set up. The lot fills up fast on clear mornings!",
                        createdAt: Date().addingTimeInterval(-3600 * 24),
                        category: "Sunrise"
                    ),
                    LocationTip(
                        authorName: "Jane Doe",
                        body: "Use a wide-angle lens (16-24mm) to capture both the bridge and the city skyline. A graduated ND filter helps balance the bright sky with the darker foreground.",
                        createdAt: Date().addingTimeInterval(-3600 * 24 * 2),
                        category: "Landscape"
                    ),
                    LocationTip(
                        authorName: "Jane Doe",
                        body: "Check fog conditions before heading out. Foggy mornings can create dramatic shots, but you might not see the bridge at all. Apps like SFGATE Weather help predict fog.",
                        createdAt: Date().addingTimeInterval(-3600 * 24 * 4),
                        category: nil
                    )
                ]
            ),
            PhotoLocation(
                name: "Fisherman's Wharf",
                subtitle: "Iconic waterfront destination",
                coordinate: CLLocationCoordinate2D(latitude: 37.8080, longitude: -122.4177),
                photos: [
                    PhotoData(
                        imageName: "Fisherman's Wharf ",
                        photographer: "Mike Wilson",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 3),
                        timeOfDay: "Golden Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/500 sec",
                            aperture: "f/4",
                            focalLength: "85mm",
                            iso: "400"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A6400",
                            cameraBodyImage: "SonyA6400",
                            lens: "Canon RF 85mm f/1.4L IS USM",
                            lensImage: "RF85mm-F1.4L",
                            accessories: ["None required"]
                        )
                    ),
                    PhotoData(
                        imageName: "Presidio Overlook ",
                        photographer: "Lisa Park",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 8),
                        timeOfDay: "Afternoon",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/250 sec",
                            aperture: "f/5.6",
                            focalLength: "35mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A1",
                            cameraBodyImage: "SonyA1",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Polarizer"]
                        )
                    ),
                    PhotoData(
                        imageName: "Golden Gate Bridge Vista",
                        photographer: "Tom Harris",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 15),
                        timeOfDay: "Morning",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/320 sec",
                            aperture: "f/8",
                            focalLength: "24mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R5",
                            cameraBodyImage: "EOS R5 Cannon",
                            lens: "Canon RF 20mm f/1.8",
                            lensImage: "RF20mm-F1",
                            accessories: ["None"]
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
                ),
                tips: [
                    LocationTip(
                        authorName: "Mike Wilson",
                        body: "Golden hour is magical here! The warm light bounces off the water and pier buildings. Position yourself near Pier 39 for the best light direction.",
                        createdAt: Date().addingTimeInterval(-3600 * 6),
                        category: "Golden Hour"
                    ),
                    LocationTip(
                        authorName: "Mike Wilson",
                        body: "For street photography, use an 85mm lens to capture candid moments of tourists and fishermen without being intrusive. The f/1.4 aperture helps isolate subjects from busy backgrounds.",
                        createdAt: Date().addingTimeInterval(-3600 * 24 * 1),
                        category: "Portraits"
                    ),
                    LocationTip(
                        authorName: "Mike Wilson",
                        body: "Weekend mornings (8-10am) are less crowded but still have great activity with fishing boats returning. Avoid midday when it's packed with tourists blocking good compositions.",
                        createdAt: Date().addingTimeInterval(-3600 * 24 * 3),
                        category: nil
                    )
                ]
            ),
            PhotoLocation(
                name: "Presidio Overlook",
                subtitle: "Historic park with bay views",
                coordinate: CLLocationCoordinate2D(latitude: 37.7989, longitude: -122.4662),
                photos: [
                    PhotoData(
                        imageName: "Presidio Overlook ",
                        photographer: "Sarah Chen",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 4),
                        timeOfDay: "Late-Afternoon",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/320 sec",
                            aperture: "f/11",
                            focalLength: "35mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A7 III",
                            cameraBodyImage: "SonyA7iii",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Polarizing filter"]
                        )
                    ),
                    PhotoData(
                        imageName: "Marin Headlands",
                        photographer: "David Kim",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 12),
                        timeOfDay: "Sunset",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/125 sec",
                            aperture: "f/8",
                            focalLength: "50mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R6 Mark II",
                            cameraBodyImage: "EOS R6 MKII",
                            lens: "Canon RF 85mm f/1.4L",
                            lensImage: "RF85mm-F1.4L",
                            accessories: ["Tripod"]
                        )
                    ),
                    PhotoData(
                        imageName: "Lands End",
                        photographer: "Emma Wilson",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 20),
                        timeOfDay: "Golden Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/200 sec",
                            aperture: "f/5.6",
                            focalLength: "70mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A1",
                            cameraBodyImage: "SonyA1",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["None"]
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
                ),
                tips: []
            ),
            PhotoLocation(
                name: "Baker Beach",
                subtitle: "Beach with bridge backdrop",
                coordinate: CLLocationCoordinate2D(latitude: 37.7936, longitude: -122.4836),
                photos: [
                    PhotoData(
                        imageName: "Baker Beach",
                        photographer: "David Park",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 2),
                        timeOfDay: "Sunset",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/60 sec",
                            aperture: "f/16",
                            focalLength: "16mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A7 III",
                            cameraBodyImage: "SonyA7iii",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Tripod", "ND Grad filter", "Lens cloth for spray"]
                        )
                    ),
                    PhotoData(
                        imageName: "Golden Gate Bridge Vista",
                        photographer: "Anna Lopez",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 9),
                        timeOfDay: "Golden Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/125 sec",
                            aperture: "f/8",
                            focalLength: "35mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R5",
                            cameraBodyImage: "EOS R5 Cannon",
                            lens: "Canon RF 20mm f/1.8",
                            lensImage: "RF20mm-F1",
                            accessories: ["Tripod"]
                        )
                    ),
                    PhotoData(
                        imageName: "Marin Headlands",
                        photographer: "Chris Taylor",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 16),
                        timeOfDay: "Blue Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "15 sec",
                            aperture: "f/11",
                            focalLength: "24mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A1",
                            cameraBodyImage: "SonyA1",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Sturdy tripod", "Remote trigger"]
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
                ),
                tips: []
            ),
            PhotoLocation(
                name: "Marin Headlands",
                subtitle: "Dramatic coastal cliffs",
                coordinate: CLLocationCoordinate2D(latitude: 37.8270, longitude: -122.4994),
                photos: [
                    PhotoData(
                        imageName: "Marin Headlands",
                        photographer: "Emily Torres",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 1),
                        timeOfDay: "Blue Hour",
                        metadata: PhotoMetadata(
                            shutterSpeed: "30 sec",
                            aperture: "f/8",
                            focalLength: "24mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Canon EOS R6 Mark II",
                            cameraBodyImage: "EOS R6 MKII",
                            lens: "Canon RF 20mm f/1.8 STM",
                            lensImage: "RF20mm-F1",
                            accessories: ["Sturdy tripod", "Remote trigger", "Headlamp"]
                        )
                    ),
                    PhotoData(
                        imageName: "Golden Gate Bridge Vista",
                        photographer: "Kevin Nguyen",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 6),
                        timeOfDay: "Sunrise",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/250 sec",
                            aperture: "f/11",
                            focalLength: "35mm",
                            iso: "200"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A7 III",
                            cameraBodyImage: "SonyA7iii",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Tripod", "ND Filter"]
                        )
                    ),
                    PhotoData(
                        imageName: "Lands End",
                        photographer: "Rachel Green",
                        dateCaptured: Date().addingTimeInterval(-3600 * 24 * 13),
                        timeOfDay: "Late-Afternoon",
                        metadata: PhotoMetadata(
                            shutterSpeed: "1/160 sec",
                            aperture: "f/8",
                            focalLength: "50mm",
                            iso: "100"
                        ),
                        gear: GearInfo(
                            cameraBody: "Sony A1",
                            cameraBodyImage: "SonyA1",
                            lens: "Sony FE 28-70mm f/2 GM",
                            lensImage: "28-70mm F2 GM",
                            accessories: ["Polarizer"]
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
                ),
                tips: []
            )
        ]
    }
}

// MARK: - Preview

#Preview {
    MainTabView()
}
