import AppKit
import Dependencies

/// The disks that destinations are on.
public struct VolumeClient: Sendable {
  /// Whether the disk a folder is on is connected.
  public var isConnected: @Sendable (_ folder: URL) async -> Bool
  /// The disk a folder is on, if it can be ejected.
  public var ejectableVolume: @Sendable (_ folder: URL) async -> URL?
  public var eject: @Sendable (_ volume: URL) async throws -> Void
  /// Yields each time a disk is connected, disconnected or renamed.
  public var changes: @Sendable () -> AsyncStream<Void>

  public init(
    isConnected: @escaping @Sendable (_ folder: URL) async -> Bool,
    ejectableVolume: @escaping @Sendable (_ folder: URL) async -> URL?,
    eject: @escaping @Sendable (_ volume: URL) async throws -> Void,
    changes: @escaping @Sendable () -> AsyncStream<Void>
  ) {
    self.isConnected = isConnected
    self.ejectableVolume = ejectableVolume
    self.eject = eject
    self.changes = changes
  }
}

extension VolumeClient {
  public static func live() -> Self {
    Self(
      isConnected: { Destination($0).isConnected },
      ejectableVolume: { folder in
        let values = try? folder.resourceValues(forKeys: [
          .volumeURLKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey,
        ])
        guard
          values?.volumeIsEjectable == true || values?.volumeIsRemovable == true
            || values?.volumeIsInternal == false
        else { return nil }
        return values?.allValues[.volumeURLKey] as? URL
      },
      eject: { volume in
        // Unlike `NSWorkspace.unmountAndEjectDevice`, this doesn’t hold up the main thread while
        // the last of a transfer is written to a slow disk.
        try await FileManager.default.unmountVolume(
          at: volume,
          options: [.allPartitionsAndEjectDisk, .withoutUI]
        )
      },
      changes: {
        AsyncStream { continuation in
          let task = Task {
            await withTaskGroup(of: Void.self) { group in
              for name in [
                NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                NSWorkspace.didRenameVolumeNotification,
              ] {
                group.addTask {
                  let notifications = NSWorkspace.shared.notificationCenter.notifications(
                    named: name
                  )
                  for await _ in notifications.map({ _ in }) { continuation.yield() }
                }
              }
            }
          }
          continuation.onTermination = { _ in task.cancel() }
        }
      }
    )
  }

  /// A disk that stays connected and can’t be ejected.
  public static let preview = Self(
    isConnected: { _ in true },
    ejectableVolume: { _ in nil },
    eject: { _ in },
    changes: { .finished }
  )
}

extension VolumeClient: DependencyKey {
  public static let liveValue: Self = .live()
  public static let previewValue: Self = .preview
  public static let testValue: Self = .preview
}

extension DependencyValues {
  public var volumeClient: VolumeClient {
    get { self[VolumeClient.self] }
    set { self[VolumeClient.self] = newValue }
  }
}
