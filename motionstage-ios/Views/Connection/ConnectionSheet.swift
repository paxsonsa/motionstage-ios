import SwiftUI

struct ConnectionSheet: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(DiscoveryService.self) private var discoveryService
    @Environment(\.dismiss) private var dismiss

    @State private var manualHost = ""
    @State private var manualPort = "4433"
    @State private var manualFingerprint = ""
    @State private var pairingToken = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Color.msBackground.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        // Discovered servers
                        sectionHeader("DISCOVERED SERVERS")
                        discoveredServersSection

                        // Manual entry
                        sectionHeader("MANUAL CONNECTION")
                        manualEntrySection

                        // Error
                        if case .error(let msg) = motionStageService.connectionState {
                            sectionHeader("ERROR")
                            Text(msg)
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(Color.msRecording)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.msRecording.opacity(0.08))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .strokeBorder(Color.msRecording.opacity(0.2), lineWidth: 0.5)
                                        )
                                )
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Connect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.msSurface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Color.msHUD)
                }
                if motionStageService.isConnected {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Disconnect") {
                            motionStageService.disconnect()
                        }
                        .foregroundStyle(Color.msRecording)
                    }
                }
            }
        }
        .onAppear { discoveryService.startBrowsing() }
        .onDisappear { discoveryService.stopBrowsing() }
        .onChange(of: motionStageService.connectionState) {
            if motionStageService.isConnected {
                dismiss()
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Color.msHUDDim)
            .tracking(2)
    }

    private var discoveredServersSection: some View {
        VStack(spacing: 0) {
            if discoveryService.servers.isEmpty {
                HStack(spacing: 12) {
                    if discoveryService.isSearching {
                        ProgressView()
                            .tint(Color.msLive)
                        Text("Scanning network...")
                            .font(.system(size: 13, weight: .regular, design: .monospaced))
                            .foregroundStyle(Color.msHUDDim)
                    } else {
                        Image(systemName: "antenna.radiowaves.left.and.right.slash")
                            .foregroundStyle(Color.msHUDMuted)
                        Text("No servers found")
                            .font(.system(size: 13, weight: .regular, design: .monospaced))
                            .foregroundStyle(Color.msHUDDim)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.msSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color.msGridLine, lineWidth: 0.5)
                        )
                )
            } else {
                VStack(spacing: 1) {
                    ForEach(discoveryService.servers) { server in
                        serverRow(server)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.msGridLine, lineWidth: 0.5)
                )
            }
        }
    }

    private func serverRow(_ server: DiscoveredServer) -> some View {
        Button {
            connectToDiscovered(server)
        } label: {
            HStack(spacing: 12) {
                // LED indicator
                Circle()
                    .fill(Color.msConnected)
                    .frame(width: 8, height: 8)
                    .shadow(color: Color.msConnected.opacity(0.4), radius: 3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(server.name)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.msHUDBright)
                    Text(server.address)
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .foregroundStyle(Color.msHUDDim)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.msHUDDim)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.msSurface)
        }
        .buttonStyle(.plain)
    }

    private var manualEntrySection: some View {
        VStack(spacing: 12) {
            inputField("Host", text: $manualHost, placeholder: "192.168.1.100")
            inputField("Port", text: $manualPort, placeholder: "4433", keyboard: .numberPad)
            inputField("Cert Fingerprint", text: $manualFingerprint, placeholder: "Optional (SHA-256 hex)")
            inputField("Pairing Token", text: $pairingToken, placeholder: "Optional")

            Button {
                connectManual()
            } label: {
                Text("CONNECT")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .tracking(1.5)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(manualHost.isEmpty ? Color.msHUDMuted : Color.msLive)
                    )
            }
            .disabled(manualHost.isEmpty)
        }
    }

    private func inputField(
        _ label: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Color.msHUDDim)
                .tracking(1)

            TextField(placeholder, text: text)
                .font(.system(size: 14, weight: .regular, design: .monospaced))
                .foregroundStyle(Color.msHUDBright)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.msSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color.msGridLine, lineWidth: 0.5)
                        )
                )
        }
    }

    // MARK: - Actions

    private func connectToDiscovered(_ server: DiscoveredServer) {
        Task {
            if let address = await discoveryService.resolve(server) {
                await motionStageService.connect(
                    serverAddress: address,
                    fingerprint: server.certFingerprint,
                    pairingToken: pairingToken.isEmpty ? nil : pairingToken
                )
            }
        }
    }

    private func connectManual() {
        let host = manualHost
        let port = manualPort
        let token = pairingToken.isEmpty ? nil : pairingToken
        let fingerprint = manualFingerprint
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let pinnedFingerprint = fingerprint.isEmpty ? nil : fingerprint
        Task {
            let address = DiscoveryService.formatSocketAddress(host: host, port: port)
            await motionStageService.connect(
                serverAddress: address,
                fingerprint: pinnedFingerprint,
                pairingToken: token
            )
        }
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Searching") {
    PreviewHarness {
        ConnectionSheet()
    }
}

#Preview("Servers Found") {
    PreviewHarness(discoveredServers: PreviewData.sampleServers) {
        ConnectionSheet()
    }
}

#Preview("Connected") {
    PreviewHarness(connection: .connected(sessionID: "preview-abc123")) {
        ConnectionSheet()
    }
}

#Preview("Error") {
    PreviewHarness(connection: .error("Connection refused: server unreachable")) {
        ConnectionSheet()
    }
}

#endif
