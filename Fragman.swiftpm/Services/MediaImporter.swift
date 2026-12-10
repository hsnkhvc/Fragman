import AVFoundation
import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Fotoğraflar uygulamasından seçilen videoyu dosya olarak almak için.
struct MovieTransfer: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return MovieTransfer(url: copy)
        }
    }
}

/// Seçilen fotoğraf ve videoları proje klasörüne kopyalar, küçük resim ve tarih bilgisini çıkarır.
enum MediaImporter {
    static func importItem(_ item: PhotosPickerItem, projectID: UUID) async throws -> MediaItem? {
        try ProjectPaths.ensureDirectory(projectID)
        let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
        if isVideo {
            return try await importVideo(item, projectID: projectID)
        } else {
            return try await importPhoto(item, projectID: projectID)
        }
    }

    private static func importPhoto(_ item: PhotosPickerItem, projectID: UUID) async throws -> MediaItem? {
        guard let data = try await item.loadTransferable(type: Data.self) else { return nil }
        let id = UUID()
        let ext = item.supportedContentTypes
            .first { $0.conforms(to: .image) }?
            .preferredFilenameExtension ?? "jpg"
        let fileName = "\(id.uuidString).\(ext)"
        let thumbName = "\(id.uuidString)-thumb.jpg"

        try data.write(to: ProjectPaths.file(fileName, in: projectID))
        if let thumb = ImageLoader.downsampled(data: data, maxPixel: 480),
           let jpeg = UIImage(cgImage: thumb).jpegData(compressionQuality: 0.8) {
            try jpeg.write(to: ProjectPaths.file(thumbName, in: projectID))
        }

        return MediaItem(id: id, kind: .photo, fileName: fileName, thumbName: thumbName,
                         captureDate: ImageLoader.captureDate(data: data))
    }

    private static func importVideo(_ item: PhotosPickerItem, projectID: UUID) async throws -> MediaItem? {
        guard let movie = try await item.loadTransferable(type: MovieTransfer.self) else { return nil }
        let id = UUID()
        let ext = movie.url.pathExtension.isEmpty ? "mov" : movie.url.pathExtension
        let fileName = "\(id.uuidString).\(ext)"
        let thumbName = "\(id.uuidString)-thumb.jpg"
        let destination = ProjectPaths.file(fileName, in: projectID)
        try FileManager.default.moveItem(at: movie.url, to: destination)

        let asset = AVURLAsset(url: destination)
        let duration = try await asset.load(.duration).seconds

        var date: Date?
        if let metadata = try? await asset.load(.creationDate) {
            date = try? await metadata.load(.dateValue)
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        let time = CMTime(seconds: min(1, duration / 2), preferredTimescale: 600)
        if let cg = try? await generator.image(at: time).image,
           let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.8) {
            try jpeg.write(to: ProjectPaths.file(thumbName, in: projectID))
        }

        return MediaItem(id: id, kind: .video, fileName: fileName, thumbName: thumbName,
                         captureDate: date, duration: duration)
    }

    static func remove(_ item: MediaItem, projectID: UUID) {
        try? FileManager.default.removeItem(at: ProjectPaths.file(item.fileName, in: projectID))
        try? FileManager.default.removeItem(at: ProjectPaths.file(item.thumbName, in: projectID))
    }
}
