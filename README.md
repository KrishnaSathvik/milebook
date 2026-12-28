# Milebook

A lifetime travel record for iPhone. Swift and SwiftUI, iOS 17 and later. Everything stays on the phone.

## What is where

| Folder | What it holds |
|---|---|
| `Milebook/` | The app: design tokens, shared parts, maps and screens |
| `Packages/MilebookKit/` | `MilebookCore`: distances, totals, dates and relief shading in plain Swift. `MilebookStore`: the SQLite database, through GRDB |
| `MilebookUITests/` | A walk through the app as a first-time user |
| `scripts/screenshots.sh` | Pictures of every screen, light and dark |

## Build

Open `Milebook.xcodeproj` in Xcode 26 and run. The plain Swift part is tested with `swift test --package-path Packages/MilebookKit`.

GitHub Actions builds the app on every push, runs the tests and keeps the pictures as a download named `shots`.

## Two rules

- A distance is recorded, estimated, place only, or needs a check. Recorded and estimated are never mixed without saying so, and an estimated line is always dashed.
- Nobody's real travel history goes into this repository, its tests or its build files.

## Maps

The world map on Home is a picture inside the app. Trip maps are shaded on the phone from open elevation data (Terrain Tiles on AWS). The phone asks for the squares a trip crosses the first time you open it, then keeps them.

## Credits

The example photo, fonts, map data and libraries are listed with their licenses in `CREDITS.md` and in the app under Trip, More, Photo and map credits.
