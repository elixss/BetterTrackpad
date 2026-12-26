import CoreAudio
import Foundation

/// Angemeldete Core-Audio-Benachrichtigungen, die sich gemeinsam wieder abmelden lassen.
@MainActor
final class AudioListeners {
    private struct Subscription {
        var object: AudioObjectID
        var address: AudioObjectPropertyAddress
        var block: AudioObjectPropertyListenerBlock
    }

    private var subscriptions: [Subscription] = []
    var isEmpty: Bool { subscriptions.isEmpty }

    func add(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope, _ action: @escaping @MainActor () -> Void
    ) {
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(object, &address) else { return }
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            // Core Audio ruft auf der angegebenen Haupt-Queue auf.
            MainActor.assumeIsolated { action() }
        }
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return }
        subscriptions.append(Subscription(object: object, address: address, block: block))
    }

    func removeAll() {
        for old in subscriptions {
            var address = old.address
            AudioObjectRemovePropertyListenerBlock(old.object, &address, .main, old.block)
        }
        subscriptions = []
    }
}
