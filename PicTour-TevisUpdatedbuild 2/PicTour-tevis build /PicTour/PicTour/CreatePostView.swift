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

// MARK: - Create Post View

struct CreatePostView: View {
    @ObservedObject var postsStore: UserPostsStore
    @EnvironmentObject var authViewModel: AuthViewModel
    var onPostComplete: () -> Void
    
    @StateObject private var viewModel = CreatePostViewModel()
    @State private var showingImagePicker = false
    @State private var showingCamera = false
    @State private var showingFilePicker = false
    @State private var showingLocationSearch = false
    @State private var showingSuccessAlert = false
    @State private var showingErrorAlert = false
    @State private var errorMessage = ""
    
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
                    PhotoSelectionCard(
                        selectedImage: viewModel.selectedImage,
                        onSelectPhoto: { showingImagePicker = true },
                        onTakePhoto: { showingCamera = true },
                        onSelectFromFiles: { showingFilePicker = true },
                        onRemovePhoto: { viewModel.selectedImage = nil }
                    )
                    
                    // Location Selection
                    LocationSelectionCard(
                        selectedLocation: viewModel.selectedLocation,
                        onSelectLocation: { showingLocationSearch = true },
                        onUseCurrentLocation: { viewModel.useCurrentLocation() },
                        onClearLocation: { viewModel.selectedLocation = nil }
                    )
                    
                    // Caption Input
                    CaptionInputCard(caption: $viewModel.caption)
                    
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
                
                // Step 1: Upload image to Firebase Storage
                let imageURL = try await FirebaseStorageService.shared.uploadImage(
                    image,
                    userId: userId,
                    postId: postId
                )
                
                // Step 2: Upload post data to Firestore
                let firestorePostId = try await FirestoreService.shared.uploadPost(
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    imageURL: imageURL,
                    userId: userId,
                    authorName: authorName
                )
                
                // Step 3: Create local post object with the uploaded data
                let post = UserPost(
                    id: firestorePostId,
                    image: image,
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    createdAt: Date(),
                    authorName: authorName,
                    userId: userId,
                    imageURL: imageURL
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
                
                // Step 1: Upload image to Firebase Storage
                let imageURL = try await FirebaseStorageService.shared.uploadImage(
                    image,
                    userId: guestId,
                    postId: postId
                )
                
                // Step 2: Upload post data to Firestore
                let firestorePostId = try await FirestoreService.shared.uploadPost(
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    imageURL: imageURL,
                    userId: guestId,
                    authorName: authorName
                )
                
                // Step 3: Create local post object
                let post = UserPost(
                    id: firestorePostId,
                    image: image,
                    caption: viewModel.caption,
                    locationName: location.name,
                    coordinate: location.coordinate,
                    createdAt: Date(),
                    authorName: authorName,
                    userId: guestId,
                    imageURL: imageURL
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
            HStack {
                Image(systemName: "photo.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "2DD4BF"))
                Text("Photo")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
            }
            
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

// MARK: - Location Selection Card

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

// MARK: - Caption Input Card

struct CaptionInputCard: View {
    @Binding var caption: String
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "8B5CF6"))
                Text("Caption")
                    .font(.system(size: 17, weight: .semibold))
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

/// Helper to perform reverse geocoding using MKLocalSearch instead of deprecated CLGeocoder
actor ReverseGeocodingService {
    
    /// Reverse geocodes a coordinate to get a human-readable place name using MKLocalSearch
    func reverseGeocode(coordinate: CLLocationCoordinate2D) async -> String {
        // Create a small region around the coordinate
        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 100,
            longitudinalMeters: 100
        )
        
        // Use MKLocalSearch to find nearby points of interest
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "point of interest"
        request.region = region
        request.resultTypes = [.pointOfInterest, .address]
        
        let search = MKLocalSearch(request: request)
        
        do {
            let response = try await search.start()
            
            // Try to find the closest result to our coordinate
            if let closestItem = response.mapItems.min(by: { item1, item2 in
                let dist1 = distance(from: coordinate, to: item1.placemark.coordinate)
                let dist2 = distance(from: coordinate, to: item2.placemark.coordinate)
                return dist1 < dist2
            }) {
                // Return the name if available, otherwise try to build from address components
                if let name = closestItem.name, !name.isEmpty {
                    return name
                }
            }
            
            // Fallback: try a general address search
            return await searchForAddress(coordinate: coordinate) ?? formatCoordinateAsName(coordinate)
            
        } catch {
            // Fallback to coordinate-based name
            return formatCoordinateAsName(coordinate)
        }
    }
    
    /// Search for address using MKLocalSearch with address result type
    private func searchForAddress(coordinate: CLLocationCoordinate2D) async -> String? {
        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 50,
            longitudinalMeters: 50
        )
        
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "" // Empty query for nearby search
        request.region = region
        request.resultTypes = .address
        
        let search = MKLocalSearch(request: request)
        
        do {
            let response = try await search.start()
            if let firstItem = response.mapItems.first {
                // Build address from placemark components
                let placemark = firstItem.placemark
                
                // Try to get a meaningful name from address components
                if let name = placemark.name, !name.isEmpty {
                    return name
                }
                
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
            }
        } catch {
            // Silently fail and return nil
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
            // Default to San Francisco if location not available
            selectedLocation = PostLocation(
                name: "Current Location",
                coordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
            )
        }
    }
    
    func resetForm() {
        selectedImage = nil
        selectedLocation = nil
        caption = ""
    }
}

// MARK: - Preview

#Preview {
    CreatePostView(postsStore: UserPostsStore.shared, onPostComplete: {})
        .environmentObject(AuthViewModel())
}
