import UIKit
public final class QLThumbnailGenerator { nonisolated(unsafe) public static let shared = QLThumbnailGenerator()
    public struct Request { public enum A { case thumbnail }; public init(fileAt: URL, size: CGSize, scale: CGFloat, representationTypes: A) {} }
    public struct Bild { public let uiImage: UIImage }
    public func generateBestRepresentation(for r: Request) async throws -> Bild { Bild(uiImage: UIImage(Data("bild".utf8))) } }
