//
//  CreatePostView.swift
//  PicTour
//
//  User-generated content: Post photos with location and caption
//

import SwiftUI
import PhotosUI
import MapKit
import CoreLocation
import Combine
import UniformTypeIdentifiers
import FirebaseAuth

// MARK: - Post Location Model (for location selection)

struct PostLocation: Identifiable {
    let id = UUID()
    var name: String
    var coordinate: CLLocationCoordinate2D
}

// MARK: - Collapsible Section

struct CollapsibleSection<Content: View>: View {
    let title: String
    let icon: String
    let iconColor: Color
    @Binding var isExpanded: Bool
    var isRequired: Bool = false
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        VStack(spacing: 0) {
            // Header button
            Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    isExpanded.toggle()
                }
            }) {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.system(size: 18))
                        .foregroundColor(iconColor)
                    
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    if isRequired {
                        Text("*")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.red)
                    }
                    
                    Spacer()
                    
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding(20)
                .background(Color(.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Content
            if isExpanded {
                content()
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .padding(.top, 8)
            }
        }
    }
}

// MARK: - Create Post View

struct CreatePostView: View {
    @ObservedObject var postsStore: UserPostsStore
    @EnvironmentObject var authViewModel: AuthViewModel
    var onPostComplete: () -> Void
    var initialLocation: PostLocation? = nil
    
    @StateObject private var viewModel = CreatePostViewModel()
    @State private var showingImagePicker = false
    @State private var showingCamera = false
    @State private var showingFilePicker = false
    @State private var showingLocationSearch = false
    @State private var showingMapPicker = false
    @State private var showingSuccessAlert = false
    @State private var showingErrorAlert = false
    @State private var errorMessage = ""
    @State private var locationDirections = "" // How to get there text
    
    // Expanded states for each section
    @State private var isPhotoExpanded = true
    @State private var isLocationExpanded = true
    @State private var isCaptionExpanded = false
    @State private var isDetailsExpanded = false
    @State private var isSpecificDetailsExpanded = false
    @State private var isWhenToGoExpanded = false
    @State private var isPhotographyTipsExpanded = false
    @State private var isAboutTheShotExpanded = false
    @State private var isGearUsedExpanded = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Header
                    VStack(spacing: 8) {
                        Text("Share Your Shot")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(.primary)
                        
                        Text("Help others discover amazing photo spots")
                            .font(.system(size: 15))
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 20)
                    
                    // Photo Selection
                    CollapsibleSection(
                        title: "Photo",
                        icon: "photo.fill",
                        iconColor: Color(hex: "2DD4BF"),
                        isExpanded: $isPhotoExpanded,
                        isRequired: true
                    ) {
                        PhotoSelectionCard(
                            selectedImage: viewModel.selectedImage,
                            onSelectPhoto: { showingImagePicker = true },
                            onTakePhoto: { showingCamera = true },
                            onSelectFromFiles: { showingFilePicker = true },
                            onRemovePhoto: { viewModel.selectedImage = nil }
                        )
                    }
                    
                    // How to Get There Section
                    CollapsibleSection(
                        title: "How to get there",
                        icon: "mappin.circle.fill",
                        iconColor: Color(hex: "F97316"),
                        isExpanded: $isLocationExpanded,
                        isRequired: true
                    ) {
                        HowToGetThereCard(
                            selectedLocation: viewModel.selectedLocation,
                            locationDirections: $locationDirections,
                            onSelectLocation: { showingLocationSearch = true },
                            onUseCurrentLocation: { viewModel.useCurrentLocation() },
                            onClearLocation: { 
                                viewModel.selectedLocation = nil
                                locationDirections = ""
                            }
                        )
                    }
                    
                    // Caption Input
                    CollapsibleSection(
                        title: "Caption",
                        icon: "text.bubble.fill",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isCaptionExpanded
                    ) {
                        CaptionInputCard(caption: $viewModel.caption)
                    }
                    
                    // Details Section
                    CollapsibleSection(
                        title: "Details",
                        icon: "info.circle.fill",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isDetailsExpanded
                    ) {
                        DetailsCard(
                            difficulty: $viewModel.difficulty,
                            accessType: $viewModel.accessType,
                            entryFee: $viewModel.entryFee,
                            entryFeeAmount: $viewModel.entryFeeAmount,
                            timeOfDay: $viewModel.timeOfDay
                        )
                    }
                    
                    // Specific Details Text Input
                    CollapsibleSection(
                        title: "Specific Details",
                        icon: "list.bullet.rectangle",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isSpecificDetailsExpanded
                    ) {
                        SpecificDetailsCard(specificDetails: $viewModel.specificDetails)
                    }
                    
                    // When to Go Section
                    CollapsibleSection(
                        title: "When to go",
                        icon: "calendar",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isWhenToGoExpanded
                    ) {
                        WhenToGoCard(
                            bestMonths: $viewModel.bestMonths,
                            bestTimes: $viewModel.bestTimes,
                            whenToGoNotes: $viewModel.whenToGoNotes
                        )
                    }
                    
                    // Photography Tips Section
                    CollapsibleSection(
                        title: "Photography Tips",
                        icon: "lightbulb.fill",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isPhotographyTipsExpanded
                    ) {
                        PhotographyTipsCard(photographyTips: $viewModel.photographyTips)
                    }
                    
                    // About the Shot Section
                    CollapsibleSection(
                        title: "About the Shot",
                        icon: "camera.metering.center.weighted",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isAboutTheShotExpanded
                    ) {
                        AboutTheShotCard(
                            shutterSpeed: $viewModel.shutterSpeed,
                            aperture: $viewModel.aperture,
                            iso: $viewModel.iso,
                            focalLength: $viewModel.focalLength,
                            capturedDate: $viewModel.capturedDate
                        )
                    }
                    
                    // Gear Used Section
                    CollapsibleSection(
                        title: "Gear Used",
                        icon: "camera.fill",
                        iconColor: Color(hex: "8B5CF6"),
                        isExpanded: $isGearUsedExpanded
                    ) {
                        GearUsedCard(
                            cameraBody: $viewModel.cameraBody,
                            lens: $viewModel.lens
                        )
                    }
                    
