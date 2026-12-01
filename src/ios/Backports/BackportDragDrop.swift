import SwiftUI
import UniformTypeIdentifiers

// MARK: - Drag & drop (iOS 15 fallbacks)

/// `.draggable` / `.dropDestination` are iOS 16 and — worse for this build —
/// pull `CoreTransferable.framework` into the app's load commands, which dyld
/// refuses to resolve on iOS 15 ("Library not loaded: CoreTransferable"). The
/// helpers below re-create the same behaviour on top of the UIKit-backed
/// `onDrag` / `onDrop` with a plain `NSString` item provider, so the iOS 15
/// binary links no iOS 16 framework at all.
public extension View {
    /// iOS 15 stand-in for `.draggable(_:)` with a plain string payload.
    /// `NSItemProvider(object:)` is what `.draggable(String)` produced anyway,
    /// only without the CoreTransferable wrapper.
    func backportDraggable(_ value: String) -> some View {
        onDrag { NSItemProvider(object: value as NSString) }
    }

    /// iOS 15 stand-in for `.dropDestination(for: String.self) { ids, _ in }`.
    ///
    /// `perform` runs on the main queue once every provider has been loaded,
    /// and its return value means the same thing it does for the real API:
    /// "this view accepts the drop shape".
    func backportDropStrings(
        isTargeted: ((Bool) -> Void)? = nil,
        perform: @escaping ([String]) -> Bool
    ) -> some View {
        onDrop(of: [UTType.plainText, UTType.utf8PlainText], isTargeted: isTargeted) { providers in
            guard !providers.isEmpty else { return false }
            let group = DispatchGroup()
            let lock = NSLock()
            var values: [String] = []
            for provider in providers {
                group.enter()
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    if let string = object as? NSString {
                        lock.lock()
                        values.append(string as String)
                        lock.unlock()
                    }
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                _ = perform(values)
            }
            return true
        }
    }
}
