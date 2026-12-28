import MilebookCore
import SwiftUI

/// One drive. Step 1 has the map, the miles and the times. The elevation chart and editing come with step 3.
struct JourneyScreen: View {
    @Environment(AppModel.self) private var model
    let tripID: UUID
    let journeyID: UUID

    var body: some View {
        let detail = model.trip(tripID)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.horizontal, 13).padding(.top, 3)
                if let detail, let index = detail.legs.firstIndex(where: { $0.id == journeyID }) {
                    content(detail.legs[index], day: index + 1, of: detail.legs.count)
                } else {
                    PageTitle(title: "This journey is gone", detail: "It was removed from your travels.").padding(.horizontal, 18)
                }
            }
        }
        .coversStatusBar()
    }

    @ViewBuilder private func content(_ leg: TripDetail.Leg, day: Int, of days: Int) -> some View {
        let from = leg.from?.name ?? "Unknown place", to = leg.to?.name ?? "Unknown place", journey = leg.journey
        PageTitle(title: "\(from) to \(to)",
                  detail: "\(DateText.longDay(journey.startedAt, timeZone: journey.timeZone)), day \(day) of \(days)")
            .padding(.horizontal, 18)
            .padding(.bottom, 15)
        if !leg.route.isEmpty {
            ReliefMap(route: leg.route, stops: [leg.from.map { MapStop(name: $0.name, coordinate: $0.coordinate) },
                                                leg.to.map { MapStop(name: $0.name, coordinate: $0.coordinate, isCurrent: true) }].compactMap { $0 },
                      lineWidth: MB.RouteWidth.journey, isInteractive: false,
                      summary: "Route from \(from) to \(to), \(model.text.spoken(journey.distance)).")
                .frame(height: 264)
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 28) {
                Text(model.text.text(journey.distance.total)).mbType(.sheetTitle)
                Text(DateText.duration(journey.movingTime ?? journey.endedAt.timeIntervalSince(journey.startedAt))).mbType(.tripName)
                Spacer(minLength: 0)
            }
            .foregroundStyle(MB.Colors.textPrimary)
            .padding(.top, 18)
            RecordedEstimated(sum: journey.distance, text: model.text).padding(.top, 6).padding(.bottom, MB.Spacing.margin)
            Hairline()
            HStack(alignment: .center) {
                end(DateText.time(journey.startedAt, timeZone: journey.timeZone), from, .leading)
                Spacer()
                Image(systemName: "arrow.right").foregroundStyle(MB.Colors.textSecondary).accessibilityHidden(true)
                Spacer()
                end(DateText.time(journey.endedAt, timeZone: journey.timeZone), to, .trailing)
            }
            .padding(.vertical, MB.Spacing.margin)
        }
        .padding(.horizontal, 18)
    }

    private func end(_ time: String, _ place: String, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 1) {
            Text(time).mbType(.sectionTitle).foregroundStyle(MB.Colors.textPrimary)
            Text(place).mbType(.label).foregroundStyle(MB.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
