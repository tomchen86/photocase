import Foundation
import PhotocaseCore

/// Everything around the app that a test replaces: the kind of device, the app's own folder, the saved access to
/// folders, the cloud drive with its downloads, and time (ADR-0013).
public struct Surroundings: Sendable {
    public enum Device: Sendable {
        case mac, iPad, iPhone
    }

    public var device: Device
    /// What the logs of the libraries call this device.
    public var deviceName: String
    /// The app's own folder on this device, outside every library and every cloud drive. The app keeps nothing of its
    /// own anywhere else.
    public var ownFolder: URL
    public var folderAccess: any FolderAccess
    public var cloudDrive: any CloudDrive
    public var photoDownloads: any PhotoDownloads
    /// What the app waits by, such as the two seconds before it shows how far a refresh is.
    public var clock: any Clock<Duration>
    /// The language and the region whose order names follow.
    public var locale: Locale
    /// What day it is, for a day that is written without its year.
    public var now: @Sendable () -> Date

    public init(
        device: Device, deviceName: String, ownFolder: URL, folderAccess: any FolderAccess,
        cloudDrive: any CloudDrive = SystemCloudDrive(), photoDownloads: any PhotoDownloads = SystemPhotoDownloads(),
        clock: any Clock<Duration> = ContinuousClock(), locale: Locale = .current,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.device = device
        self.deviceName = deviceName
        self.ownFolder = ownFolder
        self.folderAccess = folderAccess
        self.cloudDrive = cloudDrive
        self.photoDownloads = photoDownloads
        self.clock = clock
        self.locale = locale
        self.now = now
    }
}

/// The system's right to use a folder that a person chose, which has to be saved to open the folder again after a
/// restart.
public protocol FolderAccess: Sendable {
    /// What finds the folder again, and opens it, after a restart.
    func save(_ folder: URL) throws -> Data
    /// Where the folder is now, which is another place than before where it was moved and the system can tell. It can be
    /// read and written until `close`. Throws when the system cannot find it or does not let the app in.
    func open(_ saved: Data) throws -> URL
    /// Gives back the right that `open` got, once for each `open`.
    func close(_ folder: URL)
    /// Whether the folder is on another computer, which can list it as empty while it is not (ADR-0006).
    func isOnNetworkShare(_ folder: URL) -> Bool
}
