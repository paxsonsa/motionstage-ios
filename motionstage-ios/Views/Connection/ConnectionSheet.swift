import SwiftUI

struct ConnectionSheet: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(DiscoveryService.self) private var discoveryService
    @Environment(\.dismiss) private var dismiss

    @State private var manualHost = ""
    @State private var manualPort = "4433"
    @State private var pairingToken = ""

    var body: some View {
        NavigationStack {
            List {
                // Discovered servers
                Section {
                    if discoveryService.servers.isEmpty {
                        if discoveryService.isSearching {
                            HStack {
                                ProgressView()
                                Text("Searching...")
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("No servers found")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(discoveryService.servers) { server in
                            ServerRowView(server: server) {
                                connectToDiscovered(server)
                            }
                        }
                    }
                } header: {
                    Text("Discovered Servers")
                }

                // Manual entry
                Section {
                    TextField("Host", text: $manualHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Port", text: $manualPort)
                        .keyboardType(.numberPad)

                    TextField("Pairing Token (optional)", text: $pairingToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Connect") {
                        connectManual()
                    }
                    .disabled(manualHost.isEmpty)
                } header: {
                    Text("Manual Connection")
                }

                // Status
                if case .error(let msg) = motionStageService.connectionState {
                    Section {
                        Text(msg)
                            .foregroundStyle(.red)
                            .font(.caption)
                    } header: {
                        Text("Error")
                    }
                }
            }
            .navigationTitle("Connect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if motionStageService.isConnected {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Disconnect") {
                            motionStageService.disconnect()
                        }
                        .foregroundStyle(.red)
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
        Task {
            let address = DiscoveryService.formatSocketAddress(host: host, port: port)
            await motionStageService.connect(serverAddress: address, pairingToken: token)
        }
    }
}
