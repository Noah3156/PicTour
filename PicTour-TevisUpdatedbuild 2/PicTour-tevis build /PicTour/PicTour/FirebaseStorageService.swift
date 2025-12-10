//
//  FirebaseStorageService.swift
//  PicTour
//
//  Service for uploading images to Firebase Storage
//

import Foundation
import UIKit
import FirebaseStorage
import FirebaseAuth

class FirebaseStorageService {
    static let shared = FirebaseStorageService()
    private let storage = Storage.storage()
    
    private init() {}
    
    /// Upload an image to Firebase Storage and return the download URL
    /// - Parameters:
    ///   - image: The UIImage to upload
    ///   - userId: The user ID who owns the image
    ///   - postId: The post ID this image belongs to
    /// - Returns: The download URL string of the uploaded image
    func uploadImage(_ image: UIImage, userId: String, postId: String) async throws -> String {
        // Compress the image to reduce upload size (max 2MB)
        guard let imageData = compressImage(image, maxSizeMB: 2.0) else {
            throw NSError(domain: "FirebaseStorageService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to compress image"])
        }
        
        // Create a unique filename
        let timestamp = Int(Date().timeIntervalSince1970 * 1000)
        let filename = "posts/\(userId)/\(postId)_\(timestamp).jpg"
        
        // Get reference to the storage location
        let storageRef = storage.reference().child(filename)
        
        // Set metadata
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.customMetadata = [
            "userId": userId,
            "postId": postId,
            "uploadedAt": String(timestamp)
        ]
        
        // Upload the image
        return try await withCheckedThrowingContinuation { continuation in
            storageRef.putData(imageData, metadata: metadata) { metadata, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                
                // Get the download URL
                storageRef.downloadURL { url, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                        return
                    }
                    
                    guard let downloadURL = url else {
                        continuation.resume(throwing: NSError(domain: "FirebaseStorageService", code: -2, userInfo: [NSLocalizedDescriptionKey: "Failed to get download URL"]))
                        return
                    }
                    
                    continuation.resume(returning: downloadURL.absoluteString)
                }
            }
        }
    }
    
    /// Compress an image to reduce file size
    /// - Parameters:
    ///   - image: The image to compress
    ///   - maxSizeMB: Maximum file size in megabytes
    /// - Returns: Compressed image data, or nil if compression fails
    private func compressImage(_ image: UIImage, maxSizeMB: Double) -> Data? {
        let maxBytes = Int(maxSizeMB * 1024 * 1024)
        var compression: CGFloat = 0.8
        var imageData = image.jpegData(compressionQuality: compression)
        
        // Reduce quality until we're under the size limit or reach minimum quality
        while let data = imageData, data.count > maxBytes && compression > 0.1 {
            compression -= 0.1
            imageData = image.jpegData(compressionQuality: compression)
        }
        
        // If still too large, resize the image
        if let data = imageData, data.count > maxBytes {
            let maxDimension: CGFloat = 1920 // Max width or height
            if image.size.width > maxDimension || image.size.height > maxDimension {
                let scaledImage = resizeImage(image, maxDimension: maxDimension)
                return scaledImage?.jpegData(compressionQuality: 0.7)
            }
        }
        
        return imageData
    }
    
    /// Resize an image to fit within a maximum dimension
    /// - Parameters:
    ///   - image: The image to resize
    ///   - maxDimension: Maximum width or height
    /// - Returns: Resized image, or nil if resize fails
    private func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage? {
        let size = image.size
        
        var newSize: CGSize
        if size.width > size.height {
            let ratio = maxDimension / size.width
            newSize = CGSize(width: maxDimension, height: size.height * ratio)
        } else {
            let ratio = maxDimension / size.height
            newSize = CGSize(width: size.width * ratio, height: maxDimension)
        }
        
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: newSize))
        let resizedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return resizedImage
    }
    
    /// Delete an image from Firebase Storage
    /// - Parameter imageURL: The download URL of the image to delete
    func deleteImage(imageURL: String) async throws {
        guard let url = URL(string: imageURL) else {
            throw NSError(domain: "FirebaseStorageService", code: -3, userInfo: [NSLocalizedDescriptionKey: "Invalid image URL"])
        }
        
        let storageRef = storage.reference(forURL: imageURL)
        
        try await storageRef.delete()
    }
}

