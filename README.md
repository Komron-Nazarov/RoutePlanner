# RoutePlanner

iOS app for the owner of a small online shop in Dushanbe. Goods arrive with a cargo company, get checked, go to clients in one trip, and in the evening the cash has to match.

The app name on the home screen is set in one place, the `APP_DISPLAY_NAME` build setting.

## What it does

- **Shipments.** Weight, cargo fee and orders of a batch. On arrival every parcel is marked as arrived, damaged or missing. Only intact ones can go on a route.
- **Map.** Offline 3D map of the city. Builds the order of stops, shows it next to the length of the "as typed" order, leads through the day and keeps the count of boxes in the van. The next stop is on the lock screen.
- **Orders.** Paste a message from a client, the phone and the sum are found in it. Undo, refusals, refunds.
- **Cash.** Float, cash, transfers and the cargo fee. Count the money by hand, the app shows the difference.

There is a demo day with made-up clients. It lives in memory and does not touch real data.

## How the route is built

The road graph of the city (114k nodes, 232k edges) is packed into a 3.6 MB file. Dijkstra gives road distances between the stops, then nearest neighbour, 2-opt and moving single stops improve the order. A parcel is never delivered before it is picked up. The tests compare the result with a full search on small routes.

The percentage in the app is real: length of the found order against the order in which orders were added.

## Structure

- `Packages/RasonCore` is money, parsing and routing without UIKit, tested on its own
- `RoutePlanner` is the app: SwiftUI, SwiftData, MapLibre for the map
- `RoutePlannerActivity` is the Live Activity
- `Shared` is the theme and the activity data

## Run

Xcode 27, iOS 17 or later. Open `RoutePlanner.xcodeproj` and run. MapLibre is loaded by Swift Package Manager.

Tests: `⌘U` for the app, `swift test` in `Packages/RasonCore` for the logic.

## Limits

- The map and the roads cover Dushanbe only
- No traffic: arrival time is road length divided by the speed from the settings
- One-way streets come from OpenStreetMap and can be out of date
- Most building heights are estimated from the area of the building
- No server, so nothing is shared between two phones
- The legal texts were not checked by a lawyer

## Data and licences

Map data © OpenStreetMap contributors and Overture Maps Foundation, [ODbL](https://opendatacommons.org/licenses/odbl/1-0/). Map engine [MapLibre Native](https://github.com/maplibre/maplibre-native), BSD 2-Clause. Labels use Inter, OFL 1.1.

The older version of this project, picking routes in a warehouse, is in the `warehouse` branch.
