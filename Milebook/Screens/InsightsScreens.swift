import MilebookCore
import SwiftUI

/// One year in numbers.
struct InsightsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var picked: Int?
    @State private var month: Int?

    var body: some View {
        let atlas = model.atlas
        if let year = picked.flatMap({ atlas.totals.byYear[$0] == nil ? nil : $0 }) ?? atlas.years.last {
            let sum = atlas.totals.byYear[year]!, unit = model.text.unit.meters
            let months = (1...12).map { (atlas.totals.byMonth[year * 100 + $0]?.total ?? 0) / unit }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Insights").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                        Spacer()
                        NavigationLink(value: Page.settings) { PlainIcon(symbol: "gearshape") }.buttonStyle(.plain).accessibilityLabel("Settings").accessibilityIdentifier("settings")
                    }
                    .padding(.trailing, -10).padding(.top, 3).frame(height: 47)
                    if isRecapTime, let recap = atlas.recap(model.today.month == 1 ? model.today.year - 1 : model.today.year) { banner(recap.year) }
                    Text(model.text.text(sum.total)).mbType(.yearMiles).foregroundStyle(MB.Colors.textPrimary).padding(.top, -6).padding(.bottom, -7)
                    let kinds = ExplainsKinds(hasSign: false) { Text(parts(sum)).mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) { yearMenu(year); Spacer(); kinds.fixedSize() }
                        // Large text gets a line of its own.
                        VStack(alignment: .leading, spacing: 2) { yearMenu(year); kinds }
                    }
                    MonthBars(values: months, selected: .init(get: { month ?? firstMonth(year, months) }, set: { month = $0 }), spokenUnit: model.text.unit == .miles ? "miles" : "kilometers")
                        .padding(.leading, -11).padding(.top, 24).padding(.bottom, 14)
                    Hairline()
                    Text("How you got around").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, 10).padding(.bottom, 9).accessibilityAddTraits(.isHeader)
                    modes(year, sum.total)
                    VStack(spacing: 0) {
                        Hairline()
                        row("Passport", passport, .passport)
                        row("Activity", travelDays(year) == 1 ? "1 day with travel" : "\(travelDays(year).formatted()) days with travel", .activity(year))
                        row("All time", model.text.text(atlas.totals.lifetime.total), .allTime)
                        row("Milestones", "\(atlas.milestones(model.text).count { $0.reached != nil }) reached", .milestones)
                        // The one at the top is for the year that ends, so the others are here.
                        if !isRecapTime || year != (model.today.month == 1 ? model.today.year - 1 : model.today.year) {
                            Button { model.recapYear = year } label: { LinkRow(title: "Your \(String(year)) recap") }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("recap")
                            Hairline()
                        }
                    }
                    .padding(.top, 14)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, MB.Spacing.section)
            }
            .coversStatusBar()
        } else {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    NavigationLink(value: Page.settings) { PlainIcon(symbol: "gearshape") }.buttonStyle(.plain).accessibilityLabel("Settings").accessibilityIdentifier("settings")
                }
                .padding(.horizontal, 8)
                NothingYet(title: "Insights", explanation: "Your miles by year, month and way of traveling will show here.")
            }
        }
    }

    /// The recap comes up by itself while the year ends and the next one begins.
    private var isRecapTime: Bool { (model.today.month == 12 && model.today.parts.day >= 15) || model.today.month == 1 }

    private func banner(_ year: Int) -> some View {
        Button { model.recapYear = year } label: {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your \(String(year))").mbType(.memoryPlace)
                    Text("The year as a short story").mbType(.caption)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .bold)).foregroundStyle(MB.Colors.recapBackground).frame(width: 38, height: 38).background(MB.Colors.onRecap, in: Circle())
            }
            .foregroundStyle(MB.Colors.onRecap)
            .padding(.horizontal, MB.Spacing.margin).padding(.vertical, 12)
            .background(MB.Colors.recapBackground, in: RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.top, 4).padding(.bottom, 26)
        .accessibilityIdentifier("recap")
    }

    private func yearMenu(_ year: Int) -> some View {
        Menu {
            Picker("Year", selection: .init(get: { year }, set: { picked = $0; month = nil })) {
                ForEach(model.atlas.years.reversed(), id: \.self) { Text(String($0)).tag($0) }
            }
        } label: {
            HStack(spacing: 7) { Text(String(year)).mbType(.body).fontWeight(.semibold); Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)) }
                .foregroundStyle(MB.Colors.textPrimary).frame(minHeight: 44).contentShape(Rectangle())
        }
        .padding(.vertical, -6)
        .accessibilityLabel("Year \(String(year))")
        .accessibilityIdentifier("year")
    }

    private func parts(_ sum: DistanceSum) -> String {
        let p = model.text.parts(sum)
        if p.estimated == 0 { return "All recorded" }
        if p.recorded == 0 { return "All estimated" }
        return "\(p.recorded.formatted()) recorded, \(p.estimated.formatted()) estimated"
    }

    /// The month of the latest trip in that year, or the one with the most miles.
    private func firstMonth(_ year: Int, _ values: [Double]) -> Int {
        if let trip = model.atlas.trips.first(where: { model.atlas.journeys(in: $0.id).first?.day.year == year }), let day = model.atlas.journeys(in: trip.id).first?.day { return day.month - 1 }
        return values.indices.max { values[$0] < values[$1] } ?? 0
    }

    private func modes(_ year: Int, _ total: Double) -> some View {
        let all = (model.atlas.totals.byModeInYear[year] ?? [:]).map { ($0.key, $0.value.total) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }, top = all.first?.1 ?? 1
        return Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(all, id: \.0) { mode, meters in
                GridRow {
                    ModeIcon(mode: mode).foregroundStyle(MB.Colors.textPrimary).padding(.trailing, 9)
                    Text(mode == .unknown ? "Not sure" : mode.name).mbType(.label, maxLines: 1).foregroundStyle(MB.Colors.textPrimary).padding(.trailing, 13)
                    Text(model.text.short(meters)).mbType(.label, maxLines: 1).foregroundStyle(MB.Colors.textPrimary).gridColumnAlignment(.trailing).padding(.trailing, 14)
                    GeometryReader { space in
                        Capsule().fill(MB.Colors.fill)
                        // The bars show each part against the whole year, a little stretched so that the largest one still has room.
                        Capsule().fill(MB.Colors.accent).frame(width: max(space.size.width * meters / max(total, top * 1.12) * min(total / top * 0.89, 1.68), 5))
                    }
                    .frame(height: 9.5)
                    Text(((meters / model.text.unit.meters).rounded() / max((total / model.text.unit.meters).rounded(), 1)).formatted(.percent.precision(.fractionLength(1)))).mbType(.label, maxLines: 1).foregroundStyle(MB.Colors.textSecondary).frame(minWidth: 58, alignment: .trailing).fixedSize()
                }
                .frame(minHeight: 34)
                .accessibilityElement(children: .combine)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var passport: String {
        let c = model.atlas.counts
        let parks = c.parks.count == 1 ? "1 park" : "\(c.parks.count) parks", states = c.states.count == 1 ? "1 state" : "\(c.states.count) states"
        if !c.parks.isEmpty && !c.states.isEmpty { return "\(parks), \(states)" }
        return c.states.isEmpty ? (c.countries.count == 1 ? "1 country" : "\(c.countries.count) countries") : states
    }

    private func travelDays(_ year: Int) -> Int { model.atlas.byDay.keys.count { Day(number: $0).year == year } }

    private func row(_ title: String, _ value: String, _ page: Page) -> some View {
        VStack(spacing: 0) {
            NavigationLink(value: page) {
                HStack(spacing: MB.Spacing.row) {
                    Text(title).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
                    Spacer(minLength: 0)
                    Text(value).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    Chevron()
                }
                .frame(minHeight: 55)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityIdentifier("insights-\(title)")
            Hairline()
        }
    }
}

/// The whole history in one view.
struct AllTimeScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let totals = model.atlas.totals, unit = model.text.unit.meters, years = model.atlas.years
        let all = years.isEmpty ? [] : Array(years.first!...years.last!)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    MoreMenu {
                        Button("Milestones", systemImage: "flag") { model.go(.milestones) }
                        Button("Save a copy", systemImage: "square.and.arrow.up") { model.go(.export) }
                    }
                }
                .padding(.horizontal, -5).padding(.top, 3)
                Text(model.text.text(totals.lifetime.total)).mbType(.yearMiles).foregroundStyle(MB.Colors.textPrimary).padding(.top, -6).padding(.bottom, -5).accessibilityAddTraits(.isHeader)
                Text("All time, \(around(totals.lifetime.total))").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                if all.count > 1 {
                    let sums = all.reduce(into: [0.0]) { $0.append($0.last! + (totals.byYear[$1]?.total ?? 0) / unit) }
                    GrowthChart(totals: sums, years: all).padding(.top, 34).padding(.bottom, 13).padding(.leading, -2)
                    Hairline()
                } else { Color.clear.frame(height: MB.Spacing.margin) }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { title; Spacer(); legend }
                    VStack(alignment: .leading, spacing: 4) { title; legend }
                }
                .padding(.top, 12).padding(.bottom, 5)
                bars(all, totals, unit)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.section)
        }
        .coversStatusBar()
    }

    private var title: some View { Text("By year").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader).fixedSize() }

    private var legend: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) { MB.Colors.accent.frame(width: 15, height: 8.5); Text("Recorded") }
            HStack(spacing: 6) { Stripes().frame(width: 15, height: 8.5).clipped(); Text("Estimated") }
        }
        .mbType(.caption, maxLines: 1).foregroundStyle(MB.Colors.textSecondary).fixedSize()
        .accessibilityHidden(true)
    }

    private func bars(_ years: [Int], _ totals: Totals, _ unit: Double) -> some View {
        let top = totals.byYear.values.map(\.total).max() ?? 1
        return VStack(spacing: 0) {
            ForEach(years.reversed(), id: \.self) { year in
                let sum = totals.byYear[year] ?? .zero, isLast = year == years.last
                HStack(spacing: 4) {
                    Text(String(year)).mbType(.label, maxLines: 1).fontWeight(isLast ? .bold : .medium).frame(minWidth: 38, alignment: .leading).fixedSize()
                    GeometryReader { space in
                        let w = space.size.width, solid = w * sum.recorded / top, striped = w * sum.estimated / top
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(MB.Colors.fill)
                        HStack(spacing: 1) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(MB.Colors.accent).frame(width: max(solid, sum.recorded > 0 ? 3 : 0))
                            if striped > 1 { Stripes().frame(width: striped).clipped() }
                        }
                    }
                    .frame(height: 15)
                    Text(model.text.number(sum.total)).mbType(.label, maxLines: 1).fontWeight(isLast ? .bold : .medium).frame(minWidth: 75, alignment: .trailing).fixedSize()
                }
                .foregroundStyle(MB.Colors.textPrimary)
                .frame(minHeight: 25)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(String(year)), \(model.text.spoken(sum))")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func around(_ meters: Double) -> String {
        let times = meters / Atlas.aroundTheEarth
        if times >= 1.5 { return "about \(Int(times.rounded())) times around the Earth" }
        if times >= 0.95 { return "about once around the Earth" }
        return times < 0.01 ? "just getting started" : "\(times.formatted(.percent.precision(.fractionLength(0)))) of the way around the Earth"
    }
}

