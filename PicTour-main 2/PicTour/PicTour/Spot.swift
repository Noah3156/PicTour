import Foundation
import FirebaseFirestore
import FirebaseFirestoreSwift

struct Spot: Identifiable, Codable {
    @DocumentID var id: String?
    var title: String
    var description: String
    var city: String
    var latitude: Double
    var longitude: Double
    var imageUrl: String
    var tip: String
    var createdByUserId: String
    var createdAt: Date

    init(id: String? = nil,
         title: String,
         description: String,
         city: String,
         latitude: Double,
         longitude: Double,
         imageUrl: String,
         tip: String,
         createdByUserId: String,
         createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.description = description
        self.city = city
        self.latitude = latitude
        self.longitude = longitude
        self.imageUrl = imageUrl
        self.tip = tip
        self.createdByUserId = createdByUserId
        self.createdAt = createdAt
    }
}

