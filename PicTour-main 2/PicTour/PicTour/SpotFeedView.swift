import SwiftUI

struct SpotFeedView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @StateObject var spotService = SpotService()

    var body: some View {
        NavigationStack {
            List(spotService.spots) { spot in
                NavigationLink(destination: SpotDetailView(spot: spot)) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let url = URL(string: spot.imageUrl) {
                            AsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .scaledToFill()
                            } placeholder: {
                                ProgressView()
                            }
                            .frame(height: 200)
                            .clipped()
                            .cornerRadius(8)
                        }
                        
                        Text(spot.title)
                            .font(.headline)
                        
                        Text(spot.city)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        
                        if !spot.tip.isEmpty {
                            Text(spot.tip)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Pictour Spots")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Sign Out") {
                        try? authVM.signOut()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Add") {
                        AddSpotView()
                            .environmentObject(spotService)
                    }
                }
            }
            .onAppear {
                spotService.listenToSpots()
            }
        }
    }
}

struct SpotDetailView: View {
    let spot: Spot
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let url = URL(string: spot.imageUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        ProgressView()
                    }
                    .frame(height: 300)
                    .clipped()
                }
                
                VStack(alignment: .leading, spacing: 12) {
                    Text(spot.title)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    Text(spot.city)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    
                    if !spot.description.isEmpty {
                        Text(spot.description)
                            .font(.body)
                            .padding(.top, 4)
                    }
                    
                    if !spot.tip.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tip")
                                .font(.headline)
                            Text(spot.tip)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                    }
                    
                    Text("Coordinates: \(String(format: "%.4f", spot.latitude)), \(String(format: "%.4f", spot.longitude))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

