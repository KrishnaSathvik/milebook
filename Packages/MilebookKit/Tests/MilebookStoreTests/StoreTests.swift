import Foundation
import MilebookCore
import Testing
@testable import MilebookStore

@Suite struct StoreTests {
    let text = DistanceText(unit: .miles, locale: Locale(identifier: "en_US"))

    @Test func aNewHistoryIsEmpty() throws {
        let home = try TravelStore.inMemory().home()
        #expect(home.isEmpty && !home.isExample && home.recentTrip == nil)
    }

    @Test func theExampleSurvivesTheDatabase() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        try store.loadExample() // twice is the same as once
        let home = try store.home()
        let p = text.parts(home.totals.lifetime)
        #expect(p.total == 148_206 && p.recorded == 121_940 && p.estimated == 26_266)
        #expect(home.places.countries.count == 8 && home.places.states.count == 25 && home.places.cities.count == 143)
        #expect(home.flights.count == 12 && home.flights.filter(\.isEstimated).count == 3)
        #expect(home.isExample)
        #expect(home.recentTrip?.trip.name == "Colorado loop")
        #expect(home.recentTrip?.stops.map(\.name) == ["Denver", "Estes Park", "Steamboat Springs", "Glenwood Springs", "Aspen", "Vail"])
        #expect(home.recentTrip?.end?.name == "Denver")
        #expect(home.recentTrip?.legs[4].journey.movingTime == 11_100)
        let route = home.recentTrip!.legs.flatMap(\.route).reduce(0) { $0 + $1.meters }
        #expect(text.whole(route) == 552)
    }

    @Test func removingTheExampleLeavesNothingBehind() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        try store.removeExample()
        #expect(try store.home() == HomeSummary())
    }

    @Test func removingTheExampleKeepsYourOwnJourneys() throws {
        let store = try TravelStore.inMemory()
        let mine = Source(kind: .byHand, name: "By hand", importedAt: .now)
        let drive = Journey(sourceID: mine.id, mode: .car, startedAt: .now, endedAt: .now, timeZone: "America/Chicago",
                            distance: DistanceSum(recorded: 5000))
        try store.loadExample()
        try store.save(source: mine, places: [], visits: [], trips: [], journeys: [drive], routes: [:])
        try store.removeExample()
        #expect(try store.totals().lifetime == DistanceSum(recorded: 5000))
    }

    @Test func renaming() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        try store.rename(trip: ExampleData.coloradoTripID, to: "  Mountain week ")
        #expect(try store.trip(ExampleData.coloradoTripID)?.trip.name == "Mountain week")
        try store.rename(trip: ExampleData.coloradoTripID, to: "   ")
        #expect(try store.trip(ExampleData.coloradoTripID)?.trip.name == "Mountain week")
    }

    @Test func itIsStillThereNextTime() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try TravelStore.onDisk(folder: folder).loadExample()
        #expect(try TravelStore.onDisk(folder: folder).home().isExample)
    }
}
