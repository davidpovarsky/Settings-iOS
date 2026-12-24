import Foundation
#if canImport(Darwin)
import Darwin
import notify
#endif
#if canImport(UIKit) && !os(watchOS)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension SharedPreferencesStore {
    /// Yields when any app changes shared settings, accounts or models, and when this app
    /// returns to the foreground. It carries no data: read the stores again after each value.
    /// This process's own changes are included, and bursts are combined.
    public func changes() -> AsyncStream<Void> {
        let name = changeSignalName
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observation = SharedChangeSignal.Observation(name: name) { continuation.yield() }
            continuation.onTermination = { _ in observation.cancel() }
        }
    }
}

/// A Darwin notification is the only system signal between separately signed apps that
/// needs no extra entitlement. It has a name only, so no value can leak through it.
internal enum SharedChangeSignal {
    static func post(_ name: String) {
        #if canImport(Darwin)
        _ = notify_post(name)
        #endif
    }

    final class Observation: @unchecked Sendable {
        private let lock = NSLock()
        private var signalToken: Int32?
        private var foregroundObserver: NSObjectProtocol?

        init(name: String, handler: @escaping @Sendable () -> Void) {
            #if canImport(Darwin)
            var token: Int32 = 0
            if notify_register_dispatch(name, &token, .global(qos: .utility), { _ in handler() }) == UInt32(NOTIFY_STATUS_OK) {
                signalToken = token
            }
            #endif
            // A suspended app is not guaranteed to receive the signal.
            #if canImport(UIKit) && !os(watchOS)
            let foreground: Notification.Name? = UIApplication.willEnterForegroundNotification
            #elseif canImport(AppKit)
            let foreground: Notification.Name? = NSApplication.didBecomeActiveNotification
            #else
            let foreground: Notification.Name? = nil
            #endif
            if let foreground {
                foregroundObserver = NotificationCenter.default.addObserver(forName: foreground, object: nil, queue: nil) { _ in
                    handler()
                }
            }
        }

        func cancel() {
            lock.lock(); defer { lock.unlock() }
            #if canImport(Darwin)
            if let signalToken { _ = notify_cancel(signalToken) }
            #endif
            signalToken = nil
            if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }
            foregroundObserver = nil
        }
    }
}