                    // Post Button
                    Button(action: {
                        submitPost()
                    }) {
                        HStack(spacing: 12) {
                            if viewModel.isSubmitting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "paperplane.fill")
                                    .font(.system(size: 18))
                                Text("Share Photo")
                                    .font(.system(size: 17, weight: .semibold))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            viewModel.canSubmit ?
                            LinearGradient(
                                colors: [Color(hex: "2DD4BF"), Color(hex: "06B6D4")],
                                startPoint: .leading,
                                endPoint: .trailing
                            ) :
                            LinearGradient(
                                colors: [Color.gray.opacity(0.4), Color.gray.opacity(0.3)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: viewModel.canSubmit ? Color(hex: "2DD4BF").opacity(0.4) : .clear, radius: 12, x: 0, y: 6)
                    }
                    .disabled(!viewModel.canSubmit || viewModel.isSubmitting)
                    .padding(.top, 8)
                    
                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingImagePicker) {
                PhotoPicker(image: $viewModel.selectedImage)
            }
            .sheet(isPresented: $showingCamera) {
                CameraView(image: $viewModel.selectedImage)
            }
            .sheet(isPresented: $showingFilePicker) {
                FilePicker(image: $viewModel.selectedImage)
            }
            .sheet(isPresented: $showingLocationSearch) {
                LocationSearchView(selectedLocation: $viewModel.selectedLocation)
            }
            .alert("Photo Shared! 🎉", isPresented: $showingSuccessAlert) {
                Button("View on Map") {
                    viewModel.resetForm()
                    onPostComplete()
                }
            } message: {
                Text("Your photo has been added to the map and is now visible to the PicTour community!")
            }
            .alert("Upload Error", isPresented: $showingErrorAlert) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
            .onAppear {
                // Set initial location if provided from map
                if let initialLocation = initialLocation {
                    viewModel.selectedLocation = initialLocation
                }
            }
        }
    }
    
    private func submitPost() {
        guard viewModel.canSubmit,
              let image = viewModel.selectedImage,
              let location = viewModel.selectedLocation else { return }
        
        // Check if user is authenticated (Firebase user or guest)
        guard let currentUser = Auth.auth().currentUser else {
            // For guest mode, we still allow posting but use a guest ID
            submitPostAsGuest(image: image, location: location)
            return
        }
        
        viewModel.isSubmitting = true
        
        Task {
            do {
                let userId = currentUser.uid
                let authorName = currentUser.displayName ?? currentUser.email ?? "Unknown User"
                
                // Generate a post ID
                let postId = UUID().uuidString
                
                // Step 1: Reverse geocode the coordinate to get a human-readable address
                let locationText = await reverseGeocodeCoordinate(location.coordinate)
                
                // Step 2: Upload image to Firebase Storage
                let imageURL = try await FirebaseStorageService.shared.uploadImage(
                    image,
                    userId: userId,
                    postId: postId
                )
                
                // Step 3: Upload post data to Firestore (including locationText and details)
                let firestorePostId = try await FirestoreService.shared.uploadPost(
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    imageURL: imageURL,
                    userId: userId,
                    authorName: authorName,
                    locationText: locationText,
                    locationDirections: locationDirections.isEmpty ? nil : locationDirections,
                    difficulty: viewModel.difficulty?.rawValue,
                    accessType: viewModel.accessType?.rawValue,
                    entryFee: viewModel.entryFee == .fee ? (viewModel.entryFeeAmount.isEmpty ? nil : viewModel.entryFeeAmount) : nil,
                    timeOfDay: viewModel.timeOfDay?.rawValue,
                    specificDetails: viewModel.specificDetails.isEmpty ? nil : viewModel.specificDetails,
                    bestMonths: viewModel.bestMonths.isEmpty ? nil : Array(viewModel.bestMonths),
                    bestTimes: viewModel.bestTimes.isEmpty ? nil : Array(viewModel.bestTimes),
                    whenToGoNotes: viewModel.whenToGoNotes.isEmpty ? nil : viewModel.whenToGoNotes,
                    photographyTips: viewModel.photographyTips.isEmpty ? nil : viewModel.photographyTips,
                    cameraBody: viewModel.cameraBody.isEmpty ? nil : viewModel.cameraBody,
                    lens: viewModel.lens.isEmpty ? nil : viewModel.lens,
                    shutterSpeed: viewModel.shutterSpeed,
                    aperture: viewModel.aperture,
                    iso: viewModel.iso,
                    focalLength: viewModel.focalLength.isEmpty ? nil : viewModel.focalLength,
                    capturedDate: viewModel.capturedDate
                )
                
                // Step 4: Create local post object with the uploaded data
                let post = UserPost(
                    id: firestorePostId,
                    image: image,
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    createdAt: Date(),
                    authorName: authorName,
                    userId: userId,
                    imageURL: imageURL,
                    locationText: locationText,
                    locationDirections: locationDirections.isEmpty ? nil : locationDirections,
                    difficulty: viewModel.difficulty?.rawValue,
                    accessType: viewModel.accessType?.rawValue,
                    entryFee: viewModel.entryFee == .fee ? (viewModel.entryFeeAmount.isEmpty ? nil : viewModel.entryFeeAmount) : nil,
                    timeOfDay: viewModel.timeOfDay?.rawValue,
                    specificDetails: viewModel.specificDetails.isEmpty ? nil : viewModel.specificDetails,
                    bestMonths: viewModel.bestMonths.isEmpty ? nil : Array(viewModel.bestMonths),
                    bestTimes: viewModel.bestTimes.isEmpty ? nil : Array(viewModel.bestTimes),
                    whenToGoNotes: viewModel.whenToGoNotes.isEmpty ? nil : viewModel.whenToGoNotes,
                    photographyTips: viewModel.photographyTips.isEmpty ? nil : viewModel.photographyTips,
                    cameraBody: viewModel.cameraBody.isEmpty ? nil : viewModel.cameraBody,
                    lens: viewModel.lens.isEmpty ? nil : viewModel.lens,
                    shutterSpeed: viewModel.shutterSpeed,
                    aperture: viewModel.aperture,
                    iso: viewModel.iso,
                    focalLength: viewModel.focalLength.isEmpty ? nil : viewModel.focalLength,
                    capturedDate: viewModel.capturedDate
                )
                
                // Step 4: Add to local store (Firestore listener will also update it)
                await MainActor.run {
                    postsStore.addPost(post)
                    viewModel.isSubmitting = false
                    showingSuccessAlert = true
                }
                
            } catch {
                await MainActor.run {
                    viewModel.isSubmitting = false
                    errorMessage = error.localizedDescription
                    showingErrorAlert = true
                    print("Error uploading post: \(error.localizedDescription)")
                }
            }
        }
    }
    
    /// Submit post as guest (still uploads to Firebase but uses guest identifier)
    private func submitPostAsGuest(image: UIImage, location: PostLocation) {
        viewModel.isSubmitting = true
        
        Task {
            do {
                // For guests, use a temporary guest ID
                let guestId = "guest_\(UUID().uuidString)"
                let postId = UUID().uuidString
                let authorName = "Guest User"
                
                // Step 1: Reverse geocode the coordinate to get a human-readable address
                let locationText = await reverseGeocodeCoordinate(location.coordinate)
                
                // Step 2: Upload image to Firebase Storage
                let imageURL = try await FirebaseStorageService.shared.uploadImage(
                    image,
                    userId: guestId,
                    postId: postId
                )
                
                // Step 3: Upload post data to Firestore (including locationText and details)
                let firestorePostId = try await FirestoreService.shared.uploadPost(
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    imageURL: imageURL,
                    userId: guestId,
                    authorName: authorName,
                    locationText: locationText,
                    locationDirections: locationDirections.isEmpty ? nil : locationDirections,
                    difficulty: viewModel.difficulty?.rawValue,
                    accessType: viewModel.accessType?.rawValue,
                    entryFee: viewModel.entryFee == .fee ? (viewModel.entryFeeAmount.isEmpty ? nil : viewModel.entryFeeAmount) : nil,
                    timeOfDay: viewModel.timeOfDay?.rawValue,
                    specificDetails: viewModel.specificDetails.isEmpty ? nil : viewModel.specificDetails,
                    bestMonths: viewModel.bestMonths.isEmpty ? nil : Array(viewModel.bestMonths),
                    bestTimes: viewModel.bestTimes.isEmpty ? nil : Array(viewModel.bestTimes),
                    whenToGoNotes: viewModel.whenToGoNotes.isEmpty ? nil : viewModel.whenToGoNotes,
                    photographyTips: viewModel.photographyTips.isEmpty ? nil : viewModel.photographyTips,
                    cameraBody: viewModel.cameraBody.isEmpty ? nil : viewModel.cameraBody,
                    lens: viewModel.lens.isEmpty ? nil : viewModel.lens,
                    shutterSpeed: viewModel.shutterSpeed,
                    aperture: viewModel.aperture,
                    iso: viewModel.iso,
                    focalLength: viewModel.focalLength.isEmpty ? nil : viewModel.focalLength,
                    capturedDate: viewModel.capturedDate
                )
                
                // Step 4: Create local post object
                let post = UserPost(
                    id: firestorePostId,
                    image: image,
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    createdAt: Date(),
                    authorName: authorName,
                    userId: guestId,
                    imageURL: imageURL,
                    locationText: locationText,
                    locationDirections: locationDirections.isEmpty ? nil : locationDirections,
                    difficulty: viewModel.difficulty?.rawValue,
                    accessType: viewModel.accessType?.rawValue,
                    entryFee: viewModel.entryFee == .fee ? (viewModel.entryFeeAmount.isEmpty ? nil : viewModel.entryFeeAmount) : nil,
                    timeOfDay: viewModel.timeOfDay?.rawValue,
                    specificDetails: viewModel.specificDetails.isEmpty ? nil : viewModel.specificDetails,
                    bestMonths: viewModel.bestMonths.isEmpty ? nil : Array(viewModel.bestMonths),
                    bestTimes: viewModel.bestTimes.isEmpty ? nil : Array(viewModel.bestTimes),
                    whenToGoNotes: viewModel.whenToGoNotes.isEmpty ? nil : viewModel.whenToGoNotes,
                    photographyTips: viewModel.photographyTips.isEmpty ? nil : viewModel.photographyTips,
                    cameraBody: viewModel.cameraBody.isEmpty ? nil : viewModel.cameraBody,
                    lens: viewModel.lens.isEmpty ? nil : viewModel.lens,
                    shutterSpeed: viewModel.shutterSpeed,
                    aperture: viewModel.aperture,
                    iso: viewModel.iso,
                    focalLength: viewModel.focalLength.isEmpty ? nil : viewModel.focalLength,
                    capturedDate: viewModel.capturedDate
                )
                
                await MainActor.run {
                    postsStore.addPost(post)
                    viewModel.isSubmitting = false
                    showingSuccessAlert = true
                }
                
            } catch {
                await MainActor.run {
                    viewModel.isSubmitting = false
                    errorMessage = error.localizedDescription
                    showingErrorAlert = true
                    print("Error uploading post: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - Photo Selection Card

struct PhotoSelectionCard: View {
    let selectedImage: UIImage?
    let onSelectPhoto: () -> Void
    let onTakePhoto: () -> Void
    let onSelectFromFiles: () -> Void
    let onRemovePhoto: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            if let image = selectedImage {
                // Selected image preview
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    
                    Button(action: onRemovePhoto) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.5), radius: 4)
                    }
                    .padding(12)
                }
            } else {
                // Empty state - selection buttons
                VStack(spacing: 16) {
                    // Dashed border area
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 48))
                            .foregroundColor(Color(hex: "2DD4BF").opacity(0.6))
                        
                        Text("Add a stunning photo")
                            .font(.system(size: 15))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(style: StrokeStyle(lineWidth: 2, dash: [8]))
                            .foregroundColor(Color(hex: "2DD4BF").opacity(0.4))
                    )
                    
                    // First row: Gallery and Camera
                    HStack(spacing: 12) {
                        Button(action: onSelectPhoto) {
                            HStack {
                                Image(systemName: "photo.stack")
                                Text("Gallery")
                            }
                            .font(.system(size: 15, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(hex: "2DD4BF").opacity(0.15))
                            .foregroundColor(Color(hex: "2DD4BF"))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        
                        Button(action: onTakePhoto) {
                            HStack {
                                Image(systemName: "camera")
                                Text("Camera")
                            }
                            .font(.system(size: 15, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(hex: "2DD4BF").opacity(0.15))
                            .foregroundColor(Color(hex: "2DD4BF"))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    
                    // Second row: Files/iCloud
                    Button(action: onSelectFromFiles) {
                        HStack {
                            Image(systemName: "folder.fill")
                            Text("Files / iCloud Drive")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "3B82F6").opacity(0.15))
                        .foregroundColor(Color(hex: "3B82F6"))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - How to Get There Card (Location with Directions)

struct HowToGetThereCard: View {
    let selectedLocation: PostLocation?
    @Binding var locationDirections: String
    let onSelectLocation: () -> Void
    let onUseCurrentLocation: () -> Void
    let onClearLocation: () -> Void
    
    @FocusState private var isDirectionsFocused: Bool
    @State private var showDirections = false
    
    var body: some View {
        VStack(spacing: 20) {
            if let location = selectedLocation {
                // Coordinates Display
                HStack(spacing: 0) {
                    // North coordinate
                    Text("N \(formatCoordinate(location.coordinate.latitude))")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    
                    Spacer()
                        .frame(width: 16)
                    
                    // East coordinate
                    Text("E \(formatCoordinate(location.coordinate.longitude))")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                
                // Directions Text Input
                VStack(alignment: .leading, spacing: 12) {
                    TextEditor(text: $locationDirections)
                        .frame(minHeight: 80, maxHeight: 120)
                        .padding(12)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .focused($isDirectionsFocused)
                        .overlay(alignment: .topLeading) {
                            if locationDirections.isEmpty && !isDirectionsFocused {
                                Text("Describe how to reach this location...")
                                    .font(.system(size: 15))
                                    .foregroundColor(.secondary.opacity(0.6))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 20)
                                    .allowsHitTesting(false)
                            }
                        }
                }
                
                // Map Preview with Directions Button
                ZStack(alignment: .bottom) {
                    Map {
                        Marker(location.name, coordinate: location.coordinate)
                            .tint(.red)
                    }
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .allowsHitTesting(false)
                    
                    // "Tap for directions" button overlay
                    Button(action: {
                        openMapsForDirections(to: location.coordinate)
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.turn.up.right.circle.fill")
                                .font(.system(size: 16))
                            Text("Tap for directions")
                                .font(.system(size: 15, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(
                            Capsule()
                                .fill(.black.opacity(0.75))
                        )
                    }
                    .padding(.bottom, 16)
                }
                
            } else {
                // Location selection buttons
                VStack(spacing: 12) {
                    Text("Select a location to share")
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                        .padding(.bottom, 4)
                    
                    Button(action: onUseCurrentLocation) {
                        HStack {
                            Image(systemName: "location.fill")
                            Text("Use Current Location")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(hex: "F97316").opacity(0.15))
                        .foregroundColor(Color(hex: "F97316"))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    
                    Button(action: onSelectLocation) {
                        HStack {
                            Image(systemName: "magnifyingglass")
                            Text("Search Location")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(.systemGray6))
                        .foregroundColor(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
    
    private func formatCoordinate(_ value: Double) -> String {
        let degrees = Int(abs(value))
        let minutes = Int((abs(value) - Double(degrees)) * 60)
        let seconds = ((abs(value) - Double(degrees)) * 60 - Double(minutes)) * 60
        return String(format: "%d° %d' %.3f\"", degrees, minutes, seconds)
    }
    
    private func openMapsForDirections(to coordinate: CLLocationCoordinate2D) {
        let mapItem = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        mapItem.name = selectedLocation?.name ?? "Destination"
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }
}

// MARK: - Location Selection Card (OLD - REPLACED)
/*
struct LocationSelectionCard: View {
    let selectedLocation: PostLocation?
    let onSelectLocation: () -> Void
    let onUseCurrentLocation: () -> Void
    let onClearLocation: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "F97316"))
                Text("Location")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
            }
            
            if let location = selectedLocation {
                // Selected location display
                HStack(spacing: 12) {
                    // Mini map preview
                    Map {
                        Marker(location.name, coordinate: location.coordinate)
                            .tint(.red)
                    }
                    .frame(width: 80, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(true)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(location.name)
                            .font(.system(size: 15, weight: .medium))
                            .lineLimit(2)
                        
                        Text(formatCoordinate(location.coordinate))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Button(action: onClearLocation) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(12)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                // Location selection buttons
                VStack(spacing: 12) {
                    Button(action: onUseCurrentLocation) {
                        HStack {
                            Image(systemName: "location.fill")
                            Text("Use Current Location")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(hex: "F97316").opacity(0.15))
                        .foregroundColor(Color(hex: "F97316"))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    
                    Button(action: onSelectLocation) {
                        HStack {
                            Image(systemName: "magnifyingglass")
                            Text("Search Location")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(.systemGray6))
                        .foregroundColor(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
    
    private func formatCoordinate(_ coord: CLLocationCoordinate2D) -> String {
        let lat = String(format: "%.4f", coord.latitude)
        let lon = String(format: "%.4f", coord.longitude)
        return "\(lat)°, \(lon)°"
    }
}
*/

// MARK: - Caption Input Card

struct CaptionInputCard: View {
    @Binding var caption: String
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()
                Text("\(caption.count)/280")
                    .font(.system(size: 13))
                    .foregroundColor(caption.count > 250 ? .orange : .secondary)
            }
            
            TextEditor(text: $caption)
                .frame(minHeight: 100, maxHeight: 150)
                .padding(12)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .focused($isFocused)
                .overlay(alignment: .topLeading) {
                    if caption.isEmpty && !isFocused {
                        Text("Describe your photo, share tips, or tell a story...")
                            .font(.system(size: 15))
                            .foregroundColor(.secondary.opacity(0.6))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                }
                .onChange(of: caption) { _, newValue in
                    if newValue.count > 280 {
                        caption = String(newValue.prefix(280))
                    }
                }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - Details Card

struct DetailsCard: View {
    @Binding var difficulty: CreatePostViewModel.Difficulty?
    @Binding var accessType: CreatePostViewModel.AccessType?
    @Binding var entryFee: CreatePostViewModel.EntryFee
    @Binding var entryFeeAmount: String
    @Binding var timeOfDay: CreatePostViewModel.TimeOfDay?
    
    @FocusState private var isFeeAmountFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            // Difficulty Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Difficulty")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primary)
                
                HStack(spacing: 12) {
                    ForEach(CreatePostViewModel.Difficulty.allCases, id: \.self) { option in
                        Button(action: {
                            difficulty = difficulty == option ? nil : option
                        }) {
                            Text(option.rawValue)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(difficulty == option ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    difficulty == option ?
                                    Color(hex: "8B5CF6") :
                                    Color(.systemGray6)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            
            // Access Type Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Access Type")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primary)
                
                HStack(spacing: 12) {
                    ForEach(CreatePostViewModel.AccessType.allCases, id: \.self) { option in
                        Button(action: {
                            accessType = accessType == option ? nil : option
                        }) {
                            Text(option.rawValue)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(accessType == option ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    accessType == option ?
                                    Color(hex: "8B5CF6") :
                                    Color(.systemGray6)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            
            // Entry Fee Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Entry Fee")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primary)
                
                HStack(spacing: 12) {
                    ForEach(CreatePostViewModel.EntryFee.allCases, id: \.self) { option in
                        Button(action: {
                            entryFee = option
                            if option == .free {
                                entryFeeAmount = ""
                            }
                        }) {
                            Text(option.rawValue)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(entryFee == option ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    entryFee == option ?
                                    Color(hex: "8B5CF6") :
                                    Color(.systemGray6)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                
                // Fee amount input (only shown if Fee is selected)
                if entryFee == .fee {
                    HStack {
                        Text("$")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.secondary)
                        
                        TextField("0.00", text: $entryFeeAmount)
                            .keyboardType(.decimalPad)
                            .focused($isFeeAmountFocused)
                            .font(.system(size: 15))
                    }
                    .padding(12)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            
            // Time of Day Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Time of Day")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primary)
                
                // Two rows of buttons
                VStack(spacing: 12) {
                    // First row: 4 options
                    HStack(spacing: 12) {
                        ForEach(Array(CreatePostViewModel.TimeOfDay.allCases.prefix(4)), id: \.self) { option in
                            Button(action: {
                                timeOfDay = timeOfDay == option ? nil : option
                            }) {
                                Text(option.rawValue)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(timeOfDay == option ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        timeOfDay == option ?
                                        Color(hex: "8B5CF6") :
                                        Color(.systemGray6)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                    
                    // Second row: 4 options
                    HStack(spacing: 12) {
                        ForEach(Array(CreatePostViewModel.TimeOfDay.allCases.suffix(4)), id: \.self) { option in
                            Button(action: {
                                timeOfDay = timeOfDay == option ? nil : option
                            }) {
                                Text(option.rawValue)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(timeOfDay == option ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        timeOfDay == option ?
                                        Color(hex: "8B5CF6") :
                                        Color(.systemGray6)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - Specific Details Card

struct SpecificDetailsCard: View {
    @Binding var specificDetails: String
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            TextEditor(text: $specificDetails)
                .frame(minHeight: 100, maxHeight: 200)
                .padding(12)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .focused($isFocused)
                .overlay(alignment: .topLeading) {
                    if specificDetails.isEmpty && !isFocused {
                        Text("Add specific details, gear suggestions, tips, or notes...")
                            .font(.system(size: 15))
                            .foregroundColor(.secondary.opacity(0.6))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - When to Go Card

struct WhenToGoCard: View {
    @Binding var bestMonths: Set<String>
    @Binding var bestTimes: Set<String>
    @Binding var whenToGoNotes: String
    @FocusState private var isNotesFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            // Best Months Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Best months")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                
                // Flexible grid for months
                let months = CreatePostViewModel.allMonths
                let rows = Array(months.chunked(into: 3))
                
                VStack(spacing: 10) {
                    ForEach(0..<rows.count, id: \.self) { rowIndex in
                        HStack(spacing: 10) {
                            ForEach(rows[rowIndex], id: \.self) { month in
                                Button(action: {
                                    if bestMonths.contains(month) {
                                        bestMonths.remove(month)
                                    } else {
                                        // If "All months" is selected, clear others; if any other is selected, remove "All months"
                                        if month == "All months" {
                                            bestMonths.removeAll()
                                            bestMonths.insert(month)
                                        } else {
                                            bestMonths.remove("All months")
                                            bestMonths.insert(month)
                                        }
                                    }
                                }) {
                                    Text(month)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(bestMonths.contains(month) ? .white : .primary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            bestMonths.contains(month) ?
                                            Color(hex: "8B5CF6") :
                                            Color(.systemGray6)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                }
            }
            
            // Best Times Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Best time")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                
                // Flexible grid for times
                let times = CreatePostViewModel.allBestTimes
                let timeRows = Array(times.chunked(into: 3))
                
                VStack(spacing: 10) {
                    ForEach(0..<timeRows.count, id: \.self) { rowIndex in
                        HStack(spacing: 10) {
                            ForEach(timeRows[rowIndex], id: \.self) { time in
                                Button(action: {
                                    if bestTimes.contains(time) {
                                        bestTimes.remove(time)
                                    } else {
                                        bestTimes.insert(time)
                                    }
                                }) {
                                    Text(time)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(bestTimes.contains(time) ? .white : .primary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            bestTimes.contains(time) ?
                                            Color(hex: "8B5CF6") :
                                            Color(.systemGray6)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                }
            }
            
            // Additional Notes Section
            VStack(alignment: .leading, spacing: 12) {
                Text("Additional notes")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                
                TextEditor(text: $whenToGoNotes)
                    .frame(minHeight: 80, maxHeight: 150)
                    .padding(12)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .focused($isNotesFocused)
                    .overlay(alignment: .topLeading) {
                        if whenToGoNotes.isEmpty && !isNotesFocused {
                            Text("Add additional information about when to visit...")
                                .font(.system(size: 15))
                                .foregroundColor(.secondary.opacity(0.6))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 20)
                                .allowsHitTesting(false)
                        }
                    }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// Extension to chunk array into groups
extension Array {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

// MARK: - Photography Tips Card

struct PhotographyTipsCard: View {
    @Binding var photographyTips: String
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            TextEditor(text: $photographyTips)
                .frame(minHeight: 120, maxHeight: 250)
                .padding(12)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .focused($isFocused)
                .overlay(alignment: .topLeading) {
                    if photographyTips.isEmpty && !isFocused {
                        Text("Share your photography tips to help others capture great shots at this location...")
                            .font(.system(size: 15))
                            .foregroundColor(.secondary.opacity(0.6))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - About the Shot Card

struct AboutTheShotCard: View {
    @Binding var shutterSpeed: String?
    @Binding var aperture: String?
    @Binding var iso: String?
    @Binding var focalLength: String
    @Binding var capturedDate: Date
    
    @State private var showShutterSpeedPicker = false
    @State private var showAperturePicker = false
    @State private var showISOPicker = false
    @State private var showDatePicker = false
    
    @FocusState private var isFocalLengthFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            // First row: Shutter Speed and Aperture
            HStack(spacing: 12) {
                // Shutter Speed
                VStack(alignment: .leading, spacing: 8) {
                    Text("Shutter Speed")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Button(action: {
                        showShutterSpeedPicker = true
                    }) {
                        HStack {
                            Text(shutterSpeed ?? "Select")
                                .font(.system(size: 17, weight: shutterSpeed == nil ? .regular : .semibold))
                                .foregroundColor(shutterSpeed == nil ? .secondary : .primary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(14)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .frame(maxWidth: .infinity)
                
                // Aperture
                VStack(alignment: .leading, spacing: 8) {
                    Text("Aperture")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Button(action: {
                        showAperturePicker = true
                    }) {
                        HStack {
                            Text(aperture ?? "Select")
                                .font(.system(size: 17, weight: aperture == nil ? .regular : .semibold))
                                .foregroundColor(aperture == nil ? .secondary : .primary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(14)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            
            // Second row: Focal Length and ISO
            HStack(spacing: 12) {
                // Focal Length
                VStack(alignment: .leading, spacing: 8) {
                    Text("Focal Length")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    HStack {
                        TextField("35", text: $focalLength)
                            .keyboardType(.numberPad)
                            .focused($isFocalLengthFocused)
                            .font(.system(size: 17, weight: .semibold))
                            .multilineTextAlignment(.leading)
                        
                        if !focalLength.isEmpty {
                            Text("mm")
                                .font(.system(size: 17))
                                .foregroundColor(.primary)
                        }
                    }
                    .padding(14)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .frame(maxWidth: .infinity)
                
                // ISO
                VStack(alignment: .leading, spacing: 8) {
                    Text("ISO")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Button(action: {
                        showISOPicker = true
                    }) {
                        HStack {
                            Text(iso ?? "Select")
                                .font(.system(size: 17, weight: iso == nil ? .regular : .semibold))
                                .foregroundColor(iso == nil ? .secondary : .primary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .padding(14)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            
            // Captured date section
            VStack(alignment: .leading, spacing: 8) {
                Text("Captured")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
                
                Button(action: {
                    showDatePicker = true
                }) {
                    HStack {
                        Text(formatCapturedDate(capturedDate))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.primary)
                        Spacer()
                        Image(systemName: "calendar")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .padding(14)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
        .sheet(isPresented: $showShutterSpeedPicker) {
            PickerSheet(
                title: "Shutter Speed",
                values: CreatePostViewModel.shutterSpeedValues,
                selectedValue: $shutterSpeed
            )
        }
        .sheet(isPresented: $showAperturePicker) {
            PickerSheet(
                title: "Aperture",
                values: CreatePostViewModel.apertureValues,
                selectedValue: $aperture
            )
        }
        .sheet(isPresented: $showISOPicker) {
            PickerSheet(
                title: "ISO",
                values: CreatePostViewModel.isoValues,
                selectedValue: $iso
            )
        }
        .sheet(isPresented: $showDatePicker) {
            DatePickerSheet(selectedDate: $capturedDate)
        }
    }
    
    private func formatCapturedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        
        let timeOfDay = Calendar.current.component(.hour, from: date)
        var timeOfDayString = ""
        
        switch timeOfDay {
        case 0..<6:
            timeOfDayString = "Early Morning"
        case 6..<12:
            timeOfDayString = "Morning"
        case 12..<14:
            timeOfDayString = "Noon"
        case 14..<17:
            timeOfDayString = "Afternoon"
        case 17..<18:
            timeOfDayString = "Late-Afternoon"
        case 18..<20:
            timeOfDayString = "Evening"
        case 20..<24:
            timeOfDayString = "Night"
        default:
            timeOfDayString = "Day"
        }
        
        return "\(timeOfDayString) on \(formatter.string(from: date))"
    }
}

// MARK: - Picker Sheet (for Shutter Speed, Aperture, ISO)

struct PickerSheet: View {
    let title: String
    let values: [String]
    @Binding var selectedValue: String?
    @Environment(\.dismiss) private var dismiss
    
    @State private var tempSelection: String?
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Clear button at top
                if selectedValue != nil {
                    HStack {
                        Spacer()
                        Button(action: {
                            selectedValue = nil
                            dismiss()
                        }) {
                            Text("Clear")
                                .font(.system(size: 15))
                                .foregroundColor(.red)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                    }
                    Divider()
                }
                
                // Picker
                Picker(title, selection: $tempSelection) {
                    ForEach(values, id: \.self) { value in
                        Text(value)
                            .font(.system(size: 20, weight: .medium))
                            .tag(value as String?)
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        selectedValue = tempSelection
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                tempSelection = selectedValue ?? values[values.count / 2]
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Date Picker Sheet

struct DatePickerSheet: View {
    @Binding var selectedDate: Date
    @Environment(\.dismiss) private var dismiss
    
    @State private var tempDate: Date
    
    init(selectedDate: Binding<Date>) {
        self._selectedDate = selectedDate
        self._tempDate = State(initialValue: selectedDate.wrappedValue)
    }
    
    var body: some View {
        NavigationStack {
            VStack {
                DatePicker(
                    "Select Date",
                    selection: $tempDate,
                    displayedComponents: [.date]
                )
                .datePickerStyle(.graphical)
                .padding()
                
                Spacer()
            }
            .navigationTitle("Captured Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        selectedDate = tempDate
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Gear Used Card

struct GearUsedCard: View {
    @Binding var cameraBody: String
    @Binding var lens: String
    @FocusState private var isCameraFocused: Bool
    @FocusState private var isLensFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            // Camera Body Input
            VStack(alignment: .leading, spacing: 8) {
                Text("Camera")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                
                HStack(spacing: 12) {
                    // Camera icon placeholder
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(.systemGray6))
                            .frame(width: 50, height: 50)
                        
                        Image(systemName: "camera.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.secondary)
                    }
                    
                    TextField("e.g., Sony A7 III, Canon EOS R5", text: $cameraBody)
                        .font(.system(size: 15))
                        .focused($isCameraFocused)
                }
                .padding(12)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            
            // Lens Input
            VStack(alignment: .leading, spacing: 8) {
                Text("Lens")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.secondary)
                
                HStack(spacing: 12) {
                    // Lens icon placeholder
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(.systemGray6))
                            .frame(width: 50, height: 50)
                        
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 20))
                            .foregroundColor(.secondary)
                    }
                    
                    TextField("e.g., Sony FE 28-70mm f/2 GM, Canon RF 85mm f/1.4L", text: $lens)
                        .font(.system(size: 15))
                        .focused($isLensFocused)
                }
                .padding(12)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

// MARK: - Photo Picker (PHPickerViewController Wrapper)

struct PhotoPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        
        init(_ parent: PhotoPicker) {
            self.parent = parent
        }
        
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }
            
            provider.loadObject(ofClass: UIImage.self) { image, _ in
                DispatchQueue.main.async {
                    self.parent.image = image as? UIImage
                }
            }
        }
    }
}

// MARK: - Camera View (UIImagePickerController Wrapper)

struct CameraView: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        
        // Check if camera is available
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            // Camera not available - dismiss immediately
            DispatchQueue.main.async {
                self.dismiss()
            }
            return picker
        }
        
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image"]
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        
        init(_ parent: CameraView) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.image = image
            }
            parent.dismiss()
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - File Picker (UIDocumentPickerViewController Wrapper)

struct FilePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let supportedTypes: [UTType] = [.image, .jpeg, .png, .heic, .heif, .gif, .webP, .tiff, .bmp]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: supportedTypes, asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: FilePicker
        
        init(_ parent: FilePicker) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                parent.dismiss()
                return
            }
            
            // Start accessing the security-scoped resource
            guard url.startAccessingSecurityScopedResource() else {
                parent.dismiss()
                return
            }
            
            defer {
                url.stopAccessingSecurityScopedResource()
            }
            
            // Load image from URL
            if let data = try? Data(contentsOf: url),
               let image = UIImage(data: data) {
                DispatchQueue.main.async {
                    self.parent.image = image
                }
            }
            
            parent.dismiss()
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.dismiss()
        }
    }
}

// MARK: - Location Search View

struct LocationSearchView: View {
    @Binding var selectedLocation: PostLocation?
    @Environment(\.dismiss) private var dismiss
    @StateObject private var searchViewModel = LocationSearchViewModel()
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Search bar
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    
                    TextField("Search for a place...", text: $searchViewModel.searchQuery)
                        .textFieldStyle(.plain)
                        .submitLabel(.search)
                }
                .padding(14)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding()
                
                Divider()
                
                // Results
                if searchViewModel.isSearching {
                    Spacer()
                    ProgressView()
                        .scaleEffect(1.2)
                    Spacer()
                } else if searchViewModel.results.isEmpty && !searchViewModel.searchQuery.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "mappin.slash")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("No locations found")
                            .font(.system(size: 17))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                } else {
                    List(searchViewModel.results) { result in
                        Button(action: {
                            selectedLocation = result
                            dismiss()
                        }) {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(Color(hex: "F97316"))
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.name)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(.primary)
                                }
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Select Location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Location Search ViewModel

@MainActor
class LocationSearchViewModel: ObservableObject {
    @Published var searchQuery = ""
    @Published var results: [PostLocation] = []
    @Published var isSearching = false
    
    private var searchTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Debounced search
        $searchQuery
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] query in
                self?.performSearch(query: query)
            }
            .store(in: &cancellables)
    }
    
    private func performSearch(query: String) {
        guard !query.isEmpty else {
            results = []
            return
        }
        
        isSearching = true
        
        searchTask?.cancel()
        searchTask = Task {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            
            let search = MKLocalSearch(request: request)
            
            do {
                let response = try await search.start()
                
                if !Task.isCancelled {
                    results = response.mapItems.compactMap { item -> PostLocation? in
                        guard let name = item.name else { return nil }
                        return PostLocation(
                            name: name,
                            coordinate: item.placemark.coordinate
                        )
                    }
                }
            } catch {
                if !Task.isCancelled {
                    results = []
                }
            }
            
            isSearching = false
        }
    }
}

// MARK: - Reverse Geocoding Helper (Modern MapKit API)

/// Helper function to reverse geocode a coordinate
func reverseGeocodeCoordinate(_ coordinate: CLLocationCoordinate2D) async -> String {
    let geocodingService = ReverseGeocodingService()
    return await geocodingService.reverseGeocode(coordinate: coordinate)
}

/// Helper to perform reverse geocoding using MKLocalSearch instead of deprecated CLGeocoder
actor ReverseGeocodingService {
    
    /// Reverse geocodes a coordinate to get a human-readable place name using MKLocalSearch
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async -> String {
        // First, try to get an address-based name (more accurate for user's actual location)
        if let addressName = await searchForAddress(coordinate: coordinate) {
            return addressName
        }
        
        // If no address found, try to find a very close POI (within 50 meters)
        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 50,
            longitudinalMeters: 50
        )
        
        let request = MKLocalSearch.Request()
        request.region = region
        request.resultTypes = [.pointOfInterest]
        
        let search = MKLocalSearch(request: request)
        
        do {
            let response = try await search.start()
            
            // Find the closest POI that's actually very close (within 50 meters)
            if let closestItem = response.mapItems.min(by: { item1, item2 in
                let dist1 = distance(from: coordinate, to: item1.placemark.coordinate)
                let dist2 = distance(from: coordinate, to: item2.placemark.coordinate)
                return dist1 < dist2
            }) {
                let distanceToPOI = distance(from: coordinate, to: closestItem.placemark.coordinate)
                
                // Only use POI name if it's very close (within 50 meters)
                if distanceToPOI <= 50, let name = closestItem.name, !name.isEmpty {
                    return name
                }
            }
            
            // Fallback: format coordinate as name
            return formatCoordinateAsName(coordinate)
            
        } catch {
            // Fallback to coordinate-based name
            return formatCoordinateAsName(coordinate)
        }
    }
    
    /// Search for address using MKLocalSearch with address result type
    private func searchForAddress(coordinate: CLLocationCoordinate2D) async -> String? {
        // Use CLGeocoder for more accurate reverse geocoding
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let geocoder = CLGeocoder()
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            
            guard let placemark = placemarks.first else {
                return nil
            }
            
            // Build a meaningful location name from placemark components
            var components: [String] = []
            
            // Prefer subThoroughfare + thoroughfare (street address)
            if let subThoroughfare = placemark.subThoroughfare, let thoroughfare = placemark.thoroughfare {
                components.append("\(subThoroughfare) \(thoroughfare)")
            } else if let thoroughfare = placemark.thoroughfare {
                components.append(thoroughfare)
            }
            
            // Add locality (city) if available
            if let locality = placemark.locality {
                components.append(locality)
            } else if let subLocality = placemark.subLocality {
                components.append(subLocality)
            }
            
            // Add administrative area (state) if available
            if let administrativeArea = placemark.administrativeArea {
                components.append(administrativeArea)
            }
            
            // If we have components, return them
            if !components.isEmpty {
                return components.joined(separator: ", ")
            }
            
            // Fallback: use name if available
            if let name = placemark.name, !name.isEmpty {
                return name
            }
            
            // Last resort: use areasOfInterest
            if let areasOfInterest = placemark.areasOfInterest?.first, !areasOfInterest.isEmpty {
                return areasOfInterest
            }
            
            return nil
        } catch {
            // If CLGeocoder fails, try MKLocalSearch as fallback
            return await searchForAddressWithMapKit(coordinate: coordinate)
        }
    }
    
    /// Fallback address search using MKLocalSearch
    private func searchForAddressWithMapKit(coordinate: CLLocationCoordinate2D) async -> String? {
        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 50,
            longitudinalMeters: 50
        )
        
        let request = MKLocalSearch.Request()
        request.region = region
        request.resultTypes = .address
        
        let search = MKLocalSearch(request: request)
        
        do {
            let response = try await search.start()
            if let firstItem = response.mapItems.first {
                let placemark = firstItem.placemark
                
                // Build from components
                var components: [String] = []
                if let thoroughfare = placemark.thoroughfare {
                    components.append(thoroughfare)
                }
                if let locality = placemark.locality {
                    components.append(locality)
                }
                if let administrativeArea = placemark.administrativeArea {
                    components.append(administrativeArea)
                }
                
                if !components.isEmpty {
                    return components.joined(separator: ", ")
                }
                
                if let name = placemark.name, !name.isEmpty {
                    return name
                }
            }
        } catch {
            // Silently fail
        }
        
        return nil
    }
    
    /// Calculate distance between two coordinates
    private func distance(from coord1: CLLocationCoordinate2D, to coord2: CLLocationCoordinate2D) -> CLLocationDistance {
        let loc1 = CLLocation(latitude: coord1.latitude, longitude: coord1.longitude)
        let loc2 = CLLocation(latitude: coord2.latitude, longitude: coord2.longitude)
        return loc1.distance(from: loc2)
    }
    
    /// Format coordinate as a readable name (fallback)
    private func formatCoordinateAsName(_ coordinate: CLLocationCoordinate2D) -> String {
        let lat = String(format: "%.4f", coordinate.latitude)
        let lon = String(format: "%.4f", coordinate.longitude)
        return "Location (\(lat)°, \(lon)°)"
    }
}

// MARK: - Create Post ViewModel

@MainActor
class CreatePostViewModel: ObservableObject {
    @Published var selectedImage: UIImage?
    @Published var selectedLocation: PostLocation?
    @Published var caption: String = ""
    @Published var isSubmitting = false
    
    // Details section
    @Published var difficulty: Difficulty? = nil
    @Published var accessType: AccessType? = nil
    @Published var entryFee: EntryFee = .free
    @Published var entryFeeAmount: String = ""
    @Published var timeOfDay: TimeOfDay? = nil
    @Published var specificDetails: String = ""
    
    // When to go section
    @Published var bestMonths: Set<String> = []
    @Published var bestTimes: Set<String> = []
    @Published var whenToGoNotes: String = ""
    
    // Photography Tips section
    @Published var photographyTips: String = ""
    
    // Gear Used section
    @Published var cameraBody: String = ""
    @Published var lens: String = ""
    
    // About the Shot section
    @Published var shutterSpeed: String? = nil
    @Published var aperture: String? = nil
    @Published var iso: String? = nil
    @Published var focalLength: String = ""
    @Published var capturedDate: Date = Date()
    
    enum Difficulty: String, CaseIterable {
        case easy = "Easy"
        case moderate = "Moderate"
        case hard = "Hard"
    }
    
    enum AccessType: String, CaseIterable {
        case `public` = "Public"
        case `private` = "Private"
    }
    
    enum EntryFee: String, CaseIterable {
        case free = "Free"
        case fee = "Fee"
    }
    
    enum TimeOfDay: String, CaseIterable {
        case sunrise = "Sunrise"
        case morning = "Morning"
        case noon = "Noon"
        case afternoon = "Afternoon"
        case goldenHour = "Golden Hour"
        case sunset = "Sunset"
        case blueHour = "Blue Hour"
        case nightTime = "Night Time"
    }
    
    static let allMonths = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December", "All months"]
    
    static let allBestTimes = ["Sunrise", "Morning", "Late morning", "Noon", "Early afternoon", "Late afternoon", "Golden Hour", "Sunset", "Blue Hour", "Night Time"]
    
    // Camera settings values
    static let shutterSpeedValues = [
        "30\"", "25\"", "20\"", "15\"", "13\"", "10\"", "8\"", "6\"", "5\"", "4\"", "3\"", "2.5\"", "2\"", "1.6\"", "1.3\"", "1\"", 
        "0.8\"", "0.6\"", "0.5\"", "0.4\"", "0.3\"", "1/4", "1/5", "1/6", "1/8", "1/10", "1/13", "1/15", "1/20", "1/25", "1/30",
        "1/40", "1/50", "1/60", "1/80", "1/100", "1/125", "1/160", "1/200", "1/250", "1/320", "1/400", "1/500", "1/640", "1/800",
        "1/1000", "1/1250", "1/1600", "1/2000", "1/2500", "1/3200", "1/4000", "1/5000", "1/6400", "1/8000"
    ]
    
    static let apertureValues = [
        "f/1.0", "f/1.1", "f/1.2", "f/1.4", "f/1.6", "f/1.8", "f/2.0", "f/2.2", "f/2.5", "f/2.8", "f/3.2", "f/3.5", "f/4.0",
        "f/4.5", "f/5.0", "f/5.6", "f/6.3", "f/7.1", "f/8.0", "f/9.0", "f/10", "f/11", "f/13", "f/14", "f/16", "f/18", "f/20", "f/22"
    ]
    
    static let isoValues = [
        "50", "64", "80", "100", "125", "160", "200", "250", "320", "400", "500", "640", "800", "1000", "1250", "1600",
        "2000", "2500", "3200", "4000", "5000", "6400", "8000", "10000", "12800", "16000", "20000", "25600", "32000",
        "51200", "102400", "204800", "409600"
    ]
    
    private let locationManager = CLLocationManager()
    private let geocodingService = ReverseGeocodingService()
    
    var canSubmit: Bool {
        selectedImage != nil && selectedLocation != nil
    }
    
    func useCurrentLocation() {
        locationManager.requestWhenInUseAuthorization()
        
        if let location = locationManager.location {
            let coordinate = location.coordinate
            
            // Use modern MapKit-based reverse geocoding
            Task {
                let placeName = await geocodingService.reverseGeocode(coordinate: coordinate)
                
                await MainActor.run {
                    self.selectedLocation = PostLocation(
                        name: placeName,
                        coordinate: coordinate
                    )
                }
            }
        } else {
            // Location not available - don't set a default
            // User must manually select a location
            print("Location not available - user must select a location manually")
        }
    }
    
    func resetForm() {
        selectedImage = nil
        selectedLocation = nil
        caption = ""
        difficulty = nil
        accessType = nil
        entryFee = .free
        entryFeeAmount = ""
        timeOfDay = nil
        specificDetails = ""
        bestMonths = []
        bestTimes = []
        whenToGoNotes = ""
        photographyTips = ""
        cameraBody = ""
        lens = ""
        shutterSpeed = nil
        aperture = nil
        iso = nil
        focalLength = ""
        capturedDate = Date()
    }
}

// MARK: - Preview

#Preview {
    CreatePostView(postsStore: UserPostsStore.shared, onPostComplete: {})
        .environmentObject(AuthViewModel())
}
