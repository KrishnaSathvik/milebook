//
//  MilebookTokens.swift
//  Milebook design tokens, December 28, 2026
//
//  Made from the same source as milebook-tokens.json and the tables in STYLE.md,
//  so the three always agree. Change all of them together.
//
//  Compiled with Xcode 26 and used by the app. This is the copy to change.
//  Deployment target: iOS 17.
//
//  How to use it
//      Text("148,206 mi").mbType(.homeMiles).foregroundStyle(MB.Colors.textPrimary)
//      RouteLine(path: path, kind: .estimated)
//  The namespace is MB, not Milebook, so it can't clash with an app module named Milebook.
//
//  Fonts
//      Built into iOS, nothing to add: SF Pro. The pictures use Inter in its place.
//      In the app, under Resources/Fonts, and listed under UIAppFonts in Config/Info.plist:
//        Newsreader.ttf                memories, journal, recap, poster
//        Newsreader-Italic.ttf         recap miles, poster
//        Archivo.ttf                   the MILEBOOK wordmark
//        SofiaSansExtraCondensed.ttf   names on park stamps
//      All four are free under the SIL Open Font License 1.1, which allows use in a paid app.
//      The license texts ship with the app, in Resources/Fonts/Licenses. Don't sell the fonts on their own.
//      If a font is missing, the code falls back to New York and SF Pro, which are built in.
//

import SwiftUI
import UIKit
import CoreText

/// All Milebook design tokens.
enum MB {}

// MARK: - Colors

extension MB {
    /// Every color, light and dark. No asset catalog is needed.
    enum Colors {
        // Surfaces
        /// Behind every screen.
        static let background = adaptive(light: 0xFAF9F6, dark: 0x0B0C0E)
        /// Floating panels, round back button.
        static let surface = adaptive(light: 0xFFFFFF, dark: 0x17191C)
        /// Search field, empty part of a bar, unselected travel modes.
        static let fill = adaptive(light: 0xEFEEEA, dark: 0x1E2125)
        /// Hairlines between rows, chart grid lines.
        static let divider = adaptive(light: 0xD9D7D1, dark: 0x2C2F34)

        // Text
        /// Headlines, miles, row titles, outline icons.
        static let textPrimary = adaptive(light: 0x0B0C0E, dark: 0xF6F5F2)
        /// Dates, labels, chart numbers, placeholders.
        static let textSecondary = adaptive(light: 0x5C6066, dark: 0xA3A7AD)

        // Action
        /// Main button, switches, bars, routes, selected travel mode.
        static let accent = adaptive(light: 0x0540FF, dark: 0x2E63FF)
        /// Links and the active tab.
        static let accentText = adaptive(light: 0x0540FF, dark: 0x7396FF)
        /// Text and icons on accent.
        static let onAccent = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// The one spot, day or bar that matters now: where you are, what you chose, or where a route ends.
        static let selected = adaptive(light: 0xF4500A, dark: 0xFF6A1F)
        /// A day number on selected.
        static let onSelected = adaptive(light: 0x0B0C0E, dark: 0x0B0C0E)

        // Buttons
        /// Black button: Get started, Start fresh, Choose file, Edit flight.
        static let buttonStrong = adaptive(light: 0x0B0C0E, dark: 0xF6F5F2)
        /// Text on buttonStrong.
        static let onButtonStrong = adaptive(light: 0xFFFFFF, dark: 0x0B0C0E)
        /// Edge of an outline button.
        static let buttonOutline = adaptive(light: 0xC6C4BD, dark: 0x2C2F34)
        /// Round buttons over the dark map.
        static let mapButton = adaptive(light: 0x34383E, dark: 0x1E2125)
        /// Icon on mapButton.
        static let onMapButton = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// Grab bar at the top of a sheet.
        static let sheetHandle = adaptive(light: 0xC9C7C1, dark: 0x4A4E54)

