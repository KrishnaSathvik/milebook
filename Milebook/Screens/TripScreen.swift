import MilebookCore
import SwiftUI

struct TripScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tripID: UUID
    let startsPlaying: Bool

    @State private var playCount = 0
    @State private var opensMap = false
    @State private var renames = false
    @State private var newName = ""
    /// True once the cover photo has scrolled away from behind the clock.
    @State private var isPastCover = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let detail = model.trip(tripID) {
            content(detail)
        } else {
            VStack(alignment: .leading, spacing: MB.Spacing.section) {
                BackButton()
                PageTitle(title: "This trip is gone", detail: "It was removed from your travels.")
                Spacer()
            }
            .padding(.horizontal, MB.Spacing.margin)
        }
    }

    private func content(_ detail: TripDetail) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                cover(detail)
                    .background {
                        GeometryReader { space in
                            let past = space.frame(in: .named("trip")).maxY < 100
                            Color.clear.onChange(of: past, initial: true) { isPastCover = past }
                        }
                    }
                map(detail)
                ForEach(detail.legs) { leg in
                    NavigationLink(value: Page.journey(tripID: tripID, journeyID: leg.id)) { row(leg) }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityIdentifier("day-\(detail.legs.firstIndex(of: leg)! + 1)")
                    if leg.id != detail.legs.last?.id { Hairline().padding(.horizontal, 18) }
                }
            }
        }
        .coordinateSpace(.named("trip"))
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            topButtons(detail)
                .background(isPastCover ? MB.Colors.background : .clear, ignoresSafeAreaEdges: .top)
        }
        .onAppear { model.hasLightStatusBar = detail.trip.coverPhoto != nil && !isPastCover }
        .onChange(of: isPastCover) { model.hasLightStatusBar = detail.trip.coverPhoto != nil && !isPastCover }
        .onChange(of: opensMap) { model.hasLightStatusBar = !opensMap && detail.trip.coverPhoto != nil && !isPastCover }
        .onDisappear { model.hasLightStatusBar = false }
        .fullScreenCover(isPresented: $opensMap) { FullMap(title: detail.trip.name, detail: detail) }
        .alert("Rename trip", isPresented: $renames) {
            TextField("Trip name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.rename(tripID, to: newName) }
        }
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
            Menu {
                Button("Play the route", systemImage: "play") { playCount += 1 }
                Button("Rename trip", systemImage: "pencil") {
                    newName = detail.trip.name
                    renames = true
                }
                NavigationLink(value: Page.credits) { Label("Photo and map credits", systemImage: "info.circle") }
            } label: {
                RoundIcon(symbol: "ellipsis", overPhoto: detail.trip.coverPhoto != nil)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More")
            .accessibilityIdentifier("more")
        }
        .padding(.horizontal, 13)
        .padding(.top, 3)
    }

    @ViewBuilder private func cover(_ detail: TripDetail) -> some View {
        let hasPhoto = detail.trip.coverPhoto != nil
        VStack(alignment: .leading, spacing: 2) {
            Text(detail.trip.name).mbType(.coverTitle).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack { Text(tripDates(detail)); Spacer(); Text(model.text.withKind(detail.distance)) }
                VStack(alignment: .leading) { Text(tripDates(detail)); Text(model.text.withKind(detail.distance)) }
            }
            .mbType(.coverDetail)
        }
        .foregroundStyle(hasPhoto ? MB.Colors.onPhoto : MB.Colors.textPrimary)
        .padding(.horizontal, 18)
        .padding(.top, 118)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: hasPhoto ? 262 : 0, alignment: .bottomLeading)
        .background { if let photo = detail.trip.coverPhoto { CoverPhoto(name: photoAsset(photo), shadesTop: true) } }
    }

    private func map(_ detail: TripDetail) -> some View {
        ReliefMap(route: detail.legs.flatMap(\.route), stops: mapStops(detail), playCount: playCount,
                  summary: "\(detail.trip.name) on a map: \(model.text.spoken(detail.distance)), \(detail.stops.count) stops.")
            .frame(height: 232)
            .contentShape(Rectangle())
            .onTapGesture { opensMap = true }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens a map you can move")
            .accessibilityIdentifier("trip-map")
    }

    private func row(_ leg: TripDetail.Leg) -> some View {
        // At the largest text sizes the date goes above the places.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        return HStack(spacing: 0) {
            layout {
                Text(DateText.day(leg.journey.startedAt, timeZone: leg.journey.timeZone)).mbType(.label, maxLines: 1)
                    .foregroundStyle(MB.Colors.textSecondary)
                    .frame(minWidth: 52, alignment: .leading)
                FromTo(from: leg.from?.name ?? "Unknown place", to: leg.to?.name ?? "Unknown place")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .layoutPriority(1)
            Text(model.text.text(leg.journey.distance.total)).mbType(.label, maxLines: 1)
                .foregroundStyle(MB.Colors.textPrimary)
                .fixedSize()
                .padding(.leading, MB.Spacing.tight)
            Chevron().padding(.leading, 9)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44.4)
        .accessibilityElement(children: .combine)
    }
}

func mapStops(_ detail: TripDetail) -> [MapStop] {
    detail.stops.map { MapStop(name: $0.name, coordinate: $0.coordinate, isCurrent: $0.id == detail.end?.id) }
}

/// The same map, full screen, that you can move and zoom.
struct FullMap: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let detail: TripDetail

    var body: some View {
        ReliefMap(route: detail.legs.flatMap(\.route), stops: mapStops(detail), isInteractive: true, summary: "\(title) on a map")
            .ignoresSafeArea()
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: { RoundIcon(symbol: "xmark") }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 13)
                    .accessibilityLabel("Close the map")
                    .accessibilityIdentifier("close-map")
            }
            .background(MB.Colors.background)
    }
}
