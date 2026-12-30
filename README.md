# Milebook

A lifetime travel record for iPhone. Swift and SwiftUI, iOS 17 and later. Everything stays on the phone.

## What is where

| Folder | What it holds |
|---|---|
| `Milebook/` | The app: design tokens, shared parts, maps and screens |
| `Packages/MilebookKit/` | `MilebookCore`: reading travel histories, distances, trips, tracking, places and relief shading in plain Swift. `MilebookStore`: the SQLite database, through GRDB. `makehistory`: writes an invented Timeline export for tests |
| `MilebookUITests/` | A walk through the app as a first-time user |
| `scripts/screenshots.sh` | Pictures of every screen, light and dark |
| `scripts/drive.sh` | A pretended drive, to test that a drive records itself |
| `scripts/data/` | How the offline place data and the park stamps were made |

## Build

Open `Milebook.xcodeproj` in Xcode 26 and run. The plain Swift part is tested with `swift test --package-path Packages/MilebookKit`.

GitHub Actions builds the app on every push, runs the tests and keeps the pictures as a download named `shots`.

## On your own iPhone

1. In Xcode, open Settings, Accounts, and add your Apple ID.
2. Choose the Milebook target, Signing & Capabilities, and pick your team. Change the bundle identifier if Xcode says it is taken.
3. Connect the iPhone, choose it at the top and press Run. The first time, the iPhone asks you to turn on Developer Mode and to trust the certificate.

## TestFlight

Needs a paid Apple Developer membership.

1. In App Store Connect, add a new app with the same bundle identifier. Its name has to be free in the App Store.
2. In Xcode, choose Any iOS Device, then Product, Archive, then Distribute App, TestFlight Internal Only.
3. In App Store Connect, open TestFlight, add yourself as an internal tester, and install the build with the TestFlight app.
4. App Store Connect asks whether the app uses encryption. That answer is yours to give. The facts: Milebook only uses what is built into iOS, for web requests and for the password on a backup.
5. Before inviting people from outside: Apple reviews the first build and asks why the app uses location in the background. The answer is that it records the routes people travel, and that recordings stay on the iPhone.

## Two rules

- A distance is recorded, estimated, place only, or needs a check. Recorded and estimated are never mixed without saying so, and an estimated line is always dashed.
- Nobody's real travel history goes into this repository, its tests or its build files.

## Maps

The world map on Home is a picture inside the app. Trip maps are shaded on the phone from open elevation data (Terrain Tiles on AWS). The phone asks for the squares a trip crosses the first time you open it, then keeps them. Streets, on the recording and Check distance screens, are vector tiles from OpenFreeMap. With maps turned off in Settings, nothing is loaded.

## What leaves the phone

- Requests for map squares, to the two map servers above. They can see which area is on screen.
- What you type when you search for a place, to Apple. Off with "Find addresses".
- The two ends of a route added by hand, to Apple, to find the road between them. Off with "Load maps".
- Nothing else. There is no account and no analytics.

## Credits

The example photo, fonts, map data and libraries are listed with their licenses in `CREDITS.md` and in the app under Settings, Credits.