        // Activity
        /// Activity day with no miles.
        static let activity0 = adaptive(light: 0xEDECE8, dark: 0x1E2125)
        /// Activity day under 35 mi; also the part of a drive still to play.
        static let activity1 = adaptive(light: 0xD5DEFF, dark: 0x1B2F6B)
        /// Activity day from 35 mi; also the second half of a split in its chart.
        static let activity2 = adaptive(light: 0x9DB3FF, dark: 0x2347B0)
        /// Activity day from 75 mi.
        static let activity3 = adaptive(light: 0x5C80FF, dark: 0x2E63FF)
        /// Activity day from 110 mi.
        static let activity4 = adaptive(light: 0x0540FF, dark: 0x8FAAFF)
        /// Day number on activity0.
        static let onActivity0 = adaptive(light: 0x0B0C0E, dark: 0xFFFFFF)
        /// Day number on activity1.
        static let onActivity1 = adaptive(light: 0x0B0C0E, dark: 0xFFFFFF)
        /// Day number on activity2.
        static let onActivity2 = adaptive(light: 0x0B0C0E, dark: 0xFFFFFF)
        /// Day number on activity3.
        static let onActivity3 = adaptive(light: 0x0B0C0E, dark: 0xFFFFFF)
        /// Day number on activity4.
        static let onActivity4 = adaptive(light: 0xFFFFFF, dark: 0x0B0C0E)

        // Regions
        /// A state or country you visited.
        static let regionVisited = adaptive(light: 0x0540FF, dark: 0x2E63FF)
        /// A state you only passed through.
        static let regionPassed = adaptive(light: 0x9DB3FF, dark: 0x2347B0)
        /// A state you have not been to.
        static let regionNotVisited = adaptive(light: 0xD6D5D0, dark: 0x2C2F34)

        // Routes
        /// Recorded and estimated routes.
        static let routeKnown = adaptive(light: 0x0540FF, dark: 0x2E63FF)
        /// A route or distance that needs a check. For text, 24 pt or larger only.
        static let routeUnchecked = adaptive(light: 0x7D8187, dark: 0x6A6F76)
        /// Part of a replay still to come, second half of a split.
        static let routeRemaining = adaptive(light: 0x8FA9FF, dark: 0x9FB5FF)
        /// Edge drawn under every route.
        static let routeCasing = adaptive(light: 0xFFFFFF, dark: 0x05070B)
        /// Inside of a stop.
        static let stopFill = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// Ring of a stop.
        static let stopRing = adaptive(light: 0x0B0C0E, dark: 0x0B0C0E)
        /// Place names on a map.
        static let mapLabel = adaptive(light: 0x0B0C0E, dark: 0xFFFFFF)
        /// Halo around place names.
        static let mapLabelHalo = adaptive(light: 0xF1F0EC, dark: 0x0B0C0E)
        /// Other roads on relief, at 60% opacity.
        static let mapRoad = adaptive(light: 0x8A8D91, dark: 0xC9CCD1)

        // Special
        /// Year recap only.
        static let recapBackground = adaptive(light: 0x0512A0, dark: 0x0512A0)
        /// Text and terrain lines on the recap.
        static let onRecap = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// Route on the recap. White, because blue would be lost on the deep blue page.
        static let recapRoute = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
        /// Park stamp paper.
        static let stampPaper = adaptive(light: 0xF5EFE0, dark: 0xF5EFE0)
        /// Park stamp ink.
        static let stampInk = adaptive(light: 0x1238B8, dark: 0x1238B8)
        /// Fades up from the bottom of a photo under text.
        static let photoScrim = adaptive(light: 0x04070C, dark: 0x04070C)
        /// Text on a photo.
        static let onPhoto = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)

        /// Fill and number color for one day in the activity calendar.
        /// The day you are looking at uses `selected` and `onSelected` instead.
        static func activity(miles: Double) -> (fill: Color, text: Color) {
            if miles <= 0 { return (activity0, onActivity0) }
            if miles < 35 { return (activity1, onActivity1) }
            if miles < 75 { return (activity2, onActivity2) }
            if miles < 110 { return (activity3, onActivity3) }
            return (activity4, onActivity4)
        }

