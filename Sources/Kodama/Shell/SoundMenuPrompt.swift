import AppKit

/// Asks at launch, until you answer, whether to update Kodama in the Sound menu when this copy
/// of Kodama carries a newer driver. Also says when a change fails, since it may have been
/// asked for here or in Settings, far from the panel.
@MainActor
enum SoundMenuPrompt {
    /// - Parameter answered: Called once there's nothing to ask, unless you chose to update,
    ///   after which Kodama restarts.
    static func askIfNeeded(_ soundMenu: SoundMenuDriver, answered: @escaping @MainActor () -> Void) {
        onRunLoop {
            if !ask(soundMenu) {
                answered()
            }
        }
    }

    static func showFailure(_ message: String) {
        onRunLoop { _ = show("Couldn't change Kodama in the Sound menu", message, buttons: ["OK"]) }
    }

    /// Returns whether you chose to update.
    private static func ask(_ soundMenu: SoundMenuDriver) -> Bool {
        guard soundMenu.offersUpdate else {
            return false
        }
        let answer = show("Update Kodama in your Sound menu?", "This version of Kodama comes with a newer Sound menu driver. Kodama asks for your password, then restarts.", buttons: ["Update", "Not Now"])
        soundMenu.skipUpdate()
        guard answer == .alertFirstButtonReturn else {
            return false
        }
        soundMenu.install()
        return true
    }

    /// A modal alert run inside a main-queue job, as a Task would run it, stalls every other
    /// main-queue job until it's dismissed; from a run loop callout it doesn't.
    private static func onRunLoop(_ work: @escaping @MainActor () -> Void) {
        RunLoop.main.perform { MainActor.assumeIsolated(work) }
    }

    /// Floats above the front app: Kodama often has no window to come forward with, and
    /// macOS may not let it become the active app.
    private static func show(_ title: String, _ message: String, buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        for button in buttons {
            alert.addButton(withTitle: button)
        }
        alert.window.level = .floating
        NSApp.activate()
        return alert.runModal()
    }
}
