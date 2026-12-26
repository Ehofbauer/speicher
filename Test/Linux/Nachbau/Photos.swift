import UIKit
public enum PHAssetResourceType: Int { case photo = 1, video, audio, alternatePhoto, fullSizePhoto, fullSizeVideo, adjustmentData, adjustmentBasePhoto, pairedVideo, fullSizePairedVideo, adjustmentBasePairedVideo, adjustmentBaseVideo, photoProxy = 19 }
public enum PHAssetMediaType { case image, video }
public struct PHAssetMediaSubtype: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let photoScreenshot = Self(rawValue: 4) }
public struct PHAssetSourceType: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let typeUserLibrary = Self(rawValue: 1), typeiTunesSynced = Self(rawValue: 4) }
public final class PHAssetResource: @unchecked Sendable { public let type: PHAssetResourceType; public let originalFilename: String; public let inhalt: Data
    public init(_ t: PHAssetResourceType, _ n: String, _ d: Data) { type = t; originalFilename = n; inhalt = d }
    public static func assetResources(for a: PHAsset) -> [PHAssetResource] { a.teile }
    public func responds(to s: Selector) -> Bool { true }
    public func value(forKey k: String) -> Any? { k == "fileSize" ? NSNumber(value: inhalt.count) : NSNumber(value: true) } }
public final class PHAsset: @unchecked Sendable { public let localIdentifier: String; public let mediaType: PHAssetMediaType; public var teile: [PHAssetResource]
    public let mediaSubtypes: PHAssetMediaSubtype = [], creationDate: Date? = Date(timeIntervalSince1970: 1.7e9), duration = 5.0
    public init(_ id: String, _ m: PHAssetMediaType, _ t: [PHAssetResource]) { localIdentifier = id; mediaType = m; teile = t }
    nonisolated(unsafe) public static var alle: [PHAsset] = []
    public static func fetchAssets(withLocalIdentifiers i: [String], options: PHFetchOptions?) -> PHFetchResult { .init(alle.filter { i.contains($0.localIdentifier) }) }
    public static func fetchAssets(with m: PHAssetMediaType, options: PHFetchOptions?) -> PHFetchResult { .init(alle.filter { $0.mediaType == m }) } }
public final class PHFetchResult { let l: [PHAsset]; init(_ l: [PHAsset]) { self.l = l }; public var count: Int { l.count }; public var firstObject: PHAsset? { l.first }; public func object(at i: Int) -> PHAsset { l[i] } }
public final class PHFetchOptions { public init() {}; public var includeAssetSourceTypes: PHAssetSourceType = []; public var sortDescriptors: [NSSortDescriptor]? }
public final class NSSortDescriptor { public init(key: String, ascending: Bool) {} }
public final class PHAssetResourceRequestOptions { public init() {}; public var isNetworkAccessAllowed = false }
public final class PHAssetResourceManager { nonisolated(unsafe) static let d = PHAssetResourceManager(); public static func `default`() -> PHAssetResourceManager { d }
    @discardableResult public func requestData(for r: PHAssetResource, options: PHAssetResourceRequestOptions?, dataReceivedHandler h: @escaping (Data) -> Void, completionHandler c: @escaping (Error?) -> Void) -> Int32 {
        DispatchQueue.global().async { var i = 0; while i < r.inhalt.count { h(Data(r.inhalt[i..<min(i + 300_000, r.inhalt.count)])); i += 300_000 }; c(nil) }; return 1 }
    public func cancelDataRequest(_ i: Int32) {} }
public final class PHImageRequestOptions { public enum D { case highQualityFormat }; public enum R { case fast }; public init() {}; public var deliveryMode = D.highQualityFormat, resizeMode = R.fast, isNetworkAccessAllowed = false }
public final class PHImageManager { nonisolated(unsafe) static let d = PHImageManager(); public enum M { case aspectFill }; public static func `default`() -> PHImageManager { d }
    public func requestImage(for a: PHAsset, targetSize: CGSize, contentMode: M, options: PHImageRequestOptions?, resultHandler h: @escaping (UIImage?, [AnyHashable: Any]?) -> Void) { h(UIImage(Data("JPEG \(a.localIdentifier) \(Int(targetSize.width))".utf8)), nil) } }
public enum PHAuthorizationStatus { case notDetermined, authorized, limited }; public enum PHAccessLevel { case readWrite }
public final class PHPhotoLibrary { nonisolated(unsafe) static let s = PHPhotoLibrary(); public static func shared() -> PHPhotoLibrary { s }; nonisolated(unsafe) public static var ablehnen = false
    public static func authorizationStatus(for: PHAccessLevel) -> PHAuthorizationStatus { .authorized }; public static func requestAuthorization(for: PHAccessLevel) async -> PHAuthorizationStatus { .authorized }
    public func performChanges(_ f: @escaping () -> Void) async throws { if Self.ablehnen { throw NSError(domain: "PHPhotosErrorDomain", code: 3072) }; f() } }
public final class PHAssetChangeRequest { public static func deleteAssets(_ a: NSArray) { let ids = (0..<a.count).compactMap { (a[$0] as? PHAsset)?.localIdentifier }; PHAsset.alle.removeAll { ids.contains($0.localIdentifier) } } }
