# Pocket Chess 1.3.0

Pocket Chess 1.3.0 adds **Direct Match**: two iPhones that both have the app can play each other with **no Wi-Fi router and no cellular signal**, using Apple's Wi-Fi Aware technology. The browser guest page on a shared Wi-Fi network or Personal Hotspot still works as before.

## Direct Match (no network)

- **New main menu entry**: **Direct Match** sits between Power Chess and Host Match. Choose **Host Standard Chess**, **Host Power Chess** or **Join a Game**.
- **Wi-Fi Aware link**: the host iPhone publishes a private service and the guest iPhone connects straight to it. No router, no hotspot, no internet and no cellular data are used. Wi-Fi Aware is built into iPhone 12 and newer with iOS 26.
- **One-time pairing**: the host lobby has a **Pair iPhone** button and the guest lobby has **Pair Host iPhone**. Both use Apple's system pairing sheet and let both people confirm. After pairing, the game connects by itself whenever both apps are open.
- **Same game on both phones**: the host is still the only authority. The guest iPhone renders the same snapshots as the Safari page, with Black at the bottom: board, legal moves, check glow, last move, captured pieces, clocks, move log, result overlay, draw offers, resign and Flip.
- **Power Chess too**: the guest iPhone shows Black's six-card hand with artwork, the pending card prompt, target squares, walls, protected pieces and Royal Shield. Prompts with choices and Finish/Cancel work on the guest phone.
- **Automatic reconnect**: if the link drops, both sides keep the game, pause the clock and reconnect automatically when the paired iPhone is back in range. The host can also tap **Retry Link**.
- **Sounds and haptics**: move, capture, check and Power Card sounds play on the guest iPhone as well.
- **Browser mode kept**: **Host Match** and Host Match in Power Chess still open the local HTTP + WebSocket room for a Safari guest on Wi-Fi or Personal Hotspot, with QR code, link chips and the Local Network preflight.

### Requirements and signing

- Both iPhones need Pocket Chess 1.3.0 or newer, iOS 26 and Wi-Fi Aware hardware (iPhone 12 or newer). On older iOS or in the Simulator the Direct Match buttons are disabled and the screen explains why.
- The app declares `WiFiAwareServices` (`_pocketchess._tcp` with `Publishable` and `Subscribable`) in `Config/Info.plist` and the Wi-Fi Aware entitlement (`com.apple.developer.wifi-aware` with `Publish` and `Subscribe`) in `Config/PocketChess.entitlements`.
- **Important for sideloading**: the unsigned IPA has no signature, so it has no Wi-Fi Aware entitlement. If the app is signed without a provisioning profile that includes the Wi-Fi Aware capability, Direct Match shows a clear message ("This app copy is not signed with the Wi-Fi Aware permission") and Host Match still works. To use Direct Match, run from Xcode with a team/profile that includes the Wi-Fi Aware capability, or sign with an App ID and provisioning profile that enable it.

## Quality and tooling

- **Xcode 26 build**: CI and the optional signed-IPA workflow now run on macOS 26 with Xcode 26, which is required to compile the Wi-Fi Aware code. The Wi-Fi Aware sources are compiled only for real devices (`#if canImport(WiFiAware) && !targetEnvironment(simulator)`), so the simulator app and the unit tests never touch the radio.
- **New tests**: `NearbyTests.swift` covers the Wi-Fi Aware service name, the entitlements file, the simulator fallback, the guest move/selection/promotion logic, draw and resign messages, and Power Card shield/target/prompt flows. The Info.plist test now also checks `WiFiAwareServices`.
- **Build verification**: the workflow checks that the built device app reports version 1.3.0, contains `WiFiAwareServices` in its Info.plist, and links the `WiFiAware` framework.
- **Version**: 1.3.0 (build 5). The base deployment target stays iOS 17.0; Wi-Fi Aware code is guarded by `@available(iOS 26.0, *)`.

## What is in the release

