import UIKit
import FirebaseStorage

final class ImageUploadService {
    private let storageRef = Storage.storage().reference()

    func uploadSpotImage(image: UIImage, spotId: String? = nil) async throws -> String {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw NSError(domain: "Pictour", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid image"])
        }

        let fileId = spotId ?? UUID().uuidString
        let imageRef = storageRef.child("spots/\(fileId).jpg")

        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        
        // Use async/await compatible approach
        return try await withCheckedThrowingContinuation { continuation in
            imageRef.putData(imageData, metadata: metadata) { metadata, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                
                imageRef.downloadURL { url, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                        return
                    }
                    
                    guard let url = url else {
                        continuation.resume(throwing: NSError(domain: "Pictour", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to get download URL"]))
                        return
                    }
                    
                    continuation.resume(returning: url.absoluteString)
                }
            }
        }
    }
}

