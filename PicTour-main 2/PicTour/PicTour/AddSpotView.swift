import SwiftUI
import PhotosUI

struct AddSpotView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var spotService: SpotService
    @Environment(\.dismiss) var dismiss

    @State private var title: String = ""
    @State private var description: String = ""
    @State private var city: String = ""
    @State private var tip: String = ""

    @State private var latitude: String = ""
    @State private var longitude: String = ""

    @State private var selectedImage: UIImage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isSaving = false
    @State private var errorMessage: String?

    let imageUploadService = ImageUploadService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Title", text: $title)
                        .textFieldStyle(.roundedBorder)

                    TextField("City", text: $city)
                        .textFieldStyle(.roundedBorder)

                    TextField("Description", text: $description, axis: .vertical)
                        .lineLimit(3...6)
                        .textFieldStyle(.roundedBorder)

                    TextField("Tip for this spot", text: $tip, axis: .vertical)
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        TextField("Latitude", text: $latitude)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                        TextField("Longitude", text: $longitude)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        if let image = selectedImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 200)
                                .cornerRadius(12)
                        } else {
                            VStack {
                                Image(systemName: "photo")
                                    .font(.system(size: 40))
                                    .foregroundColor(.gray)
                                Text("Tap to select image")
                                    .foregroundColor(.gray)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray, style: StrokeStyle(lineWidth: 2, dash: [5])))
                        }
                    }

                    if let error = errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }

                    Button(isSaving ? "Saving..." : "Save Spot") {
                        Task { await saveSpot() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSaving)
                    .frame(maxWidth: .infinity)

                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Add Spot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        selectedImage = image
                    }
                }
            }
        }
    }

    private func saveSpot() async {
        guard let user = authVM.user else {
            errorMessage = "You must be logged in."
            return
        }
        guard let lat = Double(latitude),
              let lon = Double(longitude) else {
            errorMessage = "Invalid coordinates."
            return
        }
        guard let image = selectedImage else {
            errorMessage = "Please select an image."
            return
        }
        guard !title.isEmpty, !city.isEmpty else {
            errorMessage = "Title and city are required."
            return
        }

        isSaving = true
        errorMessage = nil
        do {
            let imageUrl = try await imageUploadService.uploadSpotImage(image: image)
            let spot = Spot(
                title: title,
                description: description,
                city: city,
                latitude: lat,
                longitude: lon,
                imageUrl: imageUrl,
                tip: tip,
                createdByUserId: user.uid,
                createdAt: Date()
            )
            try await spotService.addSpot(spot)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isSaving = false
    }
}

