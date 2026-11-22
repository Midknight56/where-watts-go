import PhotosUI
import SwiftUI

struct WattsPhotoControls: View {
  var receive: (Data) -> Void
  @State private var item: PhotosPickerItem?
  @State private var camera = false
  @State private var capture: UIImage?
  @State private var failed = false

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      HStack(spacing: T.gap) {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
          WattsAction(key: "photo.take", id: "watts.take-photo") { camera = true }
        }
        PhotosPicker(selection: $item, matching: .images) { Text(S.t("photo.pick")) }
          .buttonStyle(.sandbagSecond)
      }
      if failed { WattsMessage(key: "photo.error", warning: true) }
    }
    .sheet(isPresented: $camera, onDismiss: {
      if let capture { accept(capture) }
      capture = nil
    }) { WattsCamera { capture = $0 } }
    .onChange(of: item) { _, selected in
      guard let selected else { return }
      Task {
        if let data = try? await selected.loadTransferable(type: Data.self),
           let image = UIImage(data: data) {
          accept(image)
        } else {
          failed = true
        }
        item = nil
      }
    }
  }

  private func accept(_ image: UIImage) {
    let edge: CGFloat = 1800
    let scale = min(1, edge / max(image.size.width, image.size.height))
    guard scale > 0, scale.isFinite else { failed = true; return }
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    guard let bytes = upright.jpegData(compressionQuality: 0.86) else { failed = true; return }
    failed = false
    receive(bytes)
  }
}

struct WattsPhotoPreview: Identifiable {
  let id = UUID()
  let bytes: Data
}

struct WattsPhotoReview: View {
  var purpose: WattsPhotoPurpose
  var bytes: Data
  var answer: (Bool) -> Void

  var body: some View {
    WattsPage(title: purpose.title, id: "watts.photo-review", close: { answer(false) }) {
      SourceChip(side: .cloud)
      if let image = UIImage(data: bytes) {
        Image(uiImage: image)
          .resizable().scaledToFit()
          .frame(maxHeight: T.size.photoPreview * 2)
          .accessibilityLabel(S.t("photo.added_label"))
      }
      WattsAction(key: "common.yes", id: "watts.photo-yes", style: .main) { answer(true) }
      WattsAction(key: "common.no", id: "watts.photo-no") { answer(false) }
    }
  }
}

private struct WattsCamera: UIViewControllerRepresentable {
  @Environment(\.dismiss) private var dismiss
  var receive: (UIImage) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

  final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
    var parent: WattsCamera
    init(_ parent: WattsCamera) { self.parent = parent }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      if let image = info[.originalImage] as? UIImage { parent.receive(image) }
      parent.dismiss()
    }
  }
}
