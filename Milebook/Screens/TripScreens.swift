import MilebookCore
import SwiftUI

/// Every trip, newest first.
struct TripsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var adds = false

    var body: some View {
        let atlas = model.atlas
        let shown = search.trimmingCharacters(in: .whitespaces).isEmpty ? atlas.trips : atlas.search(search).trips
        TitledPage(title: "Trips") {
            MoreMenu {
                Button("Add a journey", systemImage: "plus") { adds = true }
                Button("Look for trips again", systemImage: "arrow.clockwise") { model.perform { try $0.regroup() } }
            }
        } content: {
            if atlas.trips.isEmpty {
                Text("A trip is made by itself when you spend a night away from home. You can also add an old one by hand.")
                    .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.bottom, MB.Spacing.margin)
                Button("Add a journey") { adds = true }.buttonStyle(.main)
            } else {
                SearchField(prompt: "Search trips", text: $search).padding(.horizontal, -2).padding(.top, -4).padding(.bottom, 16)
                PhotoOffer(place: .trips).padding(.horizontal, -2).padding(.bottom, 16)
                if shown.isEmpty {
                    Text("No trip goes by that name. Try a city or a state.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                }
                ForEach(shown) { trip in
                    if let detail = atlas.detail(trip.id) {
                        NavigationLink(value: Page.trip(trip.id, playing: false)) { card(detail) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("trip-\(trip.name)")
                        if trip.id != shown.last?.id { Hairline().padding(.vertical, 12) }
                    }
                }
            }
        }
        .sheet(isPresented: $adds) { AddJourneySheet() }
    }

    /// The trip's photo, or its route on a map until it has one.
    @ViewBuilder private func card(_ detail: TripDetail) -> some View {
        let dates = tripDates(detail), miles = model.text.text(detail.distance.total)
        let route = detail.trip.coverPhoto == nil ? model.trip(detail.trip.id)?.legs.flatMap(\.route) ?? [] : []
        if detail.trip.coverPhoto != nil || !route.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let photo = detail.trip.coverPhoto { TravelPhoto(name: photo) } else {
                        RoutePicture(lines: route.lines(), stops: [route.last?.points.last].compactMap { $0 }, endsOrange: true, sides: 26)
                    }
                }
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
                .padding(.horizontal, -2)
                HStack(alignment: .firstTextBaseline) {
                    Text(detail.trip.name).mbType(.tripName)
                    Spacer()
                    Text(miles).mbType(.body)
                }
                .foregroundStyle(MB.Colors.textPrimary)
                .padding(.top, 7)
                Text(dates).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            // Nobody knows the way this trip went, so there is no map either.
            HStack(spacing: 15) {
                Image(systemName: mainMode(detail).symbol).font(.system(size: 25)).foregroundStyle(MB.Colors.textPrimary)
                    .frame(width: MB.Size.rowIcon, height: 52)
                VStack(alignment: .leading, spacing: 1) {
                    Text(detail.trip.name).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                    HStack {
                        Text(dates).foregroundStyle(MB.Colors.textSecondary)
                        Spacer(minLength: 4)
                        Text(miles).foregroundStyle(MB.Colors.textPrimary)
                    }
                    .mbType(.label)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func mainMode(_ detail: TripDetail) -> TravelMode {
        var miles: [TravelMode: Double] = [:]
        for leg in detail.legs { miles[leg.journey.mode, default: 0] += leg.journey.distance.total }
        return miles.max { $0.value < $1.value }?.key ?? .car
    }
}

struct TripScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tripID: UUID
    let startsPlaying: Bool
    @State private var playCount = 0
    @State private var opensMap = false
    @State private var edits = false
    @State private var choosesPhoto = false
    /// True once the cover photo has scrolled away from behind the clock.
    @State private var isPastCover = false
    @State private var isShown = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let detail = model.trip(tripID) {
            content(detail)
        } else {
            TitledPage(title: "This trip is gone", detail: "It was removed from your travels.") { EmptyView() }
        }
    }

    private func content(_ detail: TripDetail) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                top(detail)
                    .background {
                        GeometryReader { space in
                            let past = space.frame(in: .named("trip")).maxY < 100
                            Color.clear.onChange(of: past, initial: true) { isPastCover = past }
                        }
                    }
                if detail.trip.coverPhoto != nil || !hasMap(detail) { map(detail, height: 232) }
                ForEach(detail.legs) { leg in
                    NavigationLink(value: Page.journey(leg.id)) { row(leg) }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("day-\(detail.legs.firstIndex(of: leg)! + 1)")
                    if leg.id != detail.legs.last?.id { Hairline().padding(.horizontal, 18) }
                }
                let entries = model.atlas.entries.filter { $0.tripID == tripID }
                if !entries.isEmpty {
                    Hairline().padding(.horizontal, 18)
                    Button { model.go(entries.count == 1 ? .entry(entries[0].id) : .journal(tripID)) } label: { LinkRow(title: "Trip journal", value: entries.count == 1 ? "1 entry" : "\(entries.count) entries") }
                        .buttonStyle(RowButtonStyle()).padding(.horizontal, 18)
                        .accessibilityIdentifier("trip-journal")
                }
            }
        }
        .coordinateSpace(.named("trip"))
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            topButtons(detail)
                .background(isPastCover ? MB.Colors.background : .clear, ignoresSafeAreaEdges: .top)
        }
        .onAppear { (isShown, model.hasLightStatusBar) = (true, detail.trip.coverPhoto != nil && !isPastCover) }
        .onChange(of: isPastCover) { model.hasLightStatusBar = detail.trip.coverPhoto != nil && !isPastCover }
        .onChange(of: opensMap) { model.hasLightStatusBar = !opensMap && detail.trip.coverPhoto != nil && !isPastCover }
        .onDisappear { (isShown, model.hasLightStatusBar) = (false, false) }
        .fullScreenCover(isPresented: $opensMap) { FullMap(title: detail.trip.name, detail: detail).environment(model) }
        .sheet(isPresented: $edits) { EditTripSheet(tripID: tripID) { dismiss() } }
        .sheet(isPresented: $choosesPhoto) { TripPhotoSheet(tripID: tripID, photo: detail.trip.coverPhoto) { model.setCover($0, of: tripID) } }
        // A photo can also arrive while another page is on top of this one.
        .onChange(of: detail.trip.coverPhoto) { if isShown { model.hasLightStatusBar = detail.trip.coverPhoto != nil && !isPastCover } }
        .task {
            guard startsPlaying, playCount == 0 else { return }
            // Let the screen settle and the map load before the route starts moving.
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { playCount += 1 }
        }
    }

    private func topButtons(_ detail: TripDetail) -> some View {
        HStack {
            BackButton(overPhoto: detail.trip.coverPhoto != nil)
            Spacer()
            MoreMenu(overPhoto: detail.trip.coverPhoto != nil, isRound: true) {
                Button("Edit trip", systemImage: "pencil") { edits = true }
                Button(detail.trip.coverPhoto == nil ? "Add a photo" : "Change the photo", systemImage: "photo") { choosesPhoto = true }
                Button("Trip journal", systemImage: "book") { model.go(.journal(tripID)) }
                Button("Play the route", systemImage: "play") { model.go(.replay(.trip(tripID))) }
                Button("Share trip", systemImage: "square.and.arrow.up") { model.go(.share(tripID)) }
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 3)
    }

    private func hasMap(_ detail: TripDetail) -> Bool { detail.legs.contains { !$0.route.isEmpty } }

    /// The photo with the name on it. Until there is one, the map takes its place and the name goes under it.
    @ViewBuilder private func top(_ detail: TripDetail) -> some View {
        if detail.trip.coverPhoto != nil { cover(detail) } else {
            VStack(alignment: .leading, spacing: 0) {
                map(detail, height: 392, covered: UIEdgeInsets(top: 104, left: 0, bottom: 0, right: 0))
                VStack(alignment: .leading, spacing: 3) {
                    Text(detail.trip.name).mbType(.coverTitle).accessibilityAddTraits(.isHeader).foregroundStyle(MB.Colors.textPrimary)
                    let facts = VStack(alignment: .leading, spacing: 1) { Text(tripDates(detail)); Text(model.text.withKind(detail.distance)) }.mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center) { facts.fixedSize(); Spacer(minLength: MB.Spacing.row); addPhoto }
                        VStack(alignment: .leading, spacing: 6) { facts; addPhoto }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, hasMap(detail) ? 12 : 118)
                .padding(.bottom, 12)
                Hairline().padding(.horizontal, 18)
            }
        }
    }

    private var addPhoto: some View {
        Button { choosesPhoto = true } label: {
            HStack(spacing: 7) { Image(systemName: "photo").font(.system(size: 14, weight: .semibold)); Text("Add a photo").mbType(.button, maxLines: 1) }
                .foregroundStyle(MB.Colors.textPrimary)
                .padding(.horizontal, 13).frame(minHeight: 38)
                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(MB.Colors.buttonOutline, lineWidth: MB.Size.outline) }
                .frame(minHeight: MB.Size.touchTarget).contentShape(Rectangle())
        }
        .buttonStyle(.plain).fixedSize().accessibilityIdentifier("add-photo")
    }

    private func cover(_ detail: TripDetail) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(detail.trip.name).mbType(.coverTitle).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack { Text(tripDates(detail)); Spacer(); Text(model.text.withKind(detail.distance)) }
                VStack(alignment: .leading) { Text(tripDates(detail)); Text(model.text.withKind(detail.distance)) }
            }
            .mbType(.coverDetail)
        }
        .foregroundStyle(MB.Colors.onPhoto)
        .padding(.horizontal, 18)
        .padding(.top, 118)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: 262, alignment: .bottomLeading)
        .background { if let photo = detail.trip.coverPhoto { CoverPhoto(name: photo, shadesTop: true) } }
    }

    @ViewBuilder private func map(_ detail: TripDetail, height: CGFloat, covered: UIEdgeInsets = .zero) -> some View {
        if hasMap(detail) {
            RouteMap(lines: detail.legs.flatMap { $0.route.lines(check: $0.journey.needsCheck) }, stops: mapStops(detail), covered: covered, playCount: playCount,
                     summary: "\(detail.trip.name) on a map: \(model.text.spoken(detail.distance)), \(detail.stops.count) stops.")
                .frame(height: height)
                .overlay(alignment: .bottom) { MapNote() }
                .contentShape(Rectangle())
                .onTapGesture { opensMap = true }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens a map you can move")
                .accessibilityIdentifier("trip-map")
        }
    }

    private func row(_ leg: TripDetail.Leg) -> some View {
        // At the largest text sizes the date goes above the places.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        return HStack(spacing: 0) {
            layout {
                Text(DateText.day(leg.journey.startedAt, timeZone: leg.journey.timeZone)).mbType(.label, maxLines: 1)
                    .foregroundStyle(MB.Colors.textSecondary)
                    .frame(minWidth: 52, alignment: .leading)
                Group {
                    if let from = leg.from, let to = leg.to { FromTo(from: placeName(from), to: placeName(to)) } else {
                        Text(model.atlas.title(leg.journey)).mbType(.legTitle).foregroundStyle(MB.Colors.textPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .layoutPriority(1)
            Text(leg.journey.leftOut ? "Left out" : model.text.short(leg.journey.distance.total)).mbType(.label, maxLines: 1)
                .foregroundStyle(leg.journey.needsCheck || leg.journey.leftOut ? MB.Colors.textSecondary : MB.Colors.textPrimary)
                .fixedSize()
                .padding(.leading, MB.Spacing.tight)
            Chevron().padding(.leading, 9)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44.4)
        .accessibilityElement(children: .combine)
    }
}

/// An airport goes by its city everywhere except on the flight's own page.
func placeName(_ p: Place) -> String { p.kind == .airport ? p.city ?? p.name : p.name }

/// Stops with their names, without the crowd: a long trip with many short walks shows only where it slept or went far.
@MainActor func mapStops(_ detail: TripDetail) -> [MapStop] {
    let end = detail.end
    var stops = detail.stops
    if stops.count > 9 {
        let far = detail.legs.filter { $0.journey.distance.total > 25_000 }.flatMap { [$0.from?.id, $0.to?.id] }
        stops = stops.filter { far.contains($0.id) || $0.id == end?.id }
    }
    if stops.count > 12 { stops = stops.enumerated().filter { $0.offset % (stops.count / 10 + 1) == 0 || $0.element.id == end?.id }.map(\.element) }
    var seen = Set<String>()
    return stops.filter { seen.insert(placeName($0)).inserted || $0.id == end?.id }
        .map { MapStop(name: placeName($0), coordinate: $0.coordinate, isCurrent: $0.id == end?.id) }
}

/// The same map, full screen, that you can move and zoom.
struct FullMap: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let detail: TripDetail
    @State private var centers = 0

    var body: some View {
        RouteMap(lines: detail.legs.flatMap { $0.route.lines(check: $0.journey.needsCheck) }, stops: mapStops(detail), isInteractive: true,
                 covered: UIEdgeInsets(top: 100, left: 0, bottom: 40, right: 0), centerCount: centers, summary: "\(title) on a map")
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                HStack {
                    Button { dismiss() } label: { RoundIcon(symbol: "xmark") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close the map")
                        .accessibilityIdentifier("close-map")
                    Spacer()
                    Button { centers += 1 } label: { RoundIcon(symbol: "arrow.up.left.and.arrow.down.right") }.buttonStyle(.plain).accessibilityLabel("Show the whole route")
                }
                .padding(.horizontal, 13)
            }
            .overlay(alignment: .bottom) { MapNote() }
            .background(MB.Colors.background)
    }
}
