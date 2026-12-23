import PhotosUI
import SwiftUI
import UIKit

/// Decoded profile photos, so scrolling doesn't decode them again.
@MainActor
enum PhotoCache {
    private static let cache = NSCache<NSData, UIImage>()

    static func image(_ data: Data) -> UIImage? {
        let key = data as NSData
        if let image = cache.object(forKey: key) { return image }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// A big profile circle with a camera badge: tap to choose a photo, change it or remove it.
/// Uses the system picker, so the app only ever sees the one picture you choose.
struct PhotoEditor: View {
    var photo: Data?
    let name: String
    var seed = 0
    var emoji: String?
    /// Nil removes the photo.
    let onChange: (Data?) -> Void

    @State private var choosing = false
    @State private var item: PhotosPickerItem?
    @State private var loading = false

    var body: some View {
        Group {
            if photo == nil {
                Button { choosing = true } label: { circle }
            } else {
                Menu {
                    Button("Choose another photo", systemImage: "photo") { choosing = true }
                    Button("Remove photo", systemImage: "trash", role: .destructive) { onChange(nil) }
                } label: { circle }
            }
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .accessibilityLabel(photo == nil ? "Add a photo" : "Change photo")
        .photosPicker(isPresented: $choosing, selection: $item, matching: .images)
        .onChange(of: item) { _, new in
            guard let new else { return }
            Task {
                loading = true
                defer { loading = false; item = nil }
                // Something that can't be read becomes empty data, which the service refuses with a message.
                onChange((try? await new.loadTransferable(type: Data.self)) ?? Data())
            }
        }
    }

    private var circle: some View {
        ProfileCircle(photo: photo, name: name, seed: seed, emoji: emoji, size: Theme.Size.avatarHero)
            .overlay { if loading { ProgressView() } }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: photo == nil ? "camera.fill" : "pencil")
                    .font(Theme.Font.pill)
                    .foregroundStyle(Theme.Color.buttonText)
                    .frame(width: Theme.Size.badge, height: Theme.Size.badge)
                    .background(Theme.Color.buttonFill, in: Circle())
                    .overlay { Circle().stroke(Theme.Color.background, lineWidth: Theme.Stroke.stack) }
            }
            .contentShape(Circle())
    }
}
