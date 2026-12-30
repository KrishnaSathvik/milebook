import CoreMotion
import MilebookCore
import SwiftUI

/// Explains tracking before the phone asks for anything.
struct TrackingScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var explains: Topic?
    @State private var pulses = false

    private enum Topic: String, Identifiable { case location, motion; var id: String { rawValue } }

    var body: some View {
        let tracker = model.tracker, isOn = tracker.isOn
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackButton().padding(.leading, -5).padding(.top, 3).padding(.bottom, 8)
                picture.padding(.horizontal, -2)
                Text("Automatic tracking").mbType(.coverTitle).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(MB.Colors.textPrimary).padding(.top, 14).accessibilityAddTraits(.isHeader)
                Text("Milebook notices when you set off and saves your route by itself, even with no signal.").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.top, 1).padding(.bottom, 15)
                Hairline()
                if isOn && (tracker.permission == .denied || tracker.isRough || tracker.permission == .whileOpen) { problem; Hairline() }
                Button { explains = .location } label: { IconRow(symbol: "pin", title: "Location", detail: "Always, so nothing is missed") }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("why-location")
                Hairline()
                Button { explains = .motion } label: { IconRow(symbol: "figure.run", title: "Motion and Fitness", detail: "Tells a walk from a drive") }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("why-motion")
                Hairline()
                IconRow(symbol: "lock", title: "Private", detail: "Your travels stay on this iPhone", hasChevron: false)
            }
            .padding(.horizontal, 18)
        }
        .coversStatusBar()
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 2) {
                // On, but the iPhone never got its answer: then the question is asked again.
                if isOn && model.hasStarted && tracker.permission != .notAsked {
                    Button("Turn off tracking") { tracker.turnOff() }.buttonStyle(.outline).accessibilityIdentifier("tracking-off")
                } else {
                    Button("Turn on tracking") {
                        tracker.turnOn()
                        // The iPhone only asks once. When it has its answer already, there is nothing to wait for.
                        if isLastStep { if tracker.permission == .notAsked { waits = true } else { model.openAtlas() } }
                    }.buttonStyle(.main).accessibilityIdentifier("tracking-on")
                    Button(isOn && model.hasStarted ? "Turn off tracking" : "Maybe later") {
                        if isOn { tracker.turnOff() }
                        model.settings.wasOfferedTracking = true
                        if isLastStep { model.openAtlas() } else { dismiss() }
                    }
                    .buttonStyle(.link).accessibilityIdentifier("maybe-later")
                }
            }
            .padding(.horizontal, MB.Spacing.margin).padding(.top, MB.Spacing.row).padding(.bottom, 2)
            .background(MB.Colors.background)
        }
        .sheet(item: $explains) { topic in explanation(topic) }
        // Home opens as soon as the phone has its answer.
        .onChange(of: tracker.permission) { if waits && tracker.permission != .notAsked { model.openAtlas() } }
    }

    @State private var waits = false

    /// Offered on the way to Home: at the very start, and after travels were added. From Settings it only goes back.
    private var isLastStep: Bool {
        if case .atlasReady = model.path.dropLast().last { return true }
        return !model.hasStarted
    }

    /// A short drive across town, drawn into the app: nothing is loaded before the person has agreed to anything.
    private var picture: some View {
        Image(.streets).resizable().aspectRatio(1086 / 804, contentMode: .fit)
            .overlay {
                GeometryReader { space in
                    let k = space.size.width / 1086
                    Circle().fill(MB.Colors.stopRing).frame(width: 11, height: 11).overlay { Circle().fill(MB.Colors.stopFill).frame(width: 6.4, height: 6.4) }.position(x: 183 * k, y: 464 * k)
                    Circle().fill(MB.Colors.selected.opacity(0.16)).frame(width: 46, height: 46).scaleEffect(pulses ? 1.1 : 0.85).position(x: 805 * k, y: 508.7 * k)
                    Circle().fill(MB.Colors.selected.opacity(0.22)).frame(width: 32, height: 32).position(x: 805 * k, y: 508.7 * k)
                    Circle().fill(MB.Colors.stopFill).frame(width: 18, height: 18).overlay { Circle().fill(MB.Colors.selected).frame(width: 13, height: 13) }.position(x: 805 * k, y: 508.7 * k)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.photo, style: .continuous))
            .accessibilityHidden(true)
            .task {
                guard !UIAccessibility.isReduceMotionEnabled else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever()) { pulses = true }
            }
    }

    @ViewBuilder private var problem: some View {
        let tracker = model.tracker
        let text: (String, String) = tracker.permission == .denied
            ? ("Location is off for Milebook", "Tracking can't work without it. Choose Location, then Always, in Settings.")
            : tracker.isRough ? ("Only your rough area is shared", "Turn on Precise Location in Settings, so routes can be recorded.")
            : ("Only while Milebook is open", "Choose Always in Settings, so routes are noticed by themselves.")
        VStack(alignment: .leading, spacing: 3) {
            Text(text.0).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
            Text(text.1).mbType(.secondary).foregroundStyle(MB.Colors.textSecondary)
            Button("Open Settings") { openSettings() }.buttonStyle(.link)
        }
        .padding(.top, 12)
        .accessibilityIdentifier("tracking-problem")
    }

    private func explanation(_ topic: Topic) -> some View {
        let isPlace = topic == .location
        return VStack(alignment: .leading, spacing: 0) {
            SheetTop(title: isPlace ? "Location" : "Motion and Fitness")
            VStack(alignment: .leading, spacing: MB.Spacing.margin) {
                ForEach(isPlace
                    ? ["Your iPhone asks twice. First choose Allow While Using App, then Change to Always Allow. With Always, Milebook wakes up when you leave a place, even when it is closed.",
                       "Milebook only follows you closely while you are moving. The rest of the time it sleeps, to save battery.",
                       "You can pause, correct or delete any route, and turn tracking off at any time."]
                    : ["The motion sensor can tell walking, running, cycling and driving apart. Speed alone often can't.",
                       "Without it Milebook still records every route, but has to guess more often how you traveled. You can correct it with one tap."], id: \.self) {
                    Text($0).mbType(.body).foregroundStyle(MB.Colors.textPrimary)
                }
            }
            .padding(.horizontal, 18)
            Spacer()
        }
        .milebookSheet()
        .presentationDetents([.medium, .large])
    }
}

