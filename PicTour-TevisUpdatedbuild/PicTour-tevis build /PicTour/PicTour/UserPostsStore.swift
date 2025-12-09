//
//  UserPostsStore.swift
//  PicTour
//
//  Shared store for user-created posts that appear on the map
//

import SwiftUI
import Combine
import CoreLocation

// MARK: - User Post Model

struct UserPost: Identifiable, Equatable {
    let id = UUID()
    let image: UIImage
    let caption: String
    let locationName: String
    let coordinate: CLLocationCoordinate2D
    let createdAt: Date
    let authorName: String
    
    static func == (lhs: UserPost, rhs: UserPost) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Shared Posts Store

class UserPostsStore: ObservableObject {
    static let shared = UserPostsStore()
    
    @Published var posts: [UserPost] = []
    
    private init() {}
    
    func addPost(_ post: UserPost) {
        DispatchQueue.main.async {
            self.posts.insert(post, at: 0)
            print("📍 New post added to map: \(post.locationName)")
        }
    }
    
    func removePost(_ post: UserPost) {
        DispatchQueue.main.async {
            self.posts.removeAll { $0.id == post.id }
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
