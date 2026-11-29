import Foundation

// MARK: - Looks

/// A look: a LUT the picture plays through, one of the app's own or a `.cube` file the user
/// brought in, and the picture levers. `id` names the LUT (`builtin:<name>`, `cube:<file>`, or
/// `clean` for none, when only the levers are set); `name` is kept too, so a look whose file has
/// gone can still be named. `intensity` mixes the LUT with the clean picture, a `flavor` mixes a
/// second LUT into the first, then contrast, clarity and modulation work on the result.
public struct Look: Hashable, Sendable {
    public var id: String
    public var name: String
    /// 0 (the clean picture) … 1 (the full LUT).
    public var intensity: Double
    /// A second LUT and how much of it is in the look; nil is the first LUT alone.
    public var flavor: Flavor?
    /// −1 (flat) … 0 (as it is) … 1 (punchy).
    public var contrast: Double
    /// −1 (soft, glowing) … 0 … 1 (crisp middle-tone detail).
    public var clarity: Double
    /// 0 (none) … 1: colour fringes towards the edges and a sideways smear, like a worn lens
    /// on a moving camera.
    public var modulation: Double

    /// The second LUT of a look: `amount` 0 is all the first LUT, 1 all this one.
    public struct Flavor: Codable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var amount: Double

        public init(id: String, name: String, amount: Double = 0.5) {
            self.id = id
            self.name = name
            self.amount = min(1, max(0, amount))
        }
    }

    /// The id of a look with no LUT, only levers.
    public static let cleanID = "clean"

    public init(
        id: String, name: String, intensity: Double = 1, flavor: Flavor? = nil, contrast: Double = 0,
        clarity: Double = 0, modulation: Double = 0
    ) {
        self.id = id
        self.name = name
        self.intensity = min(1, max(0, intensity))
        self.flavor = flavor?.id == id ? nil : flavor
        self.contrast = min(1, max(-1, contrast))
        self.clarity = min(1, max(-1, clarity))
        self.modulation = min(1, max(0, modulation))
    }

    /// No LUT, only the levers.
    public static func clean(contrast: Double = 0, clarity: Double = 0, modulation: Double = 0) -> Look {
        Look(id: cleanID, name: "CLEAN", contrast: contrast, clarity: clarity, modulation: modulation)
    }

    public var isClean: Bool { id == Self.cleanID }

    /// Contrast, clarity and modulation are all at rest.
    public var hasNeutralLevers: Bool { contrast == 0 && clarity == 0 && modulation == 0 }

    /// The look's name with its flavor's, as menus and readouts show it.
    public var title: String { flavor.map { "\(name) + \($0.name)" } ?? name }

    /// The same levers and flavor with `look` as the first LUT. Choosing the flavor's own LUT as
    /// the first drops the flavor.
    public func replacingFirst(with look: Look) -> Look {
        Look(
            id: look.id, name: look.name, intensity: intensity, flavor: flavor, contrast: contrast,
            clarity: clarity, modulation: modulation)
    }

    /// The same levers with no LUT, or nil when nothing would be left to do.
    public func withoutLUT() -> Look? {
        hasNeutralLevers ? nil : .clean(contrast: contrast, clarity: clarity, modulation: modulation)
    }
}

/// The levers are written only when they're off rest, so a look with none set reads the same
/// in older builds, which ignore what they don't know.
extension Look: Codable {
    private enum CodingKeys: String, CodingKey { case id, name, intensity, flavor, contrast, clarity, modulation }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id), name: try c.decode(String.self, forKey: .name),
            intensity: try c.decodeIfPresent(Double.self, forKey: .intensity) ?? 1,
            flavor: try c.decodeIfPresent(Flavor.self, forKey: .flavor),
            contrast: try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 0,
            clarity: try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0,
            modulation: try c.decodeIfPresent(Double.self, forKey: .modulation) ?? 0)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(intensity, forKey: .intensity)
        try c.encodeIfPresent(flavor, forKey: .flavor)
        if contrast != 0 { try c.encode(contrast, forKey: .contrast) }
        if clarity != 0 { try c.encode(clarity, forKey: .clarity) }
        if modulation != 0 { try c.encode(modulation, forKey: .modulation) }
    }
}

/// Gives a piece of media a look, or takes it off (nil). Every clip of it plays through it.
public struct SetSourceLookCommand: EditingCommand {
    public let sourceID: UUID
    public let look: Look?

    public init(sourceID: UUID, look: Look?) {
        self.sourceID = sourceID
        self.look = look
    }

    public var actionName: String { look == nil ? "Remove Look" : "Set Look" }

    public func apply(to project: inout Project) throws {
        guard let i = project.sources.firstIndex(where: { $0.id == sourceID }) else { throw EditError.clipNotFound }
        project.sources[i].look = look
    }
}

extension Project {
    /// Whether any media has a look, so the picture needs drawing through them.
    public var usesLooks: Bool { sources.contains { $0.look != nil } }
}
