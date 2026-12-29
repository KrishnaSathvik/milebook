import Foundation

/// Something worth remembering, reached or still ahead.
public struct Milestone: Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    /// The day it was reached. Nil when it is still ahead.
    public var reached: Day?
    /// How far along it is, from 0 to 1.
    public var progress: Double
}

extension Atlas {
    /// Reached ones first, newest on top, then the nearest ones ahead.
    public func milestones(_ text: DistanceText) -> [Milestone] {
        guard !isEmpty else { return [] }
        var all: [Milestone] = []
        // Miles, in the unit the person uses.
        let unit = text.unit.meters, name = text.unit == .miles ? "miles" : "kilometers"
        var steps: [(Double, String, String)] = [1_000, 10_000, 25_000, 50_000, 100_000, 250_000, 500_000, 1_000_000].map {
            ($0 * unit, "\(Int($0).formatted(.number.locale(text.locale))) \(name)", "All travel together")
        }
        steps.append((Self.aroundTheEarth, "Once around the Earth", "\(text.text(Self.aroundTheEarth)) along the equator"))
        steps.append((384_400_000, "As far as the Moon", text.text(384_400_000)))
        steps.sort { $0.0 < $1.0 }
        var sum = 0.0, next = 0
        for day in byDay.keys.sorted() {
            sum += byDay[day]!.total
            while next < steps.count, sum >= steps[next].0 {
                all.append(Milestone(id: "miles-\(steps[next].1)", title: steps[next].1, detail: steps[next].2, reached: Day(number: day), progress: 1))
                next += 1
            }
        }
        if next < steps.count { all.append(Milestone(id: "miles-\(steps[next].1)", title: steps[next].1, detail: steps[next].2, progress: sum / steps[next].0)) }

        func count(_ areas: [PlaceCounts.Area], _ goals: [Int], _ one: String, _ many: String, _ detail: String) {
            let days = areas.map(\.first).sorted()
            for (i, goal) in goals.enumerated() {
                let title = goal == 1 ? one : "\(goal) \(many)"
                if days.count >= goal { all.append(Milestone(id: "\(many)-\(goal)", title: title, detail: detail, reached: days[goal - 1], progress: 1)) } else {
                    if i == 0 || days.count >= goals[i - 1] { all.append(Milestone(id: "\(many)-\(goal)", title: title, detail: "\(days.count) so far", progress: Double(days.count) / Double(goal))) }
                }
            }
        }
        count(counts.countries, [2, 5, 10, 25, 50, 100], "First country", "countries", "Countries you visited")
        if !counts.states.isEmpty { count(counts.states, [10, 25, 50], "First state", "US states", "States you visited, not only passed through") }
        if !counts.parks.isEmpty { count(counts.parks, [1, 5, 10, 25, 63], "First national park", "national parks", "US national parks you visited") }
        let continents = Dictionary(grouping: counts.countries.compactMap { a in Continent.of(a.code).map { ($0, a.first) } }) { $0.0 }
        count(continents.map { PlaceCounts.Area(code: $0.key.rawValue, first: $0.value.map(\.1).min()!, days: 1) }, [2, 4, 6], "", "continents", "Continents you visited")
        if let first = days.first, let last = days.last {
            for goal in [5, 10, 20] {
                let p = first.parts, day = Day(year: p.year + goal, month: p.month, day: min(p.day, 28))
                if day <= last { all.append(Milestone(id: "years-\(goal)", title: "\(goal) years of travels", detail: "Since \(p.year)", reached: day, progress: 1)) }
            }
        }
        return all.filter { $0.reached != nil }.sorted { ($1.reached!, $0.title) < ($0.reached!, $1.title) }
            + all.filter { $0.reached == nil }.sorted { $0.progress > $1.progress }
    }

    public static let aroundTheEarth = 40_075_017.0
}

public enum Continent: String, CaseIterable, Sendable {
    case africa = "Africa", antarctica = "Antarctica", asia = "Asia", europe = "Europe", northAmerica = "North America", oceania = "Oceania", southAmerica = "South America"

    public static func of(_ country: String) -> Continent? { byCountry[country] }

    private static let byCountry: [String: Continent] = {
        var result: [String: Continent] = [:]
        for (continent, codes) in lists { for c in codes.split(separator: " ") { result[String(c)] = continent } }
        return result
    }()

