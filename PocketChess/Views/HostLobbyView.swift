import SwiftUI
import UIKit
import Combine

/// The host lobby: room code, join QR code, selectable network links, a
/// Local Network permission check and a Wi-Fi QR sheet. Everything sits in one
/// centered column that always fits a phone screen.
struct HostLobbyView: View {
    @EnvironmentObject var session: GameSession
    @State private var ssid = ""
    @State private var password = ""
    @State private var showWiFiQR = false
    @State private var copiedURL = false

    var body: some View {
        CenteredScreen(maxWidth: 460, spacing: 8) {
            header
            if session.localNetworkStatus == .denied {
                permissionPanel
            }
            if let error = session.serverError {
                errorPanel(error)
            } else if !session.serverRunning {
                startingRow
            }
            joinPanel
            linkPanel
            stepsRow
            networkStatusLine
            actionRow
        }
        .sheet(isPresented: $showWiFiQR) {
            wifiQRSheet
        }
        .onAppear {
            session.refreshNetworkInfo()
            if session.localNetworkStatus == .unavailable {
                session.checkLocalNetwork()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            session.refreshNetworkInfo()
            if session.localNetworkStatus != .allowed {
                session.checkLocalNetwork()
            }
        }
        .onChange(of: session.primaryJoinURL) { _, _ in
            copiedURL = false
        }
        .task {
            await watchNetwork()
        }
    }

    /// Polls the local addresses while the lobby is open. When the host turns on
    /// Personal Hotspot (for example from Control Center, without leaving the
    /// app), the hotspot link and QR code appear within two seconds.
    @MainActor
    private func watchNetwork() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { break }
            session.refreshNetworkInfo()
        }
    }

    private var selectedAddress: NetworkAddress? {
        session.hostAddresses.first { $0.id == session.selectedJoinAddressID }
    }

    /// One-line hint that tells the host which link the guest should use.
    private var networkHint: String {
        if selectedAddress?.isLikelyHotspot == true {
            return "Using Personal Hotspot. The guest joins your hotspot and scans this code."
        }
        if session.hotspotDetected {
            return "Personal Hotspot is on. Guest on your hotspot? Tap Hotspot above."
        }
        if session.hostAddresses.count > 1 {
            return "Tap the network the guest uses (Wi-Fi or IPv6)."
        }
        if selectedAddress?.isWiFi == true {
            return "Guest joins the same Wi-Fi and scans this code."
        }
        return "Guest joins this network and scans this code."
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(session.hostingMode == .power ? "Host Power Chess" : "Host Match")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("Waiting for the guest to open the link in Safari")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 2)
            statusPill
        }
    }

    private var statusPill: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(session.guestConnected ? Theme.success : (session.serverRunning ? Theme.gold : Theme.muted))
                .frame(width: 6, height: 6)
            Text(session.guestConnected ? "Guest joined" : (session.serverRunning ? "Room open" : "Starting…"))
                .font(.caption2.weight(.bold))
                .foregroundStyle(session.guestConnected ? Theme.success : Theme.gold)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.panel))
        .overlay(Capsule().stroke((session.guestConnected ? Theme.success : Theme.gold).opacity(0.4), lineWidth: 1))
        .fixedSize()
    }

    // MARK: - Join card

    private var joinPanel: some View {
        Panel(padding: 8) {
            HStack(spacing: 10) {
                qrView
                VStack(alignment: .leading, spacing: 2) {
                    Text("ROOM CODE")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.muted)
                    Text(session.roomCode.isEmpty ? "----" : session.roomCode)
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .tracking(4)
                        .foregroundStyle(Theme.gold)
                        .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(session.hostingMode == .power ? "Power Chess · 10 min per side" : "Standard Chess · 10 min per side")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("Host: White · Guest: Black")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text("Scan with Camera, then open the link in Safari.")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var qrView: some View {
        if let image = session.qrImage {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 116, height: 116)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.bgBottom.opacity(0.7))
                .frame(width: 128, height: 128)
                                    .overlay(
                    VStack(spacing: 4) {
                        Image(systemName: "personalhotspot")
                            .font(.title3)
                            .foregroundStyle(Theme.gold)
                        Text("No Wi-Fi or hotspot yet")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(Theme.cream)
                            .multilineTextAlignment(.center)
                        Text("Join Wi-Fi or turn on Personal Hotspot in Settings or Control Center. This screen updates by itself.")
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(6)
                )
        }
    }

    // MARK: - Link panel

    @ViewBuilder
    private var linkPanel: some View {
        if let primary = session.primaryJoinURL {
            Panel(padding: 8) {
                VStack(spacing: 5) {
                    if session.hostAddresses.count > 1 {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 5)], spacing: 5) {
                            ForEach(session.hostAddresses) { address in
                                let active = session.selectedJoinAddressID == address.id
                                Button {
                                    session.selectJoinAddress(address)
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: address.isLikelyHotspot ? "personalhotspot" : (address.isWiFi ? "wifi" : "globe"))
                                            .font(.system(size: 9, weight: .bold))
                                        Text(address.shortLabel)
                                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.62)
                                    }
                                    .foregroundStyle(active ? Theme.ink : Theme.cream)
                                    .padding(.horizontal, 5)
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 28)
                                    .background(
                                        Capsule().fill(
                                            active
                                                ? AnyShapeStyle(Theme.goldGradient)
                                                : AnyShapeStyle(Theme.panelLight)
                                        )
                                    )
                                    .overlay(Capsule().stroke(Theme.gold.opacity(active ? 0.0 : 0.34), lineWidth: 1))
                                }
                                .buttonStyle(PressScaleButtonStyle(scale: 0.94))
                            }
                        }
                    } else if let only = session.hostAddresses.first {
                        Text("\(only.shortLabel) · \(only.address)")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    HStack(spacing: 4) {
                        Image(systemName: session.hotspotDetected ? "personalhotspot" : "wifi")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(session.hotspotDetected ? Theme.success : Theme.gold)
                        Text(networkHint)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(session.hotspotDetected ? Theme.cream : Theme.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 6) {
                        Text(primary)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Theme.cream)
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .minimumScaleFactor(0.65)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                        PillButton(icon: copiedURL ? "checkmark" : "doc.on.doc",
                                   tint: copiedURL ? Theme.success : Theme.gold, height: 28) {
                            UIPasteboard.general.string = primary
                            copiedURL = true
                            Haptics.notify(.success)
                        }
                        .accessibilityLabel("Copy join link")
                    }
                    Text("If the page does not open, tap another link chip above. Both iPhones must be on the same Wi-Fi or hotspot.")
                        .font(.system(size: 8.5))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var stepsRow: some View {
        Text("1 Keep this screen open  ·  2 Guest joins Wi-Fi or hotspot and scans  ·  3 Guest plays Black")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Theme.cream.opacity(0.85))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private var networkStatusLine: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor)
                .frame(width: 5, height: 5)
            Text(statusText)
                .font(.system(size: 8.5))
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.leading)
        }
    }

    private var statusColor: Color {
        switch session.localNetworkStatus {
        case .allowed: return Theme.success
        case .denied: return Theme.danger
        case .checking: return Theme.gold
        case .unavailable: return Theme.muted
        }
    }

    private var statusText: String {
        switch session.localNetworkStatus {
        case .allowed: return "Local Network allowed"
        case .checking: return "Allow Local Network when iPhone asks"
        case .denied: return "Local Network is off — turn on Pocket Chess in Settings"
        case .unavailable: return "If the guest cannot connect: Settings → Privacy & Security → Local Network → Pocket Chess"
        }
    }

    private var actionRow: some View {
        HStack(spacing: 6) {
            Button {
                session.refreshNetworkInfo()
                if session.localNetworkStatus != .allowed {
                    session.checkLocalNetwork()
                }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
            Button {
                showWiFiQR = true
            } label: {
                Label("Wi-Fi QR", systemImage: "qrcode")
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

    // MARK: - Optional panels

    private var permissionPanel: some View {
        Panel(padding: 8) {
            VStack(spacing: 5) {
                Label("Local Network is off for Pocket Chess", systemImage: "wifi.exclamationmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.danger)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("The guest cannot connect until you allow it. Open Settings → Privacy & Security → Local Network, turn on Pocket Chess, then come back.")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.cream.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Open Settings", systemImage: "gearshape.fill")
                }
                .buttonStyle(GoldButtonStyle(compact: true))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func errorPanel(_ message: String) -> some View {
        Panel(padding: 8) {
            VStack(spacing: 4) {
                Label("The room server could not start", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.danger)
                Text(message)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Change the host port in Settings, or close this room and try again.")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var startingRow: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.small)
                .tint(Theme.gold)
            Text(session.serverNotice.map { "Waiting for network: \($0)" } ?? "Opening the room server…")
                .font(.system(size: 10))
                .foregroundStyle(Theme.cream)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel.opacity(0.7)))
    }

    // MARK: - Wi-Fi QR sheet

    private var wifiQRSheet: some View {
        ZStack {
            WalnutBackground()
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Wi-Fi QR")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.cream)
                        Text("The guest scans this to join your Wi-Fi or Personal Hotspot")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 2)
                    Button {
                        showWiFiQR = false
                    } label: {
                        Label("Close", systemImage: "xmark")
                    }
                    .buttonStyle(GoldButtonStyle(prominent: false, compact: true))
                    .frame(maxWidth: 92)
                }
                Panel(padding: 10) {
                    VStack(spacing: 7) {
                        TextField("Wi-Fi or hotspot name", text: $ssid)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 12))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.bgBottom.opacity(0.7)))
                            .foregroundStyle(Theme.cream)
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.gold.opacity(0.24), lineWidth: 1))
                        SecureField("Password", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 12))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.bgBottom.opacity(0.7)))
                            .foregroundStyle(Theme.cream)
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.gold.opacity(0.24), lineWidth: 1))
                        Button {
                            session.makeWiFiQR(ssid: ssid, password: password)
                        } label: {
                            Label("Create Wi-Fi QR", systemImage: "qrcode")
                        }
                        .buttonStyle(GoldButtonStyle())
                        if let image = session.wifiQRImage {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 150, height: 150)
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                        }
                    }
                }
                Text(session.wifiQRMessage ?? "Nothing is saved. Apple does not let apps turn on Personal Hotspot.")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
