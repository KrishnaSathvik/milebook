import Foundation

/// One location sample out of a file or off the phone.
public struct Sample: Hashable, Codable, Sendable {
    public var time: Date
    public var coordinate: Coordinate
    /// Meters, when known.
    public var accuracy: Double?
    public var altitude: Double?

    public init(_ time: Date, _ coordinate: Coordinate, accuracy: Double? = nil, altitude: Double? = nil) {
        self.time = time
        self.coordinate = coordinate
        self.accuracy = accuracy
        self.altitude = altitude
    }
}

public struct RawVisit: Hashable, Codable, Sendable {
    public var start: Date, end: Date
    public var coordinate: Coordinate
    public var reference: String?
    public var name: String?
    public var isHome = false, isWork = false

    public init(start: Date, end: Date, coordinate: Coordinate, reference: String? = nil, name: String? = nil, isHome: Bool = false, isWork: Bool = false) {
        (self.start, self.end, self.coordinate, self.reference, self.name) = (start, end, coordinate, reference, name)
        (self.isHome, self.isWork) = (isHome, isWork)
    }
}

public struct RawMovement: Hashable, Codable, Sendable {
    public var start: Date, end: Date
    public var from: Coordinate?, to: Coordinate?
    public var mode: TravelMode
    public var isModeSure: Bool
    /// What the file says the distance is, in meters. Not to be believed without looking.
    public var meters: Double?
    public var path: [Sample]
    public var name: String?

    public init(start: Date, end: Date, from: Coordinate?, to: Coordinate?, mode: TravelMode, isModeSure: Bool = true,
                meters: Double? = nil, path: [Sample] = [], name: String? = nil) {
        (self.start, self.end, self.from, self.to) = (start, end, from, to)
        (self.mode, self.isModeSure, self.meters, self.path, self.name) = (mode, isModeSure, meters, path, name)
    }
}

/// Everything a file says, before anything is believed.
public struct RawHistory: Codable, Sendable {
    public var visits: [RawVisit] = []
    public var movements: [RawMovement] = []
    /// Samples that belong to no movement yet.
    public var samples: [Sample] = []
    /// Records that could not be read. The rest of the file is still used.
    public var unreadable = 0
    /// Every movement in the file is a journey, also the ones right after each other.
    public var isRouteFile = false

    public init() {}
    public var isEmpty: Bool { visits.isEmpty && movements.isEmpty && samples.isEmpty }
}

public enum ImportProblem: Error, Equatable, Sendable {
    /// Not a file Milebook knows.
    case unknownFormat
    case empty
    /// Google's settings file or another file that comes with the export and holds no travels.
    case noTravels
    case zip
    case wrongPassword
    /// A route with no dates in it: the person has to say when it was.
    case needsDate
    /// A backup from a later Milebook than this one.
    case newerBackup
    /// The person wanted to open a backup, and this is another file.
    case notBackup
}
