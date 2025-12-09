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
                    DiscoverPlaceholderView()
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
                    icon: "sparkle.magnifyingglass",
                    title: "Discover",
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
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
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
    @State private var showingARSun = false
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            span: MKCoordinateSpan(latitudeDelta: 0.15, longitudeDelta: 0.15)
        )
    )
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
                            withAnimation(.spring(response: 0.3)) {
                                selectedUserPost = post
                                selectedLocation = nil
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
                        if let userLocation = locationManager.userLocation {
                            withAnimation {
                                cameraPosition = .region(
                                    MKCoordinateRegion(
                                        center: userLocation,
                                        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
                                    )
                                )
                            }
                        }
                    }) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(locationManager.userLocation != nil ? Color(hex: "2DD4BF") : .secondary)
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
                    
                    // AR Sun Position button
                    Button(action: {
                        showingARSun = true
                    }) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.orange, .yellow],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                            .shadow(color: .orange.opacity(0.3), radius: 4)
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
                LocationDetailView(location: $viewModel.locations[index], weather: viewModel.sampleWeather)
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
        .fullScreenCover(isPresented: $showingARSun) {
            SunARView()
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
                
                if let uiImage = uiImage {
                    Image(uiImage: uiImage)
                        .resizable()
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
                        
                        Image(uiImage: post.image)
                            .resizable()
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
                Image(uiImage: post.image)
                    .resizable()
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
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Photo
                    Image(uiImage: post.image)
                        .resizable()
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

// MARK: - Profile View

struct ProfilePlaceholderView: View {
    @ObservedObject var postsStore: UserPostsStore
    @StateObject private var savedStore = SavedPostsStore.shared
    @StateObject private var locationManager = ProfileLocationManager()
    var onSignIn: (() -> Void)? = nil
    
    // Check if user is logged in
    private var isLoggedIn: Bool {
        UserDefaults.standard.string(forKey: "PicTourCurrentUser") != nil
    }
    
    private var userName: String {
        UserDefaults.standard.string(forKey: "PicTourCurrentUserName") ?? "User"
    }
    
    private var userEmail: String {
        UserDefaults.standard.string(forKey: "PicTourCurrentUser") ?? ""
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
                                Text("Guest User")
                                    .font(.system(size: 24, weight: .bold))
                                
                                Text("Sign in to save your photos and profile")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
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
                                    Image(uiImage: post.image)
                                        .resizable()
                                        .aspectRatio(1, contentMode: .fill)
                                        .clipped()
                                }
                            }
                        }
                    }
                    
                    // Sign Out Button (only when logged in)
                    if isLoggedIn {
                        Button(action: {
                            UserDefaults.standard.removeObject(forKey: "PicTourCurrentUser")
                            UserDefaults.standard.removeObject(forKey: "PicTourCurrentUserName")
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
    @Published var currentLocationName: String?
    private var geocodeTask: Task<Void, Never>?
    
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
        
        // Cancel any existing geocoding task
        geocodeTask?.cancel()
        
        // Use MapKit's modern reverse geocoding API (iOS 17+)
        geocodeTask = Task { [weak self] in
            await self?.reverseGeocodeWithMapKit(coordinate: location.coordinate)
        }
    }
    
    @MainActor
    private func reverseGeocodeWithMapKit(coordinate: CLLocationCoordinate2D) async {
        // Use MKLocalSearch to find nearby places and extract location name
        let request = MKLocalSearch.Request()
        request.region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        )
        
        // Search for nearby places
        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            // Try to extract location name from the first result
            if let mapItem = response.mapItems.first {
                var components: [String] = []
                
                // Use placemark API (deprecated in iOS 26 but still functional)
                let placemark = mapItem.placemark
                if let city = placemark.locality {
                    components.append(city)
                }
                if let state = placemark.administrativeArea {
                    components.append(state)
                }
                
                if !components.isEmpty {
                    currentLocationName = components.joined(separator: ", ")
                } else if let name = mapItem.name {
                    currentLocationName = name
                } else {
                    // Fallback to formatted coordinates
                    currentLocationName = String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
                }
            } else {
                // No results found, use coordinates
                currentLocationName = String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
            }
        } catch {
            // If geocoding fails, use coordinates as fallback
            currentLocationName = String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
        }
    }
    
    deinit {
        geocodeTask?.cancel()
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
    
    private var postId: String {
        if let post = communityPost {
            return post.id.uuidString
        } else if let post = userPost {
            return post.id.uuidString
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
                // Image
                if let post = communityPost {
                    Image(post.imageName)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 320)
                        .clipped()
                } else if let post = userPost {
                    Image(uiImage: post.image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 320)
                        .clipped()
                }
                
                // Gradient overlay
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.6)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 320)
                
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
        .padding(.bottom, 12)
        .sheet(isPresented: $showComments) {
            CommentsSheet()
                .presentationDetents([.medium, .large])
        }
    }
    
    private func relativeTime(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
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

// MARK: - Preview

#Preview {
    MainTabView()
}