/// Twelve small calendars. The darker the blue, the more miles.
struct ActivityScreen: View {
    @Environment(AppModel.self) private var model
    @State var year: Int
    @State private var chosen: Day?

    var body: some View {
        let years = model.atlas.years, day = chosen.flatMap { $0.year == year ? $0 : nil } ?? firstDay
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    BackButton()
                    Spacer()
                    MoreMenu { Picker("Year", selection: $year) { ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) } } }
                }
                .padding(.horizontal, -5).padding(.top, 3)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("Activity").mbType(.screenTitle, maxLines: 1).foregroundStyle(MB.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                    Spacer()
                    step(-1, "chevron.left", "Year before", years)
                    Text(String(year)).mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                    step(1, "chevron.right", "Next year", years)
                }
                .padding(.trailing, years.contains { $0 > year } ? -12 : 0)
                .padding(.bottom, 6)
                Grid(alignment: .topLeading, horizontalSpacing: 13, verticalSpacing: 4) {
                    ForEach(0..<4, id: \.self) { row in GridRow { ForEach(1...3, id: \.self) { MiniMonth(year: year, month: row * 3 + $0, chosen: day) { chosen = $0 } } } }
                }
                Hairline().padding(.top, 10)
                if let day { about(day) }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, MB.Spacing.margin)
        }
        .coversStatusBar()
    }

    /// A day of the latest trip of the year in its middle, or the busiest day.
    private var firstDay: Day? {
        if let trip = model.atlas.trips.first(where: { model.atlas.journeys(in: $0.id).first?.day.year == year }) {
            let legs = model.atlas.journeys(in: trip.id)
            return legs[min(4, legs.count - 1)].day
        }
        return model.atlas.byDay.filter { Day(number: $0.key).year == year }.max { $0.value.total < $1.value.total }.map { Day(number: $0.key) }
    }

    @ViewBuilder private func step(_ by: Int, _ symbol: String, _ name: String, _ years: [Int]) -> some View {
        if let next = by < 0 ? years.last(where: { $0 < year }) : years.first(where: { $0 > year }) {
            Button { year = next } label: {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(MB.Colors.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.horizontal, -5).accessibilityLabel(name)
        }
    }

    private func about(_ day: Day) -> some View {
        let journeys = model.atlas.journeys(on: day).filter { $0.counted.total > 0 }, main = journeys.max { $0.distance.total < $1.distance.total }
        return Button { model.go(.day(day)) } label: {
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: -3) {
                    Text(day.noon.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.wide).month(.wide).day())).mbType(.caption, maxLines: 1).foregroundStyle(MB.Colors.textSecondary)
                    Text(model.text.short(model.atlas.byDay[day.number]?.total ?? 0)).mbType(.totalMiles).foregroundStyle(MB.Colors.textPrimary)
                }
                .frame(minWidth: 140, alignment: .leading)
                MB.Colors.divider.frame(width: MB.Size.hairline, height: 62).padding(.horizontal, 17)
                VStack(alignment: .leading, spacing: 13) {
                    if let main {
                        Label { Text(journeys.count > 1 && main.name == nil && main.fromPlaceID == nil ? "\(journeys.count) journeys" : model.atlas.title(main)).lineLimit(2) } icon: { PinIcon().frame(width: 24, height: 20) }
                        Label { Text(travelTime(journeys)) } icon: { ModeIcon(mode: main.mode) }
                    } else { Text("No travel on this day") }
                }
                .mbType(.label).foregroundStyle(MB.Colors.textPrimary)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.top, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this day in the timeline")
        .accessibilityIdentifier("activity-day")
    }
}

