import MilebookCore
import SwiftUI

struct HomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("MILEBOOK").mbType(.wordmark).foregroundStyle(MB.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink(value: Page.notifications) {
                        Image(systemName: "bell").font(.system(size: 20)).foregroundStyle(MB.Colors.textPrimary)
                            .frame(width: MB.Size.touchTarget, height: MB.Size.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Notifications")
                    .accessibilityIdentifier("bell")
                    .padding(.trailing, -6)
                }
                .padding(.horizontal, 18)
                .padding(.top, -2)

                if model.home.isEmpty { empty } else { full }
            }
        }
        .coversStatusBar()
    }

    private func miles(_ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.text.text(model.home.totals.lifetime.total)).mbType(.homeMiles)
                .foregroundStyle(MB.Colors.textPrimary)
                .padding(.top, -2)
                .padding(.bottom, -5)
            Text(caption).mbType(.body).foregroundStyle(MB.Colors.textSecondary)
        }
        .padding(.horizontal, 18)
        .accessibilityElement(children: .combine)
    }

    // MARK: With travels

    @ViewBuilder private var full: some View {
        let home = model.home
        miles("All time")
        RecordedEstimated(sum: home.totals.lifetime, text: model.text)
            .padding(.horizontal, 18)
            .padding(.top, 7)

        WorldMap(flights: home.flights, cities: home.places.cities.map(\.coordinate), latest: home.recentTrip?.end?.coordinate)
            .padding(.top, 17)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("World map with \(home.flights.count) flight routes and \(home.places.cities.count) cities.")

        // At the largest text sizes the three counts go under each other.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Spacing.row)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            count(home.places.countries.count, "Countries", .countries)
            if !textSize.isAccessibilitySize { divider }
            count(home.places.states.count, "States", .states)
            if !textSize.isAccessibilitySize { divider }
            count(home.places.cities.count, "Cities", .cities)
        }
        .padding(.leading, 18)
        .padding(.top, 17)

        if let trip = home.recentTrip { recent(trip) }
    }

    private func count(_ value: Int, _ name: String, _ list: PlaceList) -> some View {
        NavigationLink(value: Page.places(list)) { StatValue(value: value, name: name) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("count-\(name)")
    }

    private var divider: some View {
        MB.Colors.divider.frame(width: MB.Size.hairline, height: 45).padding(.trailing, 19)
    }

    @ViewBuilder private func recent(_ detail: TripDetail) -> some View {
        let dates = tripDates(detail)
        Group {
            if let photo = detail.trip.coverPhoto {
                PhotoCard(photo: photoAsset(photo), overline: "Recent trip", title: detail.trip.name,
                          detail: "\(dates)   \(model.text.text(detail.distance.total))") {
                    // Keeps the text clear of the play button, which sits on top of the card.
                    Color.clear.frame(width: 44, height: 44)
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(detail.trip.name).mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                        Text("\(dates)   \(model.text.text(detail.distance.total))").mbType(.label).foregroundStyle(MB.Colors.textSecondary)
                    }
                    Spacer()
                    Chevron()
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.paths[.home, default: []].append(.trip(detail.trip.id, playing: false)) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Recent trip, \(detail.trip.name), \(dates), \(model.text.spoken(detail.distance))")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("recent-trip")
        .overlay(alignment: .bottomTrailing) {
            if detail.trip.coverPhoto != nil {
                Button { model.paths[.home, default: []].append(.trip(detail.trip.id, playing: true)) } label: {
                    RoundIcon(symbol: "play.fill", size: 40, overPhoto: true)
                }
                .buttonStyle(.plain)
                .padding(EdgeInsets(top: 0, leading: 0, bottom: 12, trailing: 8))
                .accessibilityLabel("Play the route of \(detail.trip.name)")
                .accessibilityIdentifier("play")
            }
        }
        .padding(.horizontal, MB.Spacing.margin)
        .padding(.top, 17)
        .padding(.bottom, 17)
    }

    // MARK: Nothing yet

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            miles("Your miles will add up here")
            WorldMap()
                .padding(.top, 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Spacing.tight) {
                Text("No travels yet").mbType(.tripName).foregroundStyle(MB.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("See how Milebook looks once it knows where you have been. The example is made up, and you can remove it at any time.")
                    .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                Button("See an example") { withAnimation { model.loadExample() } }
                    .buttonStyle(.main)
                    .padding(.top, MB.Spacing.row)
                    .accessibilityIdentifier("see-example")
            }
            .padding(.horizontal, MB.Spacing.margin)
            .padding(.vertical, MB.Spacing.section)
        }
    }
}

@MainActor func tripDates(_ detail: TripDetail) -> String {
    guard let first = detail.legs.first?.journey, let last = detail.legs.last?.journey else { return "" }
    return DateText.range(first.startedAt, last.startedAt, timeZone: first.timeZone)
}

/// The example names its photo; the picture itself is in the asset catalog.
func photoAsset(_ name: String) -> String {
    name == "example-maroon-bells" ? "ExampleMaroonBells" : name
}
