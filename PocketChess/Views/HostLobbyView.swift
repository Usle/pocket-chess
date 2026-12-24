import SwiftUI
import UIKit

/// The host lobby: shows the room code, QR code and every reachable join URL,
/// plus Personal Hotspot guidance and an optional Wi-Fi QR code generator.
struct HostLobbyView: View {
    @EnvironmentObject var session: GameSession
    @State private var ssid = ""
    @State private var password = ""
    @State private var showWiFiQR = false
    @State private var copiedURL = false
    @State private var copiedAddress: String? = nil

    var body: some View {
        ZStack {
            WalnutBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    header
                    roomPanel
                    if let error = session.serverError {
                        errorPanel(error)
                    } else if !session.serverRunning {
                        startingPanel
                    }
                    qrPanel
                    urlsPanel
                    howToPanel
                    hotspotPanel
                    wifiQRPanel
                    Button {
                        session.cancelHosting()
                    } label: {
                        Label("Cancel Room", systemImage: "xmark.circle.fill")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            session.refreshNetworkInfo()
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.hostingMode == .power ? "Host Power Chess" : "Host Match")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text("Waiting for your opponent to join from Safari")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            statusPill.fixedSize()
        }
        .padding(.top, 4)
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(session.guestConnected ? Theme.success : (session.serverRunning ? Theme.gold : Theme.muted))
                .frame(width: 8, height: 8)
            Text(session.guestConnected ? "Guest joined" : (session.serverRunning ? "Room open" : "Starting…"))
                .font(.caption.weight(.bold))
                .foregroundStyle(session.guestConnected ? Theme.success : Theme.gold)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.panel))
        .overlay(Capsule().stroke((session.guestConnected ? Theme.success : Theme.gold).opacity(0.4), lineWidth: 1))
    }

    private var roomPanel: some View {
        Panel {
            VStack(spacing: 6) {
                Text("ROOM CODE")
                    .font(.caption2.weight(.bold))
                    .tracking(1.6)
                    .foregroundStyle(Theme.muted)
                Text(session.roomCode)
                    .font(.system(size: 44, weight: .black, design: .rounded))
                    .tracking(6)
                    .foregroundStyle(Theme.gold)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("The guest only needs the QR code or link below. No app or internet connection is required.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func errorPanel(_ message: String) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                Label("The room server could not start", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.danger)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.cream)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Check that another app is not using the port, or change the host port in Settings and try again.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var startingPanel: some View {
        Panel {
            HStack(spacing: 10) {
                ProgressView()
                    .tint(Theme.gold)
                Text("Starting the offline room server…")
                    .font(.footnote)
                    .foregroundStyle(Theme.cream)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var qrPanel: some View {
        if let image = session.qrImage {
            Panel {
                VStack(spacing: 10) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220, maxHeight: 220)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                    Text("Point the opponent's iPhone Camera at this code, then open the link in Safari.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            Panel {
                VStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.gold)
                    Text("No local network address yet")
                        .font(.headline)
                        .foregroundStyle(Theme.cream)
                    Text("Connect this iPhone to Wi-Fi, or turn on Personal Hotspot and keep this screen open. Then tap Refresh.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                    Button {
                        session.refreshNetworkInfo()
                    } label: {
                        Label("Refresh Addresses", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var urlsPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Join link")
                if let primary = session.primaryJoinURL {
                    HStack(spacing: 8) {
                        Text(primary)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(Theme.cream)
                            .textSelection(.enabled)
                            .lineLimit(3)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        PillButton(icon: copiedURL ? "checkmark" : "doc.on.doc", tint: copiedURL ? Theme.success : Theme.gold) {
                            UIPasteboard.general.string = primary
                            copiedURL = true
                            Haptics.notify(.success)
                        }
                        .accessibilityLabel("Copy join link")
                    }
                    Text("Type this link into the opponent's Safari address bar if the camera cannot scan the QR code.")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("No join link yet. Connect to Wi-Fi or Personal Hotspot, then refresh.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }

                if session.hostAddresses.count > 1 {
                    SectionTitle(text: "Other addresses")
                    VStack(spacing: 8) {
                        ForEach(session.hostAddresses) { address in
                            addressRow(address)
                        }
                    }
                }
                HStack(spacing: 6) {
                    Text("Port \(session.hostPort)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 4)
                    Text("Host: White · Guest: Black · 10 min")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
    }

    private func addressRow(_ address: NetworkAddress) -> some View {
        let url = "http://\(address.urlHost):\(session.hostPort)/join/\(session.roomCode)"
        let copied = copiedAddress == url
        return Button {
            UIPasteboard.general.string = url
            copiedAddress = url
            Haptics.notify(.success)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(address.family) · \(address.interface)\(address.isLikelyHotspot ? " · hotspot" : "")")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(url)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.cream.opacity(0.88))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(copied ? Theme.success : Theme.gold)
                    .padding(.top, 2)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bgBottom.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.gold.opacity(0.16), lineWidth: 1))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.98))
        .accessibilityLabel("Copy \(address.family) address")
    }

    private var howToPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "How to join")
                step(1, "Keep this iPhone on this screen and connected to Wi-Fi or Personal Hotspot.")
                step(2, "Scan the QR code with the opponent's iPhone Camera, or open the link in Safari.")
                step(3, "The game opens in Safari as Black. The match starts as soon as the page connects.")
                step(4, "If the guest leaves Safari, the board pauses and resumes when they return to the link.")
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.black))
                .foregroundStyle(Theme.ink)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.gold))
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.cream.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var hotspotPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "No Wi-Fi? Use Personal Hotspot")
                Text("Apple does not let apps switch on Personal Hotspot or read its password. Turn it on by hand, then let the opponent join:")
                    .font(.footnote)
                    .foregroundStyle(Theme.cream.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                step(1, "Open Settings → Personal Hotspot and turn on Allow Others to Join. Stay on this screen.")
                step(2, "On the opponent's iPhone, join this iPhone's Wi-Fi network from Settings → Wi-Fi.")
                step(3, "Return here: a new hotspot address appears above. Show its QR code or link to the opponent.")
                Text("On iOS 18 and later, hotspots sometimes do not pass IPv4 traffic. If the IPv4 link does not open, use the IPv6 link listed under Other addresses.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var wifiQRPanel: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Optional: Wi-Fi QR code")
                Text("Type your hotspot or Wi-Fi name and password to show a code the opponent can scan with the Camera app. Nothing is saved or sent anywhere.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if showWiFiQR {
                    TextField("Network name (SSID)", text: $ssid)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgBottom.opacity(0.7)))
                        .foregroundStyle(Theme.cream)
                    SecureField("Password", text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgBottom.opacity(0.7)))
                        .foregroundStyle(Theme.cream)
                    Button {
                        session.makeWiFiQR(ssid: ssid, password: password)
                    } label: {
                        Label("Create Wi-Fi QR Code", systemImage: "qrcode")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                    if let image = session.wifiQRImage {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 180, maxHeight: 180)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                            .frame(maxWidth: .infinity)
                    }
                    if let message = session.wifiQRMessage {
                        Text(message)
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Button {
                        showWiFiQR = true
                    } label: {
                        Label("Show Wi-Fi QR options", systemImage: "qrcode")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false))
                }
            }
        }
    }
}