    private static let lists: [Continent: String] = [
        .asia: "AE AF AM AZ BD BH BN BT CN CY GE HK ID IL IN IQ IR JO JP KG KH KP KR KW KZ LA LB LK MM MN MO MV MY NP OM PH PK PS QA SA SG SY TH TJ TL TM TR TW UZ VN YE",
        .southAmerica: "AR BO BR CL CO EC FK GF GY PE PY SR UY VE",
        .africa: "AO BF BI BJ BW CD CF CG CI CM CV DJ DZ EG EH ER ET GA GH GM GN GQ GW KE KM LR LS LY MA MG ML MR MU MW MZ NA NE NG RE RW SC SD SH SL SN SO SS ST SZ TD TG TN TZ UG YT ZA ZM ZW",
        .europe: "AD AL AT AX BA BE BG BY CH CZ DE DK EE ES FI FO FR GB GG GI GR HR HU IE IM IS IT JE LI LT LU LV MC MD ME MK MT NL NO PL PT RO RS RU SE SI SK SM UA VA XK",
        .northAmerica: "AG AI AW BB BL BM BQ BS BZ CA CR CU CW DM DO GD GL GP GT HN HT JM KN KY LC MF MQ MS MX NI PA PM PR SV SX TC TT US VC VG VI",
        .oceania: "AS AU CK FJ FM GU KI MH MP NC NF NR NU NZ PF PG PN PW SB TO TV VU WF WS",
        .antarctica: "AQ BV GS HM TF",
    ]
}

/// One year as a story.
public struct Recap: Hashable, Sendable {
    public var year: Int
    public var distance: DistanceSum
    public var previous: Double?
    public var byMode: [(mode: TravelMode, meters: Double)]
    public var journeys: Int
    public var travelDays: Int
    public var travelTime: Double
    /// 1 to 12.
    public var busiestMonth: Int?
    public var newCountries: [String], newStates: [String], newParks: [String]
    public var newCities: Int
    public var countries: Int, states: Int
    public var longest: Journey?
    /// The trip with the most miles that has a route to draw.
    public var bestTrip: Trip?
    public var trips: [Trip]

    public static func == (a: Recap, b: Recap) -> Bool { a.year == b.year && a.distance == b.distance && a.journeys == b.journeys && a.bestTrip == b.bestTrip }
    public func hash(into h: inout Hasher) { h.combine(year); h.combine(distance) }
}

extension Atlas {
    public func recap(_ year: Int) -> Recap? {
        guard let distance = totals.byYear[year], distance.total > 0 else { return nil }
        let mine = journeys.filter { $0.day.year == year && $0.counted.total > 0 }
        let inYear = trips.filter { journeys(in: $0.id).first?.day.year == year }
        func visited(_ key: (Place) -> String?) -> Int {
            Set(visits.filter { !$0.onlyPassedThrough && Day($0.arrivedAt, in: $0.timeZone).year == year }.compactMap { v in self.places[v.placeID].flatMap(key) }).count
        }
        // A trip in a car says more on a map than a line between two airports.
        let best = inYear.max { a, b in
            func score(_ t: Trip) -> Double {
                let legs = journeys(in: t.id)
                return legs.filter { $0.mode != .plane }.reduce(0) { $0 + $1.counted.total } * (legs.count > 2 ? 4 : 1)
            }
            return score(a) < score(b)
        }
        return Recap(
            year: year, distance: distance, previous: totals.byYear[year - 1]?.total,
            byMode: (totals.byModeInYear[year] ?? [:]).map { ($0.key, $0.value.total) }.sorted { $0.1 > $1.1 },
            journeys: mine.count, travelDays: byDay.keys.count { Day(number: $0).year == year }, travelTime: mine.reduce(0) { $0 + $1.travelTime },
            busiestMonth: (1...12).max { (totals.byMonth[year * 100 + $0]?.total ?? 0) < (totals.byMonth[year * 100 + $1]?.total ?? 0) },
            newCountries: counts.countries.filter { $0.first.year == year }.map(\.code), newStates: counts.states.filter { $0.first.year == year }.map(\.code),
            newParks: counts.parks.filter { $0.first.year == year }.map(\.code), newCities: counts.cities.count { $0.first.year == year },
            countries: visited(\.country), states: visited { $0.country == "US" && $0.region != "DC" ? $0.region : nil },
            longest: mine.filter { $0.fromPlaceID != nil }.max { $0.counted.total < $1.counted.total }, bestTrip: best, trips: inYear)
    }

    /// Days in earlier years with something to remember, for one day of the calendar. Closest in the calendar first.
    public func memories(on day: Day) -> [(day: Day, entry: JournalEntry?, trip: Trip?)] {
        let today = day.parts
        func isSameDay(_ d: Day) -> Bool { let p = d.parts; return p.month == today.month && p.day == today.day && p.year < today.year }
        var result: [(day: Day, entry: JournalEntry?, trip: Trip?)] = entries.filter { isSameDay($0.day) }.map { ($0.day, $0, trip($0.tripID)) }
        for d in days.reversed() where isSameDay(d) {
            if result.contains(where: { $0.day == d }) { continue }
            if let j = journeys(on: d).first(where: { $0.tripID != nil }) { result.append((d, nil, trip(j.tripID))) }
        }
        return result
    }
}
