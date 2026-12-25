import SwiftUI
#if canImport(WiFiAware) && !targetEnvironment(simulator)
import DeviceDiscoveryUI
import WiFiAware
#endif

// MARK: - Direct Match setup (choose host or join)

struct NearbySetupView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        CenteredScreen(maxWidth: 440, spacing: 8) {
            ScreenHeader(title: "Direct Match", subtitle: "Two iPhones · no Wi-Fi or data") {
                session.backToMenu()
            }
            Panel(padding: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Play with no network at all", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    bullet("Both iPhones need this app, iOS 26 and iPhone 12 or newer.")
                    bullet("Wi-Fi Aware makes a private direct link between the two iPhones. No Wi-Fi router and no mobile signal are needed.")
                    bullet("Pair the two iPhones once. The system asks both people to confirm.")
                    bullet("The host plays White. The guest plays Black with the same board.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !session.nearbySupported {
                Panel(padding: 8) {
                    VStack(spacing: 4) {
                        Label("Not available on this device", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.gold)
                        Text("Direct Match needs iPhone 12 or newer with iOS 26, and both iPhones must have the app. Host Match with Wi-Fi or a Personal Hotspot still works.")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.cream.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            SectionTitle(text: "Host this iPhone (White)")
            Button {
                session.startDirectHosting(mode: .standard)
            } label: {
                Label("Host Standard Chess", systemImage: "crown.fill")
            }
            .buttonStyle(GoldButtonStyle())
            .disabled(!session.nearbySupported)
            .opacity(session.nearbySupported ? 1 : 0.45)
            Button {
                session.startDirectHosting(mode: .power)
            } label: {
                Label("Host Power Chess", systemImage: "sparkles")
            }
            .buttonStyle(GoldButtonStyle(prominent: false))
            .disabled(!session.nearbySupported)
            .opacity(session.nearbySupported ? 1 : 0.45)
            SectionTitle(text: "Join the other iPhone (Black)")
            Button {
                session.startNearbyGuest()
            } label: {
                Label("Join a Game", systemImage: "iphone")
            }
            .buttonStyle(GoldButtonStyle(prominent: false))
            .disabled(!session.nearbySupported)
            .opacity(session.nearbySupported ? 1 : 0.45)
            Text("Still works on a shared network: Host Match lets a guest join from Safari on Wi-Fi or a Personal Hotspot.")
                .font(.system(size: 8.5))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Circle()
                .fill(Theme.gold)
                .frame(width: 3, height: 3)
                .padding(.top, 4)
            Text(text)
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.cream.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Direct Match host lobby

struct NearbyHostLobbyView: View {
    @EnvironmentObject var session: GameSession

    var body: some View {
        CenteredScreen(maxWidth: 440, spacing: 8) {
            ScreenHeader(title: session.hostingMode == .power ? "Direct Power Chess" : "Direct Match",
                         subtitle: "Host · No Wi-Fi or data needed", trailing: "Host") {
                session.cancelHosting()
            }
            Panel(padding: 8) {
                VStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 6, height: 6)
                        Text(statusTitle)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.cream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 2)
                        if isBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Theme.gold)
                        }
                    }
                    Text(statusDetail)
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    NearbyPairingButton(role: .host)
                    Text("On the other iPhone: Direct Match → Join a Game → Pair Host iPhone, then pick this iPhone. Follow the pairing steps on both iPhones. Keep both apps open and close together.")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }
            Panel(padding: 8) {
                VStack(spacing: 3) {
                    Text("HOST · WHITE")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.muted)
                    Text(session.hostingMode == .power ? "Power Chess · 10 min per side" : "10 min per side · Guest plays Black")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.cream)
                    if !session.nearbyHostDevices.isEmpty {
                        Text("Paired: \(session.nearbyHostDevices.joined(separator: ", "))")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.gold)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            if case .failed(let message) = session.nearbyHostLinkState {
                Panel(padding: 8) {
                    VStack(spacing: 4) {
                        Label("Direct link needs attention", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.danger)
                        Text(message)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.cream)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 6) {
                Button {
                    session.retryNearbyHost()
                } label: {
                    Label("Retry Link", systemImage: "arrow.clockwise")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                Button {
                    session.cancelHosting()
                } label: {
                    Label("Cancel", systemImage: "xmark")
                }
                .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
            }
        }
    }

    private var statusTitle: String {
        switch session.nearbyHostLinkState {
        case .idle:
            return "Not started"
        case .starting:
            return "Starting the direct link…"
        case .waiting:
            return "Pair the two iPhones"
        case .ready:
            return "Room open · waiting for guest"
        case .connecting, .connected:
            return "Guest connecting…"
        case .failed:
            return "Direct link stopped"
        }
    }

    private var statusDetail: String {
        switch session.nearbyHostLinkState {
        case .idle:
            return "Tap Retry Link to start again."
        case .starting:
            return "Wi-Fi Aware is starting. No Wi-Fi router or mobile data is used."
        case .waiting(let message):
            return message
        case .ready:
            return "Keep this screen open. The game starts by itself when the other iPhone joins."
        case .connecting, .connected:
            return "The guest iPhone is joining…"
        case .failed(let message):
            return message
        }
    }

    private var isBusy: Bool {
        switch session.nearbyHostLinkState {
        case .starting, .ready, .connecting, .connected:
            return true
        case .idle, .waiting, .failed:
            return false
        }
    }

    private var statusColor: Color {
        switch session.nearbyHostLinkState {
        case .failed:
            return Theme.danger
        case .idle:
            return Theme.muted
        default:
            return Theme.gold
        }
    }
}

// MARK: - Pairing controls

enum NearbyPairingRole {
    case host
    case guest
}

/// Shows Apple's Wi-Fi Aware pairing sheet on iOS 26 devices. On the simulator
/// or older iOS the button is replaced with a plain unavailable label.
struct NearbyPairingButton: View {
    let role: NearbyPairingRole

    var body: some View {
        #if canImport(WiFiAware) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *), NearbyLinkFactory.isSupported {
            WiFiAwarePairingControl(role: role)
        } else {
            NearbyPairingLabel(title: "Pairing not available", icon: "xmark.circle")
        }
        #else
        NearbyPairingLabel(title: "Pairing not available", icon: "xmark.circle")
        #endif
    }
}

#if canImport(WiFiAware) && !targetEnvironment(simulator)
@available(iOS 26.0, *)
private struct WiFiAwarePairingControl: View {
    let role: NearbyPairingRole

    var body: some View {
        if role == .host {
            DevicePairingView(.wifiAware(.connecting(to: .pocketChessPublishable, from: .userSpecifiedDevices))) {
                NearbyPairingLabel(title: "Pair iPhone", icon: "plus.circle.fill")
            } fallback: {
                NearbyPairingLabel(title: "Pairing unavailable", icon: "xmark.circle")
            }
        } else {
            DevicePicker(.wifiAware(.connecting(to: .userSpecifiedDevices, from: .pocketChessSubscribable))) { _ in
                // The paired host is discovered through WAPairedDevice.allDevices.
            } label: {
                NearbyPairingLabel(title: "Pair Host iPhone", icon: "plus.circle.fill")
            } fallback: {
                NearbyPairingLabel(title: "Pairing unavailable", icon: "xmark.circle")
            }
        }
    }
}
#endif

/// Gold button look that matches GoldButtonStyle for the system pairing views.
struct NearbyPairingLabel: View {
    let title: String
    let icon: String

    var body: some View {
        Label(title, systemImage: icon)
            .font(.system(.footnote, design: .rounded).weight(.bold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 38)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.goldGradient))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.white.opacity(0.34), lineWidth: 1))
    }
}