        /// Put this over the lower half of a photo, under the text.
        static let photoFade = LinearGradient(
            stops: [
                .init(color: photoScrim.opacity(0), location: 0),
                .init(color: photoScrim.opacity(0.42), location: 0.55),
                .init(color: photoScrim.opacity(0.86), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )

        private static func adaptive(light: UInt32, dark: UInt32) -> Color {
            Color(uiColor: UIColor { traits in
                uiColor(traits.userInterfaceStyle == .dark ? dark : light)
            })
        }

        private static func uiColor(_ hex: UInt32) -> UIColor {
            UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
    }
}

// MARK: - Type

extension MB {
    /// One text style. Sizes are at the default text size and grow with Dynamic Type.
    struct TypeToken: Sendable {
        enum Face: Sendable {
            case sans, serif, serifItalic, wordmark, stamp
        }

        let face: Face
        /// Points at the default text size.
        let size: CGFloat
        /// The weight drawn in the pictures, on the 100 to 900 scale.
        let weight: CGFloat
        /// Letter spacing in points at `size`. It scales with the text.
        let tracking: CGFloat
        /// Extra space between lines in points at `size`.
        let lineSpacing: CGFloat
        /// The system style whose growth curve this one follows.
        let scalesWith: Font.TextStyle
        /// Big numbers stay on one line and shrink to fit instead of wrapping.
        let staysOnOneLine: Bool

        func font(size: CGFloat) -> Font {
            switch face {
            case .sans:
                return .system(size: size, weight: systemWeight)
            case .serif:
                return Fonts.variable(Fonts.serif, size: size, axes: [.weight: weight, .opticalSize: min(max(size, 6), 72)])
                    ?? .system(size: size, weight: systemWeight, design: .serif)
            case .serifItalic:
                return Fonts.variable(Fonts.serifItalic, size: size, axes: [.weight: weight, .opticalSize: min(max(size, 6), 72)])
                    ?? .system(size: size, weight: systemWeight, design: .serif).italic()
            case .wordmark:
                return Fonts.variable(Fonts.wordmark, size: size, axes: [.weight: weight, .width: 125])
                    ?? .system(size: size, weight: .black).width(.expanded)
            case .stamp:
                return Fonts.variable(Fonts.stamp, size: size, axes: [.weight: weight])
                    ?? .system(size: size, weight: .heavy).width(.compressed)
            }
        }

        /// SF Pro has nine weights, so the drawn weight goes to the nearest one.
        private var systemWeight: Font.Weight {
            switch weight {
            case ..<475: return .regular
            case ..<575: return .medium
            case ..<675: return .semibold
            case ..<775: return .bold
            default: return .heavy
            }
        }
    }

    /// Fonts that ship with the app.
    enum Fonts {
        // A variable font can answer to either name, so both are tried.
        static let serif = ["Newsreader16pt-Regular", "NewsreaderRoman-Regular"]
        static let serifItalic = ["Newsreader16pt-Italic", "NewsreaderItalic-Regular"]
        static let wordmark = ["Archivo-SemiBold", "ArchivoRoman-SemiBold"]
        static let stamp = ["SofiaSansExtraCondensed-Regular"]

        /// OpenType axis tags as numbers: wght, wdth, opsz.
        enum Axis: UInt32 {
            case weight = 0x77676874
            case width = 0x77647468
            case opticalSize = 0x6F70737A
        }

        /// Returns nil when the font file is not in the app.
        static func variable(_ names: [String], size: CGFloat, axes: [Axis: CGFloat]) -> Font? {
            guard let name = names.first(where: { UIFont(name: $0, size: size) != nil }) else { return nil }
            var variations: [NSNumber: NSNumber] = [:]
            for (axis, value) in axes {
                variations[NSNumber(value: axis.rawValue)] = NSNumber(value: Double(value))
            }
            let variationKey = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
            let descriptor = UIFontDescriptor(fontAttributes: [.name: name, variationKey: variations])
            return Font(UIFont(descriptor: descriptor, size: size) as CTFont)
        }
    }
}

extension MB.TypeToken {
    /// Lifetime miles on Home.
    static let homeMiles = MB.TypeToken(face: .sans, size: 59, weight: 800, tracking: -2.1, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// A total in a sheet or day panel.
    static let totalMiles = MB.TypeToken(face: .sans, size: 44, weight: 800, tracking: -1.7, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// SEA, ANC.
    static let airportCode = MB.TypeToken(face: .sans, size: 66, weight: 800, tracking: -2.8, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// Miles of a year, and of all time, over a chart.
    static let yearMiles = MB.TypeToken(face: .sans, size: 50, weight: 800, tracking: -3, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// Title of a screen.
    static let screenTitle = MB.TypeToken(face: .sans, size: 42, weight: 800, tracking: -1.6, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: false)
    /// Trip name over its photo.
    static let coverTitle = MB.TypeToken(face: .sans, size: 39, weight: 800, tracking: -1.5, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: false)
    /// Title of a sheet.
    static let sheetTitle = MB.TypeToken(face: .sans, size: 33, weight: 800, tracking: -1.25, lineSpacing: 0, scalesWith: .title, staysOnOneLine: false)
    /// 8, 25, 143.
    static let statValue = MB.TypeToken(face: .sans, size: 31, weight: 800, tracking: -1, lineSpacing: 0, scalesWith: .title, staysOnOneLine: true)
    /// Passport rows.
    static let listTitle = MB.TypeToken(face: .sans, size: 25, weight: 800, tracking: -0.8, lineSpacing: 0, scalesWith: .title2, staysOnOneLine: false)
    /// Trip name in a list.
    static let tripName = MB.TypeToken(face: .sans, size: 24, weight: 800, tracking: -0.8, lineSpacing: 0, scalesWith: .title2, staysOnOneLine: false)
    /// Trip name on the photo card on Home.
    static let cardTitle = MB.TypeToken(face: .sans, size: 29, weight: 800, tracking: -1.1, lineSpacing: 0, scalesWith: .title, staysOnOneLine: false)
    /// By year, How you got around.
    static let sectionTitle = MB.TypeToken(face: .sans, size: 20, weight: 800, tracking: -0.6, lineSpacing: 0, scalesWith: .title3, staysOnOneLine: false)
    /// Title of a settings or import row.
    static let rowTitle = MB.TypeToken(face: .sans, size: 18.5, weight: 750, tracking: -0.4, lineSpacing: 0, scalesWith: .headline, staysOnOneLine: false)
    /// Button text.
    static let button = MB.TypeToken(face: .sans, size: 17.5, weight: 700, tracking: 0, lineSpacing: 0, scalesWith: .headline, staysOnOneLine: false)
    /// Dates and miles over a trip's cover photo.
    static let coverDetail = MB.TypeToken(face: .sans, size: 16.5, weight: 600, tracking: -0.2, lineSpacing: 0, scalesWith: .callout, staysOnOneLine: false)
    /// Fields, search.
    static let body = MB.TypeToken(face: .sans, size: 17, weight: 450, tracking: 0, lineSpacing: 0, scalesWith: .body, staysOnOneLine: false)
    /// A line under a title.
    static let secondary = MB.TypeToken(face: .sans, size: 16, weight: 450, tracking: 0, lineSpacing: 2.9, scalesWith: .callout, staysOnOneLine: false)
    /// Dates, miles in a row.
    static let label = MB.TypeToken(face: .sans, size: 15.5, weight: 500, tracking: 0, lineSpacing: 0, scalesWith: .subheadline, staysOnOneLine: false)
    /// From and to in a day row.
    static let legTitle = MB.TypeToken(face: .sans, size: 15.5, weight: 700, tracking: -0.2, lineSpacing: 0, scalesWith: .subheadline, staysOnOneLine: false)
    /// Times, small notes.
    static let caption = MB.TypeToken(face: .sans, size: 14.5, weight: 500, tracking: 0, lineSpacing: 0, scalesWith: .footnote, staysOnOneLine: false)
    /// Numbers beside a chart.
    static let chartLabel = MB.TypeToken(face: .sans, size: 13, weight: 500, tracking: 0, lineSpacing: 0, scalesWith: .caption, staysOnOneLine: false)
    /// Place names on a map.
    static let mapLabel = MB.TypeToken(face: .sans, size: 13, weight: 700, tracking: 0, lineSpacing: 0, scalesWith: .caption, staysOnOneLine: false)
    /// Tab names.
    static let tabLabel = MB.TypeToken(face: .sans, size: 12, weight: 600, tracking: 0, lineSpacing: 0, scalesWith: .caption2, staysOnOneLine: false)
    /// 2026 on the recap.
    static let recapYear = MB.TypeToken(face: .serif, size: 152, weight: 480, tracking: -7, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// Miles on the recap.
    static let recapMiles = MB.TypeToken(face: .serifItalic, size: 64, weight: 400, tracking: -1.6, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// Memories.
    static let memoriesTitle = MB.TypeToken(face: .serif, size: 55, weight: 460, tracking: -1.6, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// Trip journal.
    static let journalTitle = MB.TypeToken(face: .serif, size: 48, weight: 460, tracking: -1.4, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: true)
    /// Title of a journal entry.
    static let entryTitle = MB.TypeToken(face: .serif, size: 39, weight: 460, tracking: -1, lineSpacing: 0, scalesWith: .title, staysOnOneLine: false)
    /// Place under Memories.
    static let memoryPlace = MB.TypeToken(face: .serif, size: 31, weight: 460, tracking: -0.7, lineSpacing: 0, scalesWith: .title, staysOnOneLine: false)
    /// Journal text.
    static let journalBody = MB.TypeToken(face: .serif, size: 21, weight: 420, tracking: 0, lineSpacing: 8, scalesWith: .body, staysOnOneLine: false)
    /// Trip name on a memory photo.
    static let memoryCaption = MB.TypeToken(face: .serif, size: 20.5, weight: 520, tracking: -0.37, lineSpacing: 0, scalesWith: .body, staysOnOneLine: false)
    /// Trip name on a shared poster.
    static let posterTitle = MB.TypeToken(face: .serifItalic, size: 50, weight: 430, tracking: -1, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: false)
    /// Miles on a shared poster.
    static let posterMiles = MB.TypeToken(face: .serifItalic, size: 40, weight: 430, tracking: -0.9, lineSpacing: 0, scalesWith: .title, staysOnOneLine: true)
    /// MILEBOOK on Home; 33 pt on Welcome.
    static let wordmark = MB.TypeToken(face: .wordmark, size: 20.5, weight: 900, tracking: -0.2, lineSpacing: 0, scalesWith: .headline, staysOnOneLine: true)
    /// MILEBOOK on Welcome.
    static let welcomeWordmark = MB.TypeToken(face: .wordmark, size: 33, weight: 900, tracking: -0.3, lineSpacing: 0, scalesWith: .title, staysOnOneLine: true)
    /// Where have you been?
    static let welcomeQuestion = MB.TypeToken(face: .sans, size: 50, weight: 800, tracking: -2, lineSpacing: 0, scalesWith: .largeTitle, staysOnOneLine: false)
    /// Park name on a stamp drawn 300 pt wide.
    static let stampName = MB.TypeToken(face: .stamp, size: 37, weight: 850, tracking: 1.1, lineSpacing: 0, scalesWith: .title, staysOnOneLine: true)
}

private struct TypeTokenModifier: ViewModifier {
    private let token: MB.TypeToken
    private let maxLines: Int?
    @ScaledMetric private var size: CGFloat

    init(token: MB.TypeToken, maxLines: Int?) {
        self.token = token
        self.maxLines = token.staysOnOneLine ? 1 : maxLines
        _size = ScaledMetric(wrappedValue: token.size, relativeTo: token.scalesWith)
    }

    func body(content: Content) -> some View {
        let growth = size / token.size
        content
            .font(token.font(size: size))
            .tracking(token.tracking * growth)
            .lineSpacing(token.lineSpacing * growth)
            // Without a number here, a limit set around the text still counts.
            .transformEnvironment(\.lineLimit) { if let maxLines { $0 = maxLines } }
            .transformEnvironment(\.minimumScaleFactor) { if token.staysOnOneLine { $0 = 0.4 } else if maxLines != nil { $0 = 0.6 } }
    }
}

extension View {
    /// Applies a Milebook text style, including Dynamic Type. With `maxLines`, the text shrinks a little before it is cut.
    func mbType(_ token: MB.TypeToken, maxLines: Int? = nil) -> some View {
        modifier(TypeTokenModifier(token: token, maxLines: maxLines))
    }
}

// MARK: - Spacing, corners, sizes, shadows

extension MB {
    /// Space between things, in points.
    enum Spacing {
        /// Between an icon and its number.
        static let iconGap: CGFloat = 4
        /// Inside a small group.
        static let tight: CGFloat = 8
        /// Between a picture and its text.
        static let row: CGFloat = 12
        /// Screen edge to content.
        static let margin: CGFloat = 16
        /// Between two sections.
        static let section: CGFloat = 24
        /// Around a large picture.
        static let block: CGFloat = 32
        /// Above a screen title.
        static let top: CGFloat = 48
    }

    /// Corner radius, in points. Use the continuous corner style.
    enum Radius {
        /// Top of a bar, poster corner.
        static let chartBar: CGFloat = 4
        /// Small picture in a compact row.
        static let tag: CGFloat = 8
        /// Buttons, search, mode tiles, map cards.
        static let button: CGFloat = 14
        /// Photos and large map cards.
        static let photo: CGFloat = 18
        /// Floating panel over a map.
        static let panel: CGFloat = 24
        /// Top corners of a full-width sheet.
        static let sheet: CGFloat = 26
    }

    /// Fixed sizes, in points.
    enum Size {
        /// Full-width button.
        static let buttonHeight: CGFloat = 54
        /// Back, more, locate.
        static let roundButton: CGFloat = 38
        /// Smallest area that takes a tap, even when the drawing is smaller.
        static let touchTarget: CGFloat = 44
        /// Dividers.
        static let hairline: CGFloat = 1
        /// Outline button edge.
        static let outline: CGFloat = 1.6
        /// Tab bar icons.
        static let tabIcon: CGFloat = 25
        /// Icons that lead a row.
        static let rowIcon: CGFloat = 30
    }

    /// Width of a route line, in points.
    enum RouteWidth {
        /// Flights on the world map.
        static let world: CGFloat = 1.35
        /// A whole trip on one map.
        static let tripOverview: CGFloat = 4.3
        /// One journey.
        static let journey: CGFloat = 5.2
        /// Replay over dark relief.
        static let replay: CGFloat = 5.6
        /// Recording now.
        static let live: CGFloat = 6.4
        /// White route on the year recap.
        static let recap: CGFloat = 5.6
    }

    struct ShadowToken: Sendable {
        let opacity: Double
        let radius: CGFloat
        let y: CGFloat
    }

    enum Shadow {
        /// Round buttons on a light screen.
        static let floating = ShadowToken(opacity: 0.1, radius: 7, y: 3)
        /// Panel over the dark map.
        static let panel = ShadowToken(opacity: 0.3, radius: 24, y: 3)
    }
}

extension View {
    func mbShadow(_ token: MB.ShadowToken) -> some View {
        shadow(color: .black.opacity(token.opacity), radius: token.radius, x: 0, y: token.y)
    }
}

// MARK: - Routes

extension MB {
    /// How sure Milebook is about a distance. Each case has its own look on every map.
    enum RouteKind: String, CaseIterable, Sendable {
        /// Supported by location samples. Solid blue.
        case recorded
        /// Worked out from the ends or an incomplete route. Dashed blue. Dashed always means estimated.
        case estimated
        /// Needs a check before it counts. Solid gray with a question mark in the middle.
        case unchecked
        /// You were there, but the distance is unknown. No line, only a dot in a ring.
        case placeOnly

        var color: Color {
            self == .unchecked ? Colors.routeUnchecked : Colors.routeKnown
        }

        func stroke(width: CGFloat = RouteWidth.journey) -> StrokeStyle {
            StrokeStyle(
                lineWidth: width,
                lineCap: .round,
                lineJoin: .round,
                dash: self == .estimated ? [width * RouteMark.dashOn, width * RouteMark.dashOff] : []
            )
        }

        /// The edge drawn under the line so that it reads on relief and photos.
        static func casing(width: CGFloat = RouteWidth.journey) -> StrokeStyle {
            StrokeStyle(lineWidth: width + RouteMark.casingExtra, lineCap: .round, lineJoin: .round)
        }
    }

    enum RouteMark {
        /// Added to the line width for the edge under it.
        static let casingExtra: CGFloat = 3
        /// The same on the recap, where the edge is `recapBackground`.
        static let recapCasingExtra: CGFloat = 6
        /// Dash length, as a multiple of the line width.
        static let dashOn: CGFloat = 1.35
        /// Gap length, as a multiple of the line width.
        static let dashOff: CGFloat = 1.95
        /// White dot at each stop.
        static let stopRadius: CGFloat = 5
        /// Ring around a stop.
        static let stopRing: CGFloat = 2.2
        /// Orange dot at the current spot.
        static let currentRadius: CGFloat = 8
        /// White ring around the current spot.
        static let currentRing: CGFloat = 3
        /// Blue dot of a place with no known distance.
        static let placeDotRadius: CGFloat = 8
        /// Ring around that dot.
        static let placeRingRadius: CGFloat = 15
        /// Width of that ring.
        static let placeRingWidth: CGFloat = 2
    }
}

/// Draws a route with its edge. For `placeOnly` it draws nothing: use `PlaceOnlyMark`.
struct RouteLine: View {
    let path: Path
    let kind: MB.RouteKind
    var width: CGFloat = MB.RouteWidth.journey

    var body: some View {
        if kind != .placeOnly {
            ZStack {
                path.stroke(MB.Colors.routeCasing, style: MB.RouteKind.casing(width: width))
                path.stroke(kind.color, style: kind.stroke(width: width))
            }
        }
    }
}

/// A place you visited with no known distance.
struct PlaceOnlyMark: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(MB.Colors.routeKnown, lineWidth: MB.RouteMark.placeRingWidth)
                .frame(width: MB.RouteMark.placeRingRadius * 2, height: MB.RouteMark.placeRingRadius * 2)
            Circle()
                .fill(MB.Colors.routeKnown)
                .frame(width: MB.RouteMark.placeDotRadius * 2, height: MB.RouteMark.placeDotRadius * 2)
        }
        .accessibilityLabel("Place visited, distance unknown")
    }
}

// MARK: - Travel modes

extension MB {
    /// SF Symbols that match the Phosphor icons in the pictures. Check them in the SF Symbols app.
    enum TravelMode: String, CaseIterable, Sendable {
        case plane, car, train, walk, bike

        var symbol: String {
            switch self {
            case .plane: return "airplane"
            case .car: return "car.side"
            case .train: return "tram"
            case .walk: return "figure.walk"
            case .bike: return "bicycle"
            }
        }

        var selectedSymbol: String {
            switch self {
            case .plane: return "airplane"
            case .car: return "car.side.fill"
            case .train: return "tram.fill"
            case .walk: return "figure.walk"
            case .bike: return "bicycle"
            }
        }
    }
}
