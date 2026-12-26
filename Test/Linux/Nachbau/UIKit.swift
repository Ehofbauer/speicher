@_exported import Foundation
public final class UIImage { let d: Data; public init(_ d: Data) { self.d = d }; public func jpegData(compressionQuality: Double) -> Data? { d } }
public struct UIBackgroundTaskIdentifier: Equatable { public static let invalid = Self() }
@MainActor public final class UIApplication { public static let shared = UIApplication(); public var isIdleTimerDisabled = false
    public func beginBackgroundTask(expirationHandler: (() -> Void)? = nil) -> UIBackgroundTaskIdentifier { .invalid }
    public func endBackgroundTask(_ i: UIBackgroundTaskIdentifier) {} }
public final class UIDevice { nonisolated(unsafe) public static let current = UIDevice(); public let model = "iPhone" }
public struct Selector {}
public func NSSelectorFromString(_ s: String) -> Selector { Selector() }
public func class_getInstanceVariable(_ c: AnyClass?, _ n: String) -> Int? { nil }
public func autoreleasepool<T>(_ f: () throws -> T) rethrows -> T { try f() }
public let F_NOCACHE: Int32 = 1033 // unter Linux: ohne Wirkung
public final class NSFileCoordinator { public enum W { case forDeleting }; public init() {}
    public func coordinate(writingItemAt u: URL, options: W, error: inout NSError?, byAccessor f: (URL) -> Void) { f(u) } }
extension URL { public static let applicationSupportDirectory = URL(filePath: NSTemporaryDirectory()).appending(path: "umzug-support") }