| Asset | Purpose |
| --- | --- |
| `PocketChess-1.3.0-unsigned.ipa` | Unsigned iPhone app built from the device SDK |
| `IPA-SHA256.txt` | SHA-256 checksum of the unsigned IPA |
| `PocketChess-1.3.0-signed.ipa` | Optional signed app; present only when signing secrets exist |
| `SIGNED-IPA-SHA256.txt` | Optional checksum of the signed IPA |
| `test-summary.txt` | Unit test results from the GitHub Actions run |

## Install

This release contains an **unsigned IPA**. iOS does not install it as downloaded. To run it on a real iPhone:

1. Download `PocketChess-1.3.0-unsigned.ipa` and `IPA-SHA256.txt` from this release and compare the checksum.
2. Sign it with your own Apple ID using a sideloading tool such as AltStore, SideStore or Sideloadly. A free Apple ID gives a 7-day provisioning profile that you refresh. Note that Host Match needs Local Network permission and Direct Match needs the Wi-Fi Aware capability in the signing profile.
3. Or clone the repository, open `PocketChess.xcodeproj` in Xcode 26 or newer, choose your Team in *Signing & Capabilities* and run on your device. Add the Wi-Fi Aware capability to your App ID to use Direct Match.

If signing secrets are added to the repository later, the workflow builds a signed IPA (`PocketChess-1.3.0-signed.ipa`) as well. It uses the secrets `SIGNING_CERTIFICATE_P12`, `SIGNING_CERTIFICATE_PASSWORD`, `SIGNING_PROVISIONING_PROFILE` and `SIGNING_TEAM_ID`. Without secrets the release holds the unsigned IPA only.

## Verification

The GitHub Actions workflow runs on every push to `main`:

- checks the source tree, Info.plist keys, entitlements and asset counts (24 cards, 24 piece images, 6 boards, 16 audio files),
- runs the unit tests on an iPhone simulator: chess rules with perft, all five AI levels, all 24 Power Cards, deck rules, WebSocket/HTTP codecs, static file routing, snapshots, effects, session flows, layout math for six phone sizes, the live local server test, Direct Match guest-game and service tests, and Info.plist/entitlements checks,
- runs static analysis on the simulator build,
- builds the device app with Xcode 26, checks the version, `WiFiAwareServices` and the linked `WiFiAware` framework, and packages the unsigned IPA,
- uploads the IPA and test summary as artifacts and publishes this release.

## Known limitations

- Direct Match was built and checked by automated builds and unit tests only. Wi-Fi Aware pairing and the live link need two real iPhones with iOS 26 and could not be tested in CI or on the Simulator.
- The unsigned IPA is not signed and has no Wi-Fi Aware entitlement until you sign it with your own team and a profile that enables the capability.
- Direct Match needs iPhone 12 or newer with iOS 26 on both phones. The host must keep the app in the foreground; the guest reconnects when it returns.
- The guest iPhone shows the same board data and effects data as the Safari page, but the animated SwiftUI particle effects stay on the host iPhone.
- iOS requires Local Network permission for Host Match on the host iPhone. The lobby asks for it and shows an Open Settings button when it is off.
- Apple does not let apps enable Personal Hotspot or read its password. Pocket Chess shows instructions and can make a Wi-Fi QR code from credentials you enter.
- iOS may suspend the host app in the background. Keep Pocket Chess in the foreground while hosting. The host screen stays awake during a match.
- Online games use 10 minutes per side with no increment, the host plays White and the guest plays Black. There is no internet play, account system or matchmaking by design.
- The interface is designed for iPhone in portrait.

## Documentation

- `README.md`: overview, build steps, install steps
- `docs/POWER_CARDS.md`: all 24 cards with original text and implemented rules
- `docs/NETWORKING.md`: Direct Match (Wi-Fi Aware), the offline server routes, WebSocket protocol and troubleshooting
- `docs/ARCHITECTURE.md`: code layout and how the parts fit together
