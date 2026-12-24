import CoreGraphics
import Observation

/// Who's being played with among some spirits, and where that has left each of them. Lengths
/// are in the units the spirits were modelled in, from where each one stands.
@MainActor
@Observable
final class Playground {
    private(set) var puppets: [String: Puppet] = [:]
    /// Where the pointer took hold of each one, until it's back on the ground.
    private(set) var grips: [String: CGPoint] = [:]
    /// The one the pointer is carrying.
    private(set) var carried: String?
    /// The one the others look at.
    private(set) var star: String?

    subscript(id: String) -> Puppet {
        puppets[id] ?? Puppet()
    }

    var isMoving: Bool {
        puppets.values.contains(where: \.isMoving)
    }

    /// - Parameter room: How high it can go; nil for it to stay where it is.
    func poke(_ id: String, room: Double?) {
        if carried == nil {
            star = id
        }
        if let room {
            puppets[id, default: Puppet()].poke(room: room)
        }
    }

    /// Takes hold of one at `grip`, as far across and up from its foot.
    func pickUp(_ id: String, at grip: CGPoint) {
        carried = id
        star = id
        grips[id] = grip
    }

    /// Brings the one it's carrying along to a point as far across and up from its place.
    /// - Parameter room: How high it can go.
    func carry(to point: CGPoint, room: Double) {
        guard let carried, let grip = grips[carried] else {
            return
        }
        puppets[carried, default: Puppet()].hold(x: point.x - grip.x, height: min(point.y - grip.y, room))
    }

    /// - Parameter falls: Whether it drops from there, rather than just being back in its place.
    func letGo(falls: Bool) {
        guard let id = carried else {
            return
        }
        carried = nil
        if falls {
            puppets[id]?.letGo()
        } else {
            puppets[id] = nil
            grips[id] = nil
        }
    }

    /// Lets go of those that left.
    func keep(only ids: Set<String>) {
        puppets = puppets.filter { ids.contains($0.key) }
        grips = grips.filter { ids.contains($0.key) }
        carried = carried.flatMap { ids.contains($0) ? $0 : nil }
        star = star.flatMap { ids.contains($0) ? $0 : nil }
    }

    func lookAway() {
        if carried == nil {
            star = nil
        }
    }

    /// - Parameter reach: How far this one can go to either side.
    /// - Returns: How hard it landed, 0 to 1, if you dropped it and it just did.
    func advance(_ id: String, by time: Double, within reach: ClosedRange<Double>) -> Double? {
        guard puppets[id]?.isMoving == true else {
            return nil
        }
        let impact = puppets[id]?.advance(by: time, within: reach)
        guard carried != id, impact != nil || puppets[id]?.height == 0 else {
            return nil
        }
        // One that jumped by itself keeps quiet.
        return grips.removeValue(forKey: id) == nil ? nil : impact
    }
}
