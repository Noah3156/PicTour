import Foundation
import FirebaseFirestore
import FirebaseFirestoreSwift

final class SpotService: ObservableObject {
    @Published var spots: [Spot] = []

    private let db = Firestore.firestore()

    func listenToSpots() {
        db.collection("spots")
            .order(by: "createdAt", descending: true)
            .addSnapshotListener { [weak self] snapshot, error in
                if let error = error {
                    print("Error listening to spots: \(error.localizedDescription)")
                    return
                }
                guard let documents = snapshot?.documents else { return }
                self?.spots = documents.compactMap { doc in
                    try? doc.data(as: Spot.self)
                }
            }
    }

    func addSpot(_ spot: Spot) async throws {
        try db.collection("spots").addDocument(from: spot)
    }
}

