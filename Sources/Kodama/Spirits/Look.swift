/// How you dressed a speaker's spirit, and what you call it.
struct Look: Codable, Equatable {
    enum Wood: String, Codable, CaseIterable {
        case oak, birch, cherry, walnut, drift
    }

    enum Rope: String, Codable, CaseIterable {
        case red, indigo, moss, gold, straw
    }

    enum Hat: String, Codable, CaseIterable {
        case sprout, acorn, mushroom, snow, blossom, bell
    }

    /// Nil while it goes by the name macOS has for it.
    var name: String?
    var wood = Wood.oak
    var rope = Rope.red
    var hat: Hat?

    func with<Choice>(_ part: WritableKeyPath<Look, Choice>, _ choice: Choice) -> Look {
        var look = self
        look[keyPath: part] = choice
        return look
    }

    /// A blank name goes back to the one macOS has.
    mutating func rename(_ name: String) {
        self.name = name.allSatisfy(\.isWhitespace) ? nil : name
    }
}

extension Look {
    /// Leaves out what this version doesn't know, so the rest of the settings still open.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try? container.decodeIfPresent(String.self, forKey: .name)
        wood = (try? container.decodeIfPresent(Wood.self, forKey: .wood)) ?? .oak
        rope = (try? container.decodeIfPresent(Rope.self, forKey: .rope)) ?? .red
        hat = try? container.decodeIfPresent(Hat.self, forKey: .hat)
    }
}

extension Look.Hat {
    /// How far round the spirit it's worn, in radians, for one that isn't the same all round.
    var angle: Double? {
        switch self {
        case .blossom: 0.66
        case .bell: 0
        case .sprout, .acorn, .mushroom, .snow: nil
        }
    }
}

extension KodamaSettings {
    func look(of id: String) -> Look {
        looks[id] ?? Look()
    }

    /// What you call the speaker or, until you named it, what macOS does.
    func name(of id: String, onMac name: String) -> String {
        looks[id]?.name ?? name
    }

    func name(of output: AudioDevice) -> String {
        name(of: output.uid, onMac: output.name)
    }
}
