import Foundation
import Observation

/// Kodama's own entry in the Sound output list: whether its driver is installed, and adding,
/// updating or removing it.
@MainActor
@Observable
final class SoundMenuDriver {
    private(set) var status: KodamaOutput.Status
    private(set) var isInstalling = false
    /// Told when adding, updating or removing fails, with what went wrong.
    @ObservationIgnored var failed: (String) -> Void = { _ in }

    private let store: SettingsStore
    private let rooms: Rooms
    private let problems: Problems

    init(store: SettingsStore, rooms: Rooms, problems: Problems, status: KodamaOutput.Status) {
        self.store = store
        self.rooms = rooms
        self.problems = problems
        self.status = status
    }

    /// Whether to ask at launch, until you answer, to update Kodama in the Sound list: it's
    /// there, and this copy of Kodama carries a newer driver.
    var offersUpdate: Bool {
        status == .outdated && store.settings.skippedDriverVersion != KodamaOutput.bundledVersion
    }

    /// Stops asking about this version's update at launch, whatever the answer was.
    func skipUpdate() {
        store.settings.skippedDriverVersion = KodamaOutput.bundledVersion
    }

    /// Adds or updates Kodama's driver, then restarts Kodama. After the restart the Mac plays
    /// through it if speakers play together.
    func install() {
        run(KodamaOutput.install)
    }

    func remove() {
        rooms.leaveKodamaOutput()
        run(KodamaOutput.uninstall)
    }

    func run(_ change: @escaping @Sendable () async throws -> Void) {
        guard !isInstalling else {
            return
        }
        problems.clear()
        // Core Audio restarts for this, and its speakers come back one by one.
        rooms.rememberSetup()
        isInstalling = true
        Task {
            defer {
                isInstalling = false
                status = KodamaOutput.status
            }
            do {
                try await change()
                KodamaOutput.relaunch()
            } catch is CancellationError {
            } catch {
                problems.show(error.localizedDescription, about: .general)
                failed(error.localizedDescription)
            }
        }
    }
}
