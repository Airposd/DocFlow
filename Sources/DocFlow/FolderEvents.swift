import CoreServices
import Foundation

// Events are hints only. Inventory still decides scope, identity and readiness.
final class FolderEvents {
    private final class Handler {
        let changed: () -> Void
        init(_ changed: @escaping () -> Void) { self.changed = changed }
    }

    private let stream: FSEventStreamRef

    init?(paths: [String], changed: @escaping () -> Void) {
        guard !paths.isEmpty else { return nil }
        let handler = Handler(changed)
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(handler).toOpaque(),
            retain: { UnsafeRawPointer(Unmanaged<Handler>.fromOpaque($0!).retain().toOpaque()) },
            release: { Unmanaged<Handler>.fromOpaque($0!).release() }, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagIgnoreSelf
        guard let stream = withExtendedLifetime(handler, {
            FSEventStreamCreate(nil, { _, info, _, _, _, _ in
                Unmanaged<Handler>.fromOpaque(info!).takeUnretainedValue().changed()
            }, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.12, FSEventStreamCreateFlags(flags))
        }) else { return nil }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
