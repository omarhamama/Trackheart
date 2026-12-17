/// One finger resting on the trackpad.
public struct TouchContact: Equatable, Sendable {
    public var id: Int
    /// Downward force in grams.
    public var force: Double
    /// Contact area in the trackpad's own units.
    public var area: Double
    /// Position in millimeters.
    public var x: Double
    public var y: Double

    public init(id: Int, force: Double, area: Double, x: Double, y: Double) {
        self.id = id
        self.force = force
        self.area = area
        self.x = x
        self.y = y
    }
}

/// Everything the trackpad reported at one instant. No contacts means the last finger lifted.
public struct TouchFrame: Equatable, Sendable {
    /// Frames per second while a finger is down. Now and then one is missing.
    static let rate = 125.0

    /// Seconds, from any fixed starting point.
    public var time: Double
    public var contacts: [TouchContact]

    public init(time: Double, contacts: [TouchContact]) {
        self.time = time
        self.contacts = contacts
    }
}
