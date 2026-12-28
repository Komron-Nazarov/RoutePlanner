# TezRoute

iOS app for the owner of a small online shop in Dushanbe. Goods arrive with a cargo company, get checked, go to clients in one trip, and in the evening the cash has to match. The client follows the order on their own phone.

<p align="center">
  <img src="docs/images/day.gif" width="270" alt="The van drives to the next stop, the count of boxes and the distance change on the way">
</p>

| Who are you | Route | Driving, dark theme | Cash | Client |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/images/roles.jpg" width="170" alt="First screen with two cards: seller and client"> | <img src="docs/images/route.jpg" width="170" alt="Route of 14 stops on the map with its length"> | <img src="docs/images/driving-dark.jpg" width="170" alt="3D map with the van and the next stop"> | <img src="docs/images/cash.jpg" width="170" alt="Cash that should be in hand"> | <img src="docs/images/client.jpg" width="170" alt="The van on the map, time and sum for the client"> |

The pictures show the built-in example in the simulator, all people and orders in it are made up. The screens are in Russian.

The repository `RoutePlanner` and the package `RasonCore` keep older working names, the app is called TezRoute. The name on the home screen is set in one place, the `APP_DISPLAY_NAME` build setting.

## What it does

The first screen asks who you are: a seller or someone who waits for an order. The colored chip in the corner always shows the current role and switches it. The seller has four tabs in the order of the working day, and a card that says what to do next.

- **Shipments.** Weight, cargo fee and orders of a batch. On arrival every parcel is marked as arrived, damaged or missing. Only intact ones can go on a route.
- **Route.** Offline 3D map of the city. Builds the order of stops, shows it next to the length of the "as typed" order, leads through the day and keeps the count of boxes in the van. The next stop is on the lock screen.
- **Orders.** Paste a message from a client, the phone and the sum are found in it. Undo, refusals, refunds.
- **Cash.** Float, cash, transfers and the cargo fee. Count the money by hand, the app shows the difference.
- **Tracking.** A client opens `tezroute://track/<code>` or types the code and sees the status, the van on the map, the stops before them, the time and the sum.

There is a demo day with made-up clients. It lives in memory and does not touch real data. A bar on top of every screen says that it is an example and has the way out, short hints stand next to the button that is needed now. "Глазами клиента" on the map shows the same day as the client sees it, on one phone and without a server.

## How the route is built

The road graph of the city (114k nodes, 232k edges) is packed into a 3.6 MB file. Dijkstra gives road distances between the stops, then nearest neighbour, 2-opt and moving single stops improve the order. A parcel is never delivered before it is picked up. The tests compare the result with a full search on small routes.

The percentage in the app is real: length of the found order against the order in which orders were added.

## How tracking works

The seller keeps working from the local store. When an order gets on a route it receives a random 12-character code, and after every action the app compares the new status, queue and time of each order with what was sent last. Only the difference goes to Supabase. Without a network the latest state of each order waits in a file and goes out later.

What leaves the phone: status, place in the queue, time, sum, payment method, name and phone of the shop, the point of this one order and, if the seller allows it, the last place of the van. The name, phone and landmark of the client stay on the seller's phone.

- The seller signs in anonymously, row level security gives access only to own rows
- The client has no login and no access to the tables, only to the function `get_tracking(code)`, which returns one order
- Realtime sends an empty "changed" signal, the client asks the function again. If the connection is lost, it asks every 30 seconds
- The position is accepted only while the order is on the way, at most once in 10 seconds (the app sends it every 17), and is erased when the order is delivered, refused or postponed

## Set up tracking

Without keys everything works except tracking on a second phone.

1. Create a project on supabase.com and run the files from `supabase/migrations` in the SQL Editor, in the order of their names
2. Turn on Authentication, Sign In / Providers, Allow anonymous sign-ins
3. Copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and fill in the address and the publishable (or anon) key. The file is ignored by git. The app refuses secret and service_role keys
4. Build the app again

`supabase/tests/run.sh` checks the migrations and the access rules in a temporary Postgres, it needs Docker.

## Structure

- `Packages/RasonCore` is money, parsing, routing and the logic of tracking without UIKit, tested on its own
- `RoutePlanner` is the app: SwiftUI, SwiftData, MapLibre for the map
- `RoutePlannerActivity` is the Live Activity
- `supabase` is the tables, the access rules and their tests
- `Config` is the build settings with the keys
- `Shared` is the theme and the activity data

## Run

Xcode 27, iPhone with iOS 17 or later. Open `RoutePlanner.xcodeproj` and run. MapLibre and supabase-swift are loaded by Swift Package Manager.

Tests: `⌘U` for the app, `swift test` in `Packages/RasonCore` for the logic. GitHub Actions runs both on every push to `main` and on pull requests.

## Limits

- The map and the roads cover Dushanbe only
- No traffic: arrival time is road length divided by the speed from the settings
- One-way streets come from OpenStreetMap and can be out of date
- Most building heights are estimated from the area of the building
- Many messengers do not make `tezroute://` links clickable, so the message also has the code to paste. A normal https link needs a domain
- Both phones need the app, there is no web page for the client
- The legal texts were not checked by a lawyer

## Data and licences

The code is under the [MIT license](LICENSE). It covers the code only, the map data, the map engine, the font and the libraries keep their own licences.

Map data © OpenStreetMap contributors and Overture Maps Foundation, [ODbL](https://opendatacommons.org/licenses/odbl/1-0/). Map engine [MapLibre Native](https://github.com/maplibre/maplibre-native), BSD 2-Clause. Labels use Inter, OFL 1.1. [supabase-swift](https://github.com/supabase/supabase-swift), MIT.
