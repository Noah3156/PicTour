//
//  FirestoreService.swift
//  PicTour
//
//  Service for uploading and fetching posts from Firestore
//

import Foundation
import FirebaseFirestore
import FirebaseAuth
import CoreLocation

class FirestoreService {
    static let shared = FirestoreService()
    private let db = Firestore.firestore()
    private let postsCollection = "posts"
    private let usersCollection = "users"
    
    private init() {}
    
    // MARK: - Post Operations
    
    /// Upload a post to Firestore
    /// - Parameters:
    ///   - post: The post data to upload
    ///   - userId: The user ID who created the post
    /// - Returns: The document ID of the created post
    func uploadPost(
        caption: String,
        locationName: String,
        coordinate: CLLocationCoordinate2D,
        imageURL: String,
        userId: String,
        authorName: String,
        locationText: String? = nil,
        locationDirections: String? = nil,
        difficulty: String? = nil,
        accessType: String? = nil,
        entryFee: String? = nil,
        timeOfDay: String? = nil,
        specificDetails: String? = nil,
        bestMonths: [String]? = nil,
        bestTimes: [String]? = nil,
        whenToGoNotes: String? = nil,
        photographyTips: String? = nil,
        cameraBody: String? = nil,
        lens: String? = nil,
        shutterSpeed: String? = nil,
        aperture: String? = nil,
        iso: String? = nil,
        focalLength: String? = nil,
        capturedDate: Date = Date()
    ) async throws -> String {
        var postData: [String: Any] = [
            "caption": caption,
            "locationName": locationName,
            "latitude": coordinate.latitude,
            "longitude": coordinate.longitude,
            "imageURL": imageURL,
            "userId": userId,
            "authorName": authorName,
            "createdAt": Timestamp(date: Date()),
            "updatedAt": Timestamp(date: Date())
        ]
        
        // Add locationText if provided (human-readable address from reverse geocoding)
        if let locationText = locationText {
            postData["locationText"] = locationText
        }
        
        // Add locationDirections if provided (user's "how to get there" instructions)
        if let locationDirections = locationDirections, !locationDirections.isEmpty {
            postData["locationDirections"] = locationDirections
        }
        
        // Add detail fields if provided
        if let difficulty = difficulty {
            postData["difficulty"] = difficulty
        }
        
        if let accessType = accessType {
            postData["accessType"] = accessType
        }
        
        if let entryFee = entryFee {
            postData["entryFee"] = entryFee
        }
        
        if let timeOfDay = timeOfDay {
            postData["timeOfDay"] = timeOfDay
        }
        
        if let specificDetails = specificDetails {
            postData["specificDetails"] = specificDetails
        }
        
        if let bestMonths = bestMonths, !bestMonths.isEmpty {
            postData["bestMonths"] = bestMonths
        }
        
        if let bestTimes = bestTimes, !bestTimes.isEmpty {
            postData["bestTimes"] = bestTimes
        }
        
        if let whenToGoNotes = whenToGoNotes {
            postData["whenToGoNotes"] = whenToGoNotes
        }
        
        if let photographyTips = photographyTips {
            postData["photographyTips"] = photographyTips
        }
        
        if let cameraBody = cameraBody {
            postData["cameraBody"] = cameraBody
        }
        
        if let lens = lens {
            postData["lens"] = lens
        }
        
        // Add camera settings if provided
        if let shutterSpeed = shutterSpeed {
            postData["shutterSpeed"] = shutterSpeed
        }
        
        if let aperture = aperture {
            postData["aperture"] = aperture
        }
        
        if let iso = iso {
            postData["iso"] = iso
        }
        
        if let focalLength = focalLength {
            postData["focalLength"] = focalLength
        }
        
        // Always add capturedDate
        postData["capturedDate"] = Timestamp(date: capturedDate)
        
        print("🔥 Firestore: Saving post with lat: \(coordinate.latitude), lon: \(coordinate.longitude)")
        print("🔥 Location name: \(locationName)")
        
        let docRef = try await db.collection(postsCollection).addDocument(data: postData)
        print("🔥 Firestore: Post saved with ID: \(docRef.documentID)")
        return docRef.documentID
    }
    
    /// Fetch all posts from Firestore
    /// - Returns: Array of post dictionaries
    func fetchAllPosts() async throws -> [[String: Any]] {
        let snapshot = try await db.collection(postsCollection)
            .order(by: "createdAt", descending: true)
            .getDocuments()
        
        return snapshot.documents.map { document in
            var data = document.data()
            data["id"] = document.documentID
            return data
        }
    }
    
    /// Fetch posts for a specific user
    /// - Parameter userId: The user ID
    /// - Returns: Array of post dictionaries
    func fetchUserPosts(userId: String) async throws -> [[String: Any]] {
        let snapshot = try await db.collection(postsCollection)
            .whereField("userId", isEqualTo: userId)
            .order(by: "createdAt", descending: true)
            .getDocuments()
        
        return snapshot.documents.map { document in
            var data = document.data()
            data["id"] = document.documentID
            return data
        }
    }
    
    /// Delete a post from Firestore
    /// - Parameter postId: The document ID of the post to delete
    func deletePost(postId: String) async throws {
        try await db.collection(postsCollection).document(postId).delete()
    }
    
    /// Update a post in Firestore
    /// - Parameters:
    ///   - postId: The document ID of the post
    ///   - data: Dictionary of fields to update
    func updatePost(postId: String, data: [String: Any]) async throws {
        var updateData = data
        updateData["updatedAt"] = Timestamp(date: Date())
        try await db.collection(postsCollection).document(postId).updateData(updateData)
    }
    
    // MARK: - User Operations
    
    /// Create or update a user document in Firestore
    /// - Parameters:
    ///   - userId: The user ID
    ///   - email: The user's email
    ///   - name: The user's display name
    func createOrUpdateUser(userId: String, email: String, name: String) async throws {
        let userData: [String: Any] = [
            "email": email,
            "displayName": name,
            "updatedAt": Timestamp(date: Date())
        ]
        
        try await db.collection(usersCollection).document(userId).setData(userData, merge: true)
    }
    
    /// Fetch user document from Firestore
    /// - Parameter userId: The user ID
    /// - Returns: User data dictionary, or nil if not found
    func fetchUser(userId: String) async throws -> [String: Any]? {
        let doc = try await db.collection(usersCollection).document(userId).getDocument()
        
        guard doc.exists else {
            return nil
        }
        
        var data = doc.data() ?? [:]
        data["id"] = doc.documentID
        return data
    }
    
    // MARK: - Real-time Listeners
    
    /// Listen to all posts in real-time
    /// - Parameter completion: Callback with array of post dictionaries
    /// - Returns: Listener registration object
    func listenToPosts(completion: @escaping ([[String: Any]]) -> Void) -> ListenerRegistration {
        return db.collection(postsCollection)
            .order(by: "createdAt", descending: true)
            .addSnapshotListener { snapshot, error in
                guard let documents = snapshot?.documents else {
                    print("Error fetching posts: \(error?.localizedDescription ?? "Unknown error")")
                    completion([])
                    return
                }
                
                let posts = documents.map { document in
                    var data = document.data()
                    data["id"] = document.documentID
                    return data
                }
                
                completion(posts)
            }
    }
}

