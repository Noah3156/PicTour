//
//  UserPostsStore.swift
//  PicTour
//
//  Shared store for user-created posts that appear on the map
//

import SwiftUI
import Combine
import CoreLocation
import FirebaseFirestore

// MARK: - User Post Model

struct UserPost: Identifiable, Equatable {
    let id: String // Firestore document ID
    let image: UIImage? // Optional for posts loaded from Firebase (imageURL used instead)
    let imageURL: String? // URL from Firebase Storage
    let caption: String
    let locationName: String
    let coordinate: CLLocationCoordinate2D
    let createdAt: Date
    let authorName: String
    let userId: String
    
    // Initializer for creating new posts (with UIImage)
    init(id: String = UUID().uuidString, image: UIImage?, caption: String, locationName: String, coordinate: CLLocationCoordinate2D, createdAt: Date = Date(), authorName: String, userId: String, imageURL: String? = nil) {
        self.id = id
        self.image = image
        self.imageURL = imageURL
        self.caption = caption
        self.locationName = locationName
        self.coordinate = coordinate
        self.createdAt = createdAt
        self.authorName = authorName
        self.userId = userId
    }
    
    // Initializer for posts loaded from Firestore (with imageURL)
    init?(fromFirestore data: [String: Any]) {
        guard let id = data["id"] as? String,
              let caption = data["caption"] as? String,
              let locationName = data["locationName"] as? String,
              let latitude = data["latitude"] as? Double,
              let longitude = data["longitude"] as? Double,
              let userId = data["userId"] as? String,
              let authorName = data["authorName"] as? String else {
            return nil
        }
        
        self.id = id
        self.imageURL = data["imageURL"] as? String
        self.image = nil // Will be loaded separately if needed
        self.caption = caption
        self.locationName = locationName
        self.coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        self.userId = userId
        self.authorName = authorName
        
        // Parse createdAt timestamp
        if let timestamp = data["createdAt"] as? Timestamp {
            self.createdAt = timestamp.dateValue()
        } else {
            self.createdAt = Date()
        }
    }
    
    static func == (lhs: UserPost, rhs: UserPost) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Shared Posts Store

class UserPostsStore: ObservableObject {
    static let shared = UserPostsStore()
    
    @Published var posts: [UserPost] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let firestoreService = FirestoreService.shared
    private var postsListener: ListenerRegistration?
    
    private init() {
        // Start listening to posts in real-time
        startListeningToPosts()
    }
    
    deinit {
        postsListener?.remove()
    }
    
    /// Start listening to posts from Firestore in real-time
    func startListeningToPosts() {
        postsListener = firestoreService.listenToPosts { [weak self] firestorePosts in
            Task { @MainActor in
                self?.updatePostsFromFirestore(firestorePosts)
            }
        }
    }
    
    /// Update posts from Firestore data
    @MainActor
    private func updatePostsFromFirestore(_ firestorePosts: [[String: Any]]) {
        var updatedPosts: [UserPost] = []
        
        for postData in firestorePosts {
            if let post = UserPost(fromFirestore: postData) {
                // Check if we already have this post with a local image
                if let existingPost = posts.first(where: { $0.id == post.id }), existingPost.image != nil {
                    // Keep the local image version
                    updatedPosts.append(existingPost)
                } else {
                    updatedPosts.append(post)
                }
            }
        }
        
        self.posts = updatedPosts
    }
    
    /// Add a post locally (typically used after uploading to Firebase)
    @MainActor
    func addPost(_ post: UserPost) {
        // Check if post already exists
        if !posts.contains(where: { $0.id == post.id }) {
            posts.insert(post, at: 0)
            print("📍 New post added to map: \(post.locationName)")
        } else {
            // Update existing post
            if let index = posts.firstIndex(where: { $0.id == post.id }) {
                posts[index] = post
            }
        }
    }
    
    /// Remove a post locally and from Firebase
    @MainActor
    func removePost(_ post: UserPost) {
        posts.removeAll { $0.id == post.id }
        
        // Also delete from Firebase
        Task {
            do {
                try await firestoreService.deletePost(postId: post.id)
                
                // If there's an image URL, delete from Storage
                if let imageURL = post.imageURL {
                    try await FirebaseStorageService.shared.deleteImage(imageURL: imageURL)
                }
            } catch {
                print("Error deleting post: \(error.localizedDescription)")
            }
        }
    }
    
    /// Fetch all posts from Firestore
    func fetchPosts() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        
        do {
            let firestorePosts = try await firestoreService.fetchAllPosts()
            
            await MainActor.run {
                updatePostsFromFirestore(firestorePosts)
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
                print("Error fetching posts: \(error.localizedDescription)")
            }
        }
    }
    
    /// Fetch posts for a specific user
    func fetchUserPosts(userId: String) async -> [UserPost] {
        do {
            let firestorePosts = try await firestoreService.fetchUserPosts(userId: userId)
            return firestorePosts.compactMap { UserPost(fromFirestore: $0) }
        } catch {
            print("Error fetching user posts: \(error.localizedDescription)")
            return []
        }
    }
}

// MARK: - Saved Posts Store

class SavedPostsStore: ObservableObject {
    static let shared = SavedPostsStore()
    
    @Published var savedPosts: [String] = [] // Store post IDs
    
    private init() {
        loadSavedPosts()
    }
    
    func isSaved(postId: String) -> Bool {
        savedPosts.contains(postId)
    }
    
    func toggleSave(postId: String) {
        DispatchQueue.main.async {
            if let index = self.savedPosts.firstIndex(of: postId) {
                self.savedPosts.remove(at: index)
            } else {
                self.savedPosts.append(postId)
            }
            self.saveSavedPosts()
        }
    }
    
    private func saveSavedPosts() {
        UserDefaults.standard.set(savedPosts, forKey: "PicTourSavedPosts")
    }
    
    private func loadSavedPosts() {
        savedPosts = UserDefaults.standard.stringArray(forKey: "PicTourSavedPosts") ?? []
    }
}