private struct MiniMonth: View {
    @Environment(AppModel.self) private var model
    let year: Int, month: Int
    let chosen: Day?
    let choose: (Day) -> Void

    var body: some View {
        let first = Day(year: year, month: month, day: 1), days = Day.daysIn(year: year, month: month), lead = first.weekday
        let byDay = model.atlas.byDay
        VStack(alignment: .leading, spacing: 6) {
            Text(Calendar.current.standaloneMonthSymbols[month - 1]).mbType(.caption, maxLines: 1).fontWeight(.bold).foregroundStyle(MB.Colors.textPrimary)
            GeometryReader { space in
                let step = space.size.width / 7 + 0.35, side = step - 2.6
                Canvas { context, _ in
                    for d in 0..<days {
                        let i = lead + d, day = first + d, isOn = day == chosen
                        var r = CGRect(x: Double(i % 7) * step, y: Double(i / 7) * step, width: side, height: side)
                        if isOn { r = r.insetBy(dx: -1.4, dy: -1.4) }
                        let miles = (byDay[day.number]?.total ?? 0) / 1609.344
                        context.fill(Path(roundedRect: r, cornerRadius: 3.4, style: .continuous), with: .color(isOn ? MB.Colors.selected : MB.Colors.activity(miles: miles).fill))
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { p in
                    let i = Int(p.y / step) * 7 + min(Int(p.x / step), 6) - lead
                    if i >= 0, i < days { choose(first + i) }
                }
            }
            .aspectRatio(7 / 6.0, contentMode: .fit)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Calendar.current.standaloneMonthSymbols[month - 1])
        .accessibilityValue(spoken(first, days))
        .accessibilityAdjustableAction { way in
            let known = (0..<days).map { first + $0 }.filter { byDay[$0.number] != nil }
            guard !known.isEmpty else { return }
            let i = known.firstIndex { $0 == chosen } ?? -1
            choose(known[min(max(way == .increment ? i + 1 : i - 1, 0), known.count - 1)])
        }
        .accessibilityIdentifier("month-\(month)")
    }

    private func spoken(_ first: Day, _ days: Int) -> String {
        let miles = (0..<days).map { model.atlas.byDay[first.number + $0]?.total ?? 0 }
        return "\(miles.count { $0 > 0 }) days with travel, \(model.text.text(miles.reduce(0, +)))"
    }
}

/// What has been reached, and what comes next.
struct MilestonesScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let all = model.atlas.milestones(model.text), ahead = all.filter { $0.reached == nil }, reached = all.filter { $0.reached != nil }
        TitledPage(title: "Milestones", detail: reached.isEmpty ? "The first ones come quickly." : "\(reached.count) reached") {
            if all.isEmpty { Text("Milestones show up as soon as Milebook knows your first miles.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
            if !ahead.isEmpty {
                Text("Next").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                ForEach(ahead) { m in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(m.title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                            Spacer()
                            Text(m.progress.formatted(.percent.precision(.fractionLength(0)))).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
                        }
                        GeometryReader { space in
                            Capsule().fill(MB.Colors.fill)
                            Capsule().fill(MB.Colors.accent).frame(width: max(space.size.width * m.progress, 8))
                        }
                        .frame(height: 8)
                    }
                    .padding(.vertical, 11)
                    .accessibilityElement(children: .combine)
                    Hairline()
                }
            }
            if !reached.isEmpty {
                Text("Reached").mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary).padding(.top, MB.Spacing.section).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                ForEach(reached) { m in
                    HStack(spacing: 14) {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(MB.Colors.onAccent).frame(width: 29, height: 29).background(MB.Colors.accent, in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.title).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                            Text(m.detail).mbType(.caption).foregroundStyle(MB.Colors.textSecondary)
                        }
                        Spacer(minLength: 0)
                        if let day = m.reached { Text(day.noon.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day().year())).mbType(.caption).foregroundStyle(MB.Colors.textSecondary) }
                    }
                    .padding(.vertical, 11)
                    .accessibilityElement(children: .combine)
                    Hairline()
                }
            }
        }
    }
}
