import SwiftUI

#if os(macOS)
import AppKit
#endif

struct TransferPairingView: View {
    @EnvironmentObject private var pairing: TransferPairing
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        #if os(macOS)
        VStack(alignment: .leading, spacing: 16) {
            Text("Device Pairing")
                .font(.title2)
                .accessibilityAddTraits(.isHeader)
            MacTransferPairingView(pairing: pairing, listener: pairing.listener)
            Button("Done") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(24)
        .frame(width: 500)
        #else
        NavigationStack {
            PhoneTransferPairingView(pairing: pairing, discovery: pairing.discovery)
                .navigationTitle("Device Pairing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .onAppear { pairing.beginDiscovery() }
        .onDisappear { pairing.endDiscovery() }
        #endif
    }
}

#if os(macOS)

private struct MacTransferPairingView: View {
    @ObservedObject var pairing: TransferPairing
    @ObservedObject var listener: TransferListener

    private var isSharing: Bool {
        switch listener.state {
        case .starting, .ready: return true
        case .idle, .permissionDenied, .unavailable: return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            status
            if let code = pairing.pairingCode {
                Text("Open Device Pairing on your iPhone and paste the full code before it expires.")
                Text(code)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Copy Code", systemImage: "document.on.document") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                }
            }
            if let message = pairing.message {
                Text(message)
            }
            HStack {
                if pairing.hasPairedPhone {
                    if !isSharing {
                        Button("Start Sharing") { pairing.resumeSharing() }
                    }
                    Button("Revoke iPhone", role: .destructive) { pairing.revokePhone() }
                } else {
                    Button(pairing.pairingCode == nil ? "Show Pairing Code" : "New Pairing Code") { pairing.offerPairing() }
                }
                if listener.state != .idle {
                    Button("Stop Sharing") { pairing.stopSharing() }
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch listener.state {
        case .idle:
            Text(pairing.hasPairedPhone ? "Sharing is off. Your iPhone is still paired." : "Sharing is off.")
        case .starting:
            ProgressView("Starting sharing…")
                .controlSize(.small)
        case .ready:
            Text(pairing.hasPairedPhone ? "Sharing with your paired iPhone." : "Available to pair on the local network.")
        case .permissionDenied:
            Text("Allow Local Network access for Animenz Player in System Settings.")
        case .unavailable:
            Text("Sharing is unavailable. Check your network connection and try again.")
        }
    }
}

#else

private struct PhoneTransferPairingView: View {
    @ObservedObject var pairing: TransferPairing
    @ObservedObject var discovery: TransferDiscovery
    @State private var selectedPeerID: TransferPeer.ID?
    @State private var code = ""

    private var selectedPeer: TransferPeer? {
        discovery.peers.first { $0.id == selectedPeerID }
    }

    var body: some View {
        Form {
            Section("Nearby Macs") {
                if discovery.peers.isEmpty {
                    discoveryStatus
                } else {
                    Picker("Mac", selection: $selectedPeerID) {
                        Text("Select a Mac").tag(Optional<TransferPeer.ID>.none)
                        ForEach(discovery.peers) { peer in
                            Text(peer.name).tag(Optional(peer.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .disabled(pairing.isWorking)
                }
            }
            if pairing.isPaired {
                Section("Paired Mac") {
                    mediaPullStatus
                    Button("Check Connection") {
                        if let selectedPeer { pairing.checkConnection(with: selectedPeer) }
                    }
                    .disabled(selectedPeer == nil || pairing.isWorking)

                    Button("Forget Mac", role: .destructive) { pairing.forgetMac() }
                        .disabled(pairing.isWorking)
                }
            } else {
                Section {
                    TextField("Pairing Code", text: $code, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(pairing.isWorking)
                    Button("Pair with Mac") {
                        if let selectedPeer { pairing.pair(code: code, with: selectedPeer) }
                    }
                    .disabled(selectedPeer == nil || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pairing.isWorking)
                } footer: {
                    Text("Open Device Pairing on your Mac and paste the full code here.")
                }
            }
            if pairing.isWorking {
                ProgressView("Connecting…")
            }
            if let message = pairing.message {
                Text(message)
            }
        }
        .onChange(of: discovery.peers.map(\.id), initial: true) { _, peerIDs in
            if let selectedPeerID, peerIDs.contains(selectedPeerID) { return }
            selectedPeerID = peerIDs.count == 1 ? peerIDs.first : nil
        }
        .onChange(of: pairing.isPaired) { _, isPaired in
            if isPaired { code = "" }
        }
    }

    @ViewBuilder
    private var mediaPullStatus: some View {
        switch pairing.mediaPullStatus {
        case .waitingForMac:
            Text("Waiting for the paired Mac.")
        case .receiving:
            ProgressView("Receiving library items…")
        case .upToDate:
            Text("Library is up to date.")
        case .interrupted:
            Text("Library transfer was interrupted.")
            Button("Retry Transfer") { pairing.retryMediaPull() }
        }
    }

    @ViewBuilder
    private var discoveryStatus: some View {
        switch discovery.state {
        case .idle, .starting:
            ProgressView("Looking for Macs…")
        case .ready:
            Text("Make sure your Mac is awake, sharing, and on the same network.")
        case .permissionDenied:
            Text("Allow Local Network access for Animenz Player in Settings.")
        case .unavailable:
            Text("Mac discovery is unavailable. Check your network connection and reopen Device Pairing.")
        }
    }
}

#endif
