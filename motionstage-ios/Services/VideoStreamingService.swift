import Foundation
import MotionStageClient
import Observation
import OSLog
import WebRTC

enum VideoStreamState: Equatable, Sendable {
    case disabled
    case enabling
    case enabled
    case error(String)

    var isEnabled: Bool {
        switch self {
        case .enabling, .enabled:
            return true
        case .disabled, .error:
            return false
        }
    }
}

@MainActor
@Observable
final class VideoStreamingService: NSObject {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.motionstage.ios",
        category: "VideoStreamingService"
    )

    var state: VideoStreamState = .disabled
    var serverVideoAvailable: Bool = false
    var serverVideoDescriptorSet: Bool = false
    var serverVideoPeerCount: Int = 0
    var serverVideoLastFrameAgeMs: Int64?

    private weak var motionStageService: MotionStageService?
    private var peerConnectionFactory: RTCPeerConnectionFactory
    private var peerConnection: RTCPeerConnection?
    private var remoteVideoTrack: RTCVideoTrack?
    private weak var renderer: RTCVideoRenderer?
    private var signalTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?

    override init() {
        RTCInitializeSSL()
        let encoderFactory = RTCDefaultVideoEncoderFactory()
        let decoderFactory = RTCDefaultVideoDecoderFactory()
        self.peerConnectionFactory = RTCPeerConnectionFactory(
            encoderFactory: encoderFactory,
            decoderFactory: decoderFactory
        )
        super.init()
    }

    deinit {}

    func configure(motionStageService: MotionStageService) {
        self.motionStageService = motionStageService
        updateConnectionState(isConnected: motionStageService.isConnected)
    }

    func toggle() {
        if state.isEnabled {
            stop()
        } else {
            Task { await start() }
        }
    }

    func start() async {
        guard !state.isEnabled else { return }
        guard let motionStageService else {
            state = .error("Video service is not configured")
            return
        }
        guard motionStageService.isConnected else {
            state = .error("Connect before enabling video")
            return
        }
        await refreshServerVideoStatus()
        guard serverVideoAvailable else {
            state = .error("Server video stream unavailable")
            return
        }

        state = .enabling

        do {
            let pc = try makePeerConnection()
            peerConnection = pc

            let offer = try await motionStageService.createVideoOffer()
            try await setRemoteDescription(RTCSessionDescription(type: .offer, sdp: offer.sdp), on: pc)

            let answer = try await createAnswer(on: pc)
            try await setLocalDescription(answer, on: pc)
            try await motionStageService.sendVideoAnswer(answer.sdp)

            state = .enabled
            Self.logger.info("Video stream negotiated and enabled")
            startSignalPolling()
        } catch {
            Self.logger.error("Failed to start video streaming error=\(error.localizedDescription, privacy: .public)")
            cleanupPeerConnection()
            state = .error(error.localizedDescription)
        }
    }

    func stop() {
        signalTask?.cancel()
        signalTask = nil
        cleanupPeerConnection()
        state = .disabled
        Self.logger.info("Video stream disabled")
    }

    func updateConnectionState(isConnected: Bool) {
        if !isConnected {
            statusTask?.cancel()
            statusTask = nil
            serverVideoAvailable = false
            serverVideoDescriptorSet = false
            serverVideoPeerCount = 0
            serverVideoLastFrameAgeMs = nil
            return
        }
        startStatusPolling()
    }

    func attachRenderer(_ renderer: RTCVideoRenderer) {
        if let currentTrack = remoteVideoTrack {
            currentTrack.add(renderer)
        }
        self.renderer = renderer
    }

    func detachRenderer(_ renderer: RTCVideoRenderer) {
        if let currentTrack = remoteVideoTrack {
            currentTrack.remove(renderer)
        }
        if self.renderer === renderer {
            self.renderer = nil
        }
    }

    private func makePeerConnection() throws -> RTCPeerConnection {
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        config.continualGatheringPolicy = .gatherContinually

        let constraints = RTCMediaConstraints(
            mandatoryConstraints: nil,
            optionalConstraints: ["DtlsSrtpKeyAgreement": "true"]
        )

        guard let pc = peerConnectionFactory.peerConnection(
            with: config,
            constraints: constraints,
            delegate: self
        ) else {
            throw MotionStageError.internalError("failed to create RTCPeerConnection")
        }
        return pc
    }

    private func startSignalPolling() {
        signalTask?.cancel()
        signalTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    guard let service = self.motionStageService else { break }
                    if let signal = try service.nextVideoSignal() {
                        await self.handleRemoteSignal(signal)
                    } else {
                        try await Task.sleep(nanoseconds: 150_000_000)
                    }
                } catch {
                    if Task.isCancelled { break }
                    Self.logger.warning("Video signal polling error=\(error.localizedDescription, privacy: .public)")
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
    }

    private func startStatusPolling() {
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refreshServerVideoStatus()
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    break
                }
            }
        }
    }

    private func refreshServerVideoStatus() async {
        guard let service = motionStageService, service.isConnected else {
            serverVideoAvailable = false
            serverVideoDescriptorSet = false
            serverVideoPeerCount = 0
            serverVideoLastFrameAgeMs = nil
            return
        }

        do {
            let status = try await service.videoStreamStatus()
            serverVideoAvailable = status.available
            serverVideoDescriptorSet = status.descriptorSet
            serverVideoPeerCount = Int(status.peerCount)
            serverVideoLastFrameAgeMs = status.lastFrameAgeMs
        } catch {
            serverVideoAvailable = false
            serverVideoDescriptorSet = false
            serverVideoPeerCount = 0
            serverVideoLastFrameAgeMs = nil
            Self.logger.debug("Video status poll failed error=\(error.localizedDescription, privacy: .public)")
        }
    }

    private func handleRemoteSignal(_ signal: VideoSignal) async {
        guard let pc = peerConnection else { return }

        do {
            switch signal {
            case .ice(_, _, let candidate, let sdpMid, let sdpMLineIndex):
                let ice = RTCIceCandidate(
                    sdp: candidate,
                    sdpMLineIndex: Int32(sdpMLineIndex ?? 0),
                    sdpMid: sdpMid
                )
                try await pc.add(ice)
            case .sdp(_, _, let type, let sdp):
                let rtcType: RTCSdpType = type == .offer ? .offer : .answer
                let remoteDescription = RTCSessionDescription(type: rtcType, sdp: sdp)
                try await setRemoteDescription(remoteDescription, on: pc)

                if type == .offer {
                    let answer = try await createAnswer(on: pc)
                    try await setLocalDescription(answer, on: pc)
                    try await motionStageService?.sendVideoAnswer(answer.sdp)
                }
            }
        } catch {
            Self.logger.error("Failed to handle remote signal error=\(error.localizedDescription, privacy: .public)")
        }
    }

    private func createAnswer(on peerConnection: RTCPeerConnection) async throws -> RTCSessionDescription {
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        return try await withCheckedThrowingContinuation { continuation in
            peerConnection.answer(for: constraints) { description, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let description else {
                    continuation.resume(throwing: MotionStageError.protocolError("missing SDP answer"))
                    return
                }
                continuation.resume(returning: description)
            }
        }
    }

    private func setRemoteDescription(_ description: RTCSessionDescription, on peerConnection: RTCPeerConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peerConnection.setRemoteDescription(description) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private func setLocalDescription(_ description: RTCSessionDescription, on peerConnection: RTCPeerConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peerConnection.setLocalDescription(description) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private func cleanupPeerConnection() {
        if let renderer, let remoteVideoTrack {
            remoteVideoTrack.remove(renderer)
        }
        remoteVideoTrack = nil
        peerConnection?.close()
        peerConnection = nil
    }

    private func bindRemoteVideoTrack(_ track: RTCVideoTrack) {
        if remoteVideoTrack === track { return }
        if let renderer, let existingTrack = remoteVideoTrack {
            existingTrack.remove(renderer)
        }
        remoteVideoTrack = track
        if let renderer {
            track.add(renderer)
        }
    }
}

extension VideoStreamingService: RTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {
        if let videoTrack = stream.videoTracks.first {
            Task { @MainActor [weak self] in
                self?.bindRemoteVideoTrack(videoTrack)
            }
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}

    nonisolated func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        Task { @MainActor [weak self] in
            guard let self, let service = self.motionStageService else { return }
            do {
                try await service.sendVideoIce(
                    candidate: candidate.sdp,
                    sdpMid: candidate.sdpMid,
                    sdpMLineIndex: UInt16(candidate.sdpMLineIndex)
                )
            } catch {
                Self.logger.warning("Failed to send local ICE candidate error=\(error.localizedDescription, privacy: .public)")
            }
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCPeerConnectionState) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didStartReceivingOn transceiver: RTCRtpTransceiver) {
        if let videoTrack = transceiver.receiver.track as? RTCVideoTrack {
            Task { @MainActor [weak self] in
                self?.bindRemoteVideoTrack(videoTrack)
            }
        }
    }
}