/// A journey while it happens.
struct RecordingScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var centers = 0
    @State private var changes = false
    @State private var asksEnd = false

    var body: some View {
        let t = model.tracker
        VStack(spacing: 0) {
            // Room for the button at the top, also when large text needs the rest.
            map.frame(minHeight: 110).overlay(alignment: .top) { top }
            panel.background(MB.Colors.background)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: MB.Radius.sheet, topTrailingRadius: MB.Radius.sheet, style: .continuous))
                .padding(.top, -24)
                .mbShadow(MB.Shadow.floating)
                // Down to the edge of the glass, so the shadow falls on the map alone.
                .overlay(alignment: .bottom) { MB.Colors.background.frame(height: 60).offset(y: 60).allowsHitTesting(false) }
                // The words come first and the map gets what is left.
                .layoutPriority(1)
        }
        .onAppear { t.look() }
        .onChange(of: t.savedJourney) { _, id in if let id { model.replace(with: .journey(id)) } }
        .sheet(isPresented: $changes) { modes }
        .confirmationDialog("Stop recording?", isPresented: $asksEnd, titleVisibility: .visible) {
            Button("Stop and save") { t.end() }
            Button("Delete it", role: .destructive) { t.discard(); dismiss() }
            Button("Keep recording", role: .cancel) {}
        }
        .sensoryFeedback(.impact, trigger: t.isRecording)
    }

    private var map: some View {
        let t = model.tracker, points = t.recorder.samples.map(\.coordinate), here = t.latest?.coordinate ?? points.last
        return ZStack {
            if points.isEmpty && here == nil {
                // Nobody knows yet where you are, so this is the world from Home. It is in the app and needs no connection.
                MB.Colors.background.overlay { WorldMap().padding(.top, 80).padding(.bottom, 30) }.clipped().accessibilityHidden(true)
            } else {
                RouteMap(lines: points.count > 1 ? [MapLine(kind: .recorded, points: points)] : [], stops: points.first.map { [MapStop(name: "", coordinate: $0)] } ?? [], base: .streets,
                         lineWidth: MB.RouteWidth.live, isInteractive: true, covered: UIEdgeInsets(top: 100, left: 0, bottom: 30, right: 0), sides: 40, current: here, pulses: !t.isPaused, follows: !AppSettings.shared.isTesting, centerCount: centers,
                         summary: t.isRecording ? "The route so far on a street map." : "Where you are.")
            }
        }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            LinearGradient(colors: [MB.Colors.background.opacity(0.85), MB.Colors.background.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 110).ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) { if knowsPlace { MapNote(what: "The street map").padding(.bottom, 24) } }
    }

    private var knowsPlace: Bool { model.tracker.latest != nil || !model.tracker.recorder.samples.isEmpty }

    private var top: some View {
        HStack {
            BackButton()
            Spacer()
            if knowsPlace {
                Button { centers += 1 } label: { RoundIcon(symbol: "scope") }.buttonStyle(.plain).accessibilityLabel("Show where I am").accessibilityIdentifier("show-me")
            }
        }
        .padding(.horizontal, 13).padding(.top, 3)
    }

    @ViewBuilder private var panel: some View {
        let t = model.tracker
        VStack(spacing: 0) {
            Capsule().fill(MB.Colors.sheetHandle).frame(width: 37, height: 4.5).padding(.top, 9).padding(.bottom, 14).accessibilityHidden(true)
            if t.isRecording { recording } else { ready }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 30)
    }

    private var recording: some View {
        let t = model.tracker
        return VStack(spacing: 0) {
            HStack {
                Circle().fill(t.isPaused || t.hasNoSignal ? MB.Colors.routeUnchecked : MB.Colors.accent).frame(width: 11, height: 11)
                Text(t.isPaused ? "Paused" : t.hasNoSignal ? "No signal" : "Recording").mbType(.button).foregroundStyle(MB.Colors.textPrimary).accessibilityIdentifier("recording-state")
                Spacer()
                if let start = t.recorder.startedAt { Text("Since \(DateText.time(start, timeZone: TimeZone.current.identifier))").mbType(.secondary).foregroundStyle(MB.Colors.textSecondary) }
            }
            HStack(alignment: .lastTextBaseline) {
                Text(model.text.short(t.recorder.meters)).mbType(.airportCode).monospacedDigit().foregroundStyle(MB.Colors.textPrimary).accessibilityIdentifier("recording-miles")
                Spacer()
                Text(clock(t.seconds)).mbType(.sheetTitle).monospacedDigit().foregroundStyle(MB.Colors.textPrimary)
            }
            .lineLimit(1)
            .padding(.top, -3).padding(.bottom, 1)
            if t.isPaused || t.hasNoSignal {
                Text(t.isPaused ? "Nothing is recorded until you resume." : "Recording goes on when the signal is back. Milebook estimates the miles in between.")
                    .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
            }
            Hairline()
            HStack(spacing: 13) {
                let mode = t.recorder.mode.mode
                ModeIcon(mode: mode, isFilled: true, width: 29).foregroundStyle(MB.Colors.accent)
                Text(mode == .unknown ? "Not sure yet" : mode == .plane ? "Flying" : mode.doing.prefix(1).uppercased() + mode.doing.dropFirst()).mbType(.rowTitle).foregroundStyle(MB.Colors.textPrimary)
                Spacer()
                Button("Change") { changes = true }.buttonStyle(.link).accessibilityIdentifier("change-mode")
            }
            .frame(height: 53)
            Hairline().padding(.bottom, 24)
            HStack(spacing: 13) {
                if t.isPaused {
                    Button { t.resume() } label: { Label("Resume", systemImage: "play.fill") }.buttonStyle(.main).accessibilityIdentifier("resume")
                } else {
                    Button { t.pause() } label: { Label("Pause", systemImage: "pause.fill") }.buttonStyle(.main).accessibilityIdentifier("pause")
                }
                Button("Stop recording") { asksEnd = true }.buttonStyle(.outline).accessibilityIdentifier("end-journey")
            }
            .padding(.horizontal, -2)
        }
    }

    @ViewBuilder private var ready: some View {
        let t = model.tracker
        VStack(alignment: .leading, spacing: 0) {
            if t.permission == .denied {
                PageTitle(title: "Location is off", detail: "Milebook can't record a route without it. Turn it on in Settings.")
                Button("Open Settings") { openSettings() }.buttonStyle(.main).padding(.top, MB.Spacing.section)
            } else if t.isRough {
                PageTitle(title: "Only your rough area is shared", detail: "Turn on Precise Location in Settings, so routes can be recorded.")
                Button("Open Settings") { openSettings() }.buttonStyle(.main).padding(.top, MB.Spacing.section)
                if t.startsAtNext { Button("Cancel") { t.discard() }.buttonStyle(.outline).padding(.top, MB.Spacing.row) }
            } else if t.startsAtNext {
                PageTitle(title: "Finding where you are", detail: "Recording starts as soon as your iPhone knows where you are. It is quicker outside.")
                Button("Cancel") { t.discard() }.buttonStyle(.outline).padding(.top, MB.Spacing.section)
            } else {
                PageTitle(title: "Record a route", detail: advice)
                Button("Start recording") { t.start() }.buttonStyle(.main).padding(.top, MB.Spacing.section).accessibilityIdentifier("start-journey")
                if !t.isOn { Button("Track automatically instead") { model.go(.tracking) }.buttonStyle(.outline).padding(.top, MB.Spacing.row) }
            }
        }
    }

    private var advice: String {
        let t = model.tracker
        if t.wasTooShort { return "That was too short to save. Start again when you set off." }
        if t.isOn { return "Automatic tracking is on, so you don't have to. Start by hand when you want to be sure." }
        let start = "Start when you set off, and stop when you arrive."
        return knowsPlace ? start : start + " The map shows where you are once you start."
    }

    private var modes: some View {
        VStack(spacing: 0) {
            SheetTop(title: "How are you traveling?")
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(ModeTiles.all.filter { $0 != .other }, id: \.self) { m in
                        Button { model.tracker.tell(m); changes = false } label: {
                            HStack(spacing: 15) {
                                Image(systemName: m.symbol).font(.system(size: 21)).frame(width: 32)
                                Text(m.name).mbType(.rowTitle)
                                Spacer()
                                if model.tracker.recorder.mode.mode == m { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(MB.Colors.accentText) }
                            }
                            .foregroundStyle(MB.Colors.textPrimary).frame(minHeight: 52)
                        }
                        .buttonStyle(RowButtonStyle()).accessibilityIdentifier("mode-\(m.rawValue)")
                        Hairline()
                    }
                    Button("Let Milebook work it out") { model.tracker.tell(nil); changes = false }.buttonStyle(.link).padding(.top, 8)
                }
                .padding(.horizontal, 18)
            }
        }
        .milebookSheet()
        .presentationDetents([.medium, .large])
    }

    private func clock(_ s: TimeInterval) -> String {
        let n = Int(s)
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60)
    }
}

/// A thin bar over the tabs while a journey is being recorded.
struct RecordingBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let t = model.tracker
        Button { model.go(.recording) } label: {
            HStack(spacing: 9) {
                Circle().fill(t.isPaused ? MB.Colors.routeUnchecked : MB.Colors.accent).frame(width: 9, height: 9)
                Text(t.isPaused ? "Paused" : "Recording").mbType(.caption).fontWeight(.bold)
                Spacer()
                Text(model.text.short(t.recorder.meters)).mbType(.caption).monospacedDigit()
                Chevron()
            }
            .foregroundStyle(MB.Colors.textPrimary)
            .padding(.horizontal, MB.Spacing.margin).frame(minHeight: 44)
            .background(MB.Colors.fill)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityIdentifier("recording-bar")
    }
}
