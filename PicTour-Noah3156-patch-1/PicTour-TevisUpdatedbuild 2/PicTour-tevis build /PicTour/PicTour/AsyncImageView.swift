//
//  AsyncImageView.swift
//  PicTour
//
//  View for loading images from URLs or displaying UIImage
//

import SwiftUI

struct AsyncImageView: View {
    let image: UIImage?
    let imageURL: String?
    let placeholder: Image
    
    @State private var loadedImage: UIImage?
    @State private var isLoading = false
    
    init(image: UIImage? = nil, imageURL: String? = nil, placeholder: Image = Image(systemName: "photo")) {
        self.image = image
        self.imageURL = imageURL
        self.placeholder = placeholder
    }
    
    var body: some View {
        Group {
            if let image = loadedImage ?? image {
                Image(uiImage: image)
                    .resizable()
            } else if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                placeholder
                    .resizable()
                    .foregroundColor(.gray.opacity(0.3))
            }
        }
        .onAppear {
            loadImageIfNeeded()
        }
        .onChange(of: imageURL) { _, newValue in
            if newValue != nil {
                loadImageIfNeeded()
            }
        }
    }
    
    private func loadImageIfNeeded() {
        // If we already have a UIImage, use it
        if image != nil {
            loadedImage = image
            return
        }
        
        // If we have a URL and haven't loaded yet, load from URL
        guard let urlString = imageURL,
              let url = URL(string: urlString),
              loadedImage == nil else {
            return
        }
        
        isLoading = true
        
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let uiImage = UIImage(data: data) {
                    await MainActor.run {
                        loadedImage = uiImage
                        isLoading = false
                    }
                } else {
                    await MainActor.run {
                        isLoading = false
                    }
                }
            } catch {
                print("Error loading image from URL: \(error.localizedDescription)")
                await MainActor.run {
                    isLoading = false
                }
            }
        }
    }
}

