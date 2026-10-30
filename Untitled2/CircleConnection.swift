//
//  CircleConnection.swift
//  Untitled2
//

import Foundation
import CryptoKit
import WebRTC

// MARK: - Minimal signaling protocol (connection setup only)
//
// The signaling endpoint is a WebSocket the circle configures. The app ships
// with none, and none is hosted for you. The endpoint brokers connection
// setup only: it sees a random room id, random peer ids, SDP offers/answers,
// ICE candidates, and ephemeral public keys. It never sees names, membership
// records, or messages — relayed messages arrive sealed and stay sealed.
//
//  →  {"type":"join","room":"<circleID>","peer":"<selfPeerID>","eph":"<ephemeral pubkey, base64>"}
//  ←  {"type":"peers","room":"<circleID>","peers":[{"peer":"<id>","eph":"<base64>"}, …]}
//  →  {"type":"signal","room":"…","from":"<self>","to":"<peer>","sdp":{"type":"offer"|"answer","sdp":"…"}}
//  →  {"type":"signal","room":"…","from":"<self>","to":"<peer>","candidate":{"sdpMid":"0","sdpMLineIndex":0,"candidate":"…"}}
//  →  {"type":"relay","room":"…","from":"<self>","to":"<peer>","sealed":"<ChaChaPoly box, base64>"}

struct SignalMessage: Codable {
    var type: String
    var room: String?
    var peer: String?
    var eph: String?
    var peers: [PeerAnnouncement]?
    var from: String?
    var to: String?
    var sdp: SDPPayload?
    var candidate: CandidatePayload?
    var sealed: String?

    struct PeerAnnouncement: Codable {
        var peer: String
        var eph: String?
    }

    struct SDPPayload: Codable {
        var type: String
        var sdp: String
    }

    struct CandidatePayload: Codable {
        var sdpMid: String?
        var sdpMLineIndex: Int32
        var candidate: String
    }
}

/// What travels inside a data channel or an opened relay box. `app` payloads
/// are what the messaging feature will send; ping/pong prove the link works.
struct WireMessage: Codable {
    var kind: String
    var body: String?
}

// MARK: - Connection state

enum CircleLinkState: Equatable {
    case offline
    case connecting
    case direct
    case relayed

    /// The label shown in the UI, verbatim.
    var label: String {
        switch self {
        case .offline: return "Not connected"
        case .connecting: return "Looking for the circle…"
        case .direct: return "Direct"
        case .relayed: return "Relayed — encrypted, but not direct"
        }
    }
}

// MARK: - Relay cryptography

/// End-to-end sealing for the relay fallback. Each device generates an
/// ephemeral X25519 keypair per session; the keys are exchanged through the
/// signaling step (they are connection setup material), and every relay
/// message is sealed with a key only the two devices can derive.
enum RelaySealer {
    static func sharedKey(
        privateKey: Curve25519.KeyAgreement.PrivateKey,
        peerPublicKey: Curve25519.KeyAgreement.PublicKey,
        circleID: UUID
    ) -> SymmetricKey? {
        guard let secret = try? privateKey.sharedSecretFromKeyAgreement(with: peerPublicKey) else { return nil }
        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data("capacityos-circle-relay-v1".utf8),
            sharedInfo: Data(circleID.uuidString.utf8),
            outputByteCount: 32
        )
    }

    static func seal(_ data: Data, key: SymmetricKey) -> Data? {
        try? ChaChaPoly.seal(data, using: key).combined
    }

    static func open(_ data: Data, key: SymmetricKey) -> Data? {
        guard let box = try? ChaChaPoly.SealedBox(combined: data) else { return nil }
        return try? ChaChaPoly.open(box, using: key)
    }
}

// MARK: - Signaling client

/// A WebSocket to the circle's signaling endpoint. It forwards connection
/// setup messages both ways; it has no idea what the circle is about.
final class SignalingClient: NSObject {
    var onMessage: ((SignalMessage) -> Void)?
    var onOpen: (() -> Void)?
    var onClose: (() -> Void)?

    private(set) var isOpen = false
    private var task: URLSessionWebSocketTask?
    private lazy var session = URLSession(configuration: .default)

    func connect(to url: URL) {
        disconnect()
        let task = session.webSocketTask(with: url)
        self.task = task
        task.resume()
        receiveNext()
    }

    func send(_ message: SignalMessage) {
        guard let task, let data = try? JSONEncoder().encode(message) else { return }
        task.send(.data(data)) { [weak self] error in
            if error != nil {
                DispatchQueue.main.async { self?.handleClose() }
            }
        }
    }

    func disconnect() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        handleClose()
    }

    private func handleClose() {
        guard isOpen else { return }
        isOpen = false
        onOpen = nil
        onClose?()
        onClose = nil
    }

    private func receiveNext() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let response):
                if case .data(let data) = response,
                   let message = try? JSONDecoder().decode(SignalMessage.self, from: data) {
                    if !self.isOpen {
                        self.isOpen = true
                        self.onOpen?()
                    }
                    self.onMessage?(message)
                }
                self.receiveNext()
            case .failure:
                DispatchQueue.main.async { self.handleClose() }
            }
        }
    }
}

// MARK: - Peer link (one WebRTC connection to one other device)

final class PeerLink: NSObject, RTCPeerConnectionDelegate, RTCDataChannelDelegate {
    let peerID: String
    private(set) var channelOpen = false
    var ephemeralKey: Curve25519.KeyAgreement.PublicKey?
    private(set) var sharedKey: SymmetricKey?

    private var peerConnection: RTCPeerConnection?
    private var channel: RTCDataChannel?
    private var localPrivateKey: Curve25519.KeyAgreement.PrivateKey
    private let circleID: UUID
    private var onStateChange: (() -> Void)?
    private var onWireMessage: ((WireMessage) -> Void)?
    private var pendingCandidates: [SignalMessage.CandidatePayload] = []
    private var remoteDescriptionSet = false

    init(
        peerID: String,
        circleID: UUID,
        localPrivateKey: Curve25519.KeyAgreement.PrivateKey,
        peerConnection: RTCPeerConnection,
        onStateChange: @escaping () -> Void,
        onWireMessage: @escaping (WireMessage) -> Void
    ) {
        self.peerID = peerID
        self.circleID = circleID
        self.localPrivateKey = localPrivateKey
        self.peerConnection = peerConnection
        self.onStateChange = onStateChange
        self.onWireMessage = onWireMessage
        super.init()
        peerConnection.delegate = self
    }

    /// The initiator creates the data channel and the offer.
    func makeOffer() {
        let config = RTCDataChannelConfiguration()
        guard let pc = peerConnection,
              let channel = pc.dataChannel(forLabel: "circle", configuration: config)
        else { return }
        channel.delegate = self
        self.channel = channel

        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        pc.offer(for: constraints) { [weak self] sdp, error in
            guard let self, let sdp else { return }
            if error != nil { return }
            self.peerConnection?.setLocalDescription(sdp) { [weak self] _ in
                guard let self, let local = self.peerConnection?.localDescription else { return }
                self.sendDescription(type: Self.typeString(sdp.type), sdp: local.sdp)
            }
        }
    }

    /// The responder answers the offer it received.
    func acceptOffer(_ sdp: SignalMessage.SDPPayload) {
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let remote = RTCSessionDescription(type: .offer, sdp: sdp.sdp)
        peerConnection?.setRemoteDescription(remote) { [weak self] error in
            guard let self else { return }
            if error != nil { return }
            self.remoteDescriptionSet = true
            self.flushPendingCandidates()
            self.peerConnection?.answer(for: constraints) { [weak self] answer, error in
                guard let self, let answer else { return }
                if error != nil { return }
                self.peerConnection?.setLocalDescription(answer) { [weak self] _ in
                    guard let self, let local = self.peerConnection?.localDescription else { return }
                    self.sendDescription(type: "answer", sdp: local.sdp)
                }
            }
        }
    }

    private static func typeString(_ type: RTCSdpType) -> String {
        type == .offer ? "offer" : "answer"
    }

    func acceptAnswer(_ sdp: SignalMessage.SDPPayload) {
        let remote = RTCSessionDescription(type: .answer, sdp: sdp.sdp)
        peerConnection?.setRemoteDescription(remote) { [weak self] error in
            guard let self else { return }
            if error == nil {
                self.remoteDescriptionSet = true
                self.flushPendingCandidates()
            }
        }
    }

    func addCandidate(_ candidate: SignalMessage.CandidatePayload) {
        let ice = RTCIceCandidate(sdp: candidate.candidate, sdpMLineIndex: candidate.sdpMLineIndex, sdpMid: candidate.sdpMid)
        if remoteDescriptionSet {
            peerConnection?.add(ice) { _ in }
        } else {
            pendingCandidates.append(candidate)
        }
    }

    func adoptEphemeralKey(_ base64: String) {
        guard let data = Data(base64Encoded: base64),
              let key = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: data)
        else { return }
        ephemeralKey = key
        deriveSharedKey()
    }

    private func deriveSharedKey() {
        guard let ephemeralKey else { return }
        sharedKey = RelaySealer.sharedKey(
            privateKey: localPrivateKey,
            peerPublicKey: ephemeralKey,
            circleID: circleID
        )
    }

    /// Sends over the direct channel when it's open, otherwise seals the
    /// payload for the relay (when the circle enabled the fallback).
    func send(_ message: WireMessage, viaRelay relaySender: ((SignalMessage) -> Void)? = nil) -> Bool {
        if channelOpen, let channel {
            guard let encoded = WireMessage.encode(message) else { return false }
            channel.sendData(RTCDataBuffer(data: encoded, isBinary: false))
            return true
        }
        guard let relaySender, let key = sharedKey,
              let data = WireMessage.encode(message),
              let sealed = RelaySealer.seal(data, key: key)
        else { return false }
        relaySender(SignalMessage(type: "relay", to: peerID, sealed: sealed.base64EncodedString()))
        return true
    }

    /// A message that arrived over the open direct channel.
    func handleDirectMessage(_ data: Data) {
        guard let message = WireMessage.decode(data) else { return }
        if message.kind == "ping" {
            _ = send(WireMessage(kind: "pong"))
            return
        }
        onWireMessage?(message)
    }

    /// A message that arrived through the signaling relay, unsealed.
    func handleRelayMessage(_ data: Data, relaySender: @escaping (SignalMessage) -> Void) {
        guard let message = WireMessage.decode(data) else { return }
        if message.kind == "ping" {
            _ = send(WireMessage(kind: "pong"), viaRelay: relaySender)
            return
        }
        onWireMessage?(message)
    }

    func close() {
        channel?.close()
        peerConnection?.close()
        channel = nil
        peerConnection = nil
        channelOpen = false
        onStateChange = nil
        onWireMessage = nil
        signalSender = nil
    }

    // MARK: RTCDataChannelDelegate

    func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.channelOpen = dataChannel.readyState == .open
            if self.channelOpen { self.channel = dataChannel }
            self.onStateChange?()
        }
    }

    func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
        let data = buffer.data
        DispatchQueue.main.async { [weak self] in
            self?.handleDirectMessage(data)
        }
    }

    // MARK: RTCPeerConnectionDelegate

    private func sendDescription(type: String, sdp: String) {
        let signal = SignalMessage(
            type: "signal",
            from: nil,
            to: peerID,
            sdp: SignalMessage.SDPPayload(type: type, sdp: sdp)
        )
        signalSender?(signal)
    }

    var signalSender: ((SignalMessage) -> Void)?

    private func flushPendingCandidates() {
        let candidates = pendingCandidates
        pendingCandidates.removeAll()
        candidates.forEach { addCandidate($0) }
    }

    // MARK: RTCPeerConnectionDelegate

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        // ICE is the truth about the link: failed or closed means the direct
        // path died and the relay (if the circle enabled it) carries on.
        guard newState == .failed || newState == .closed || newState == .disconnected else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.channelOpen = false
            self.onStateChange?()
        }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}

    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        let payload = SignalMessage.CandidatePayload(
            sdpMid: candidate.sdpMid,
            sdpMLineIndex: candidate.sdpMLineIndex,
            candidate: candidate.sdp
        )
        DispatchQueue.main.async { [weak self] in
            self?.signalSender?(SignalMessage(type: "signal", to: self?.peerID, candidate: payload))
        }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {
        dataChannel.delegate = self
        DispatchQueue.main.async { [weak self] in
            self?.channel = dataChannel
            self?.channelOpen = true
            self?.onStateChange?()
        }
    }
}

// MARK: - Wire message encoding helper

extension WireMessage {
    static func encode(_ message: WireMessage) -> Data? {
        try? JSONEncoder().encode(message)
    }

    static func decode(_ data: Data) -> WireMessage? {
        try? JSONDecoder().decode(WireMessage.self, from: data)
    }
}

// MARK: - Session (one circle's live connections)

/// Runs the signaling step and WebRTC peer connections for one circle, and
/// keeps the relay fallback ready when the circle enabled it.
final class CircleSession: NSObject {
    let circleID: UUID
    let selfPeerID: String
    let localPrivateKey: Curve25519.KeyAgreement.PrivateKey
    let localEphemeralBase64: String
    let relayEnabled: Bool
    var onSessionChanged: () -> Void = {}

    private(set) var signaling = SignalingClient()
    private(set) var links: [String: PeerLink] = [:]
    private(set) var relayActive = false
    private var started = false
    private var fallbackTimer: DispatchWorkItem?
    private var pongsPending = 0
    private(set) var lastPingSummary: String?
    /// Fired for every live-only app payload that arrives, with the sender's
    /// peer id. Nothing here is ever persisted.
    var onAppPayload: ((String, Data) -> Void)?

    init(circleID: UUID, relayEnabled: Bool) {
        self.circleID = circleID
        self.selfPeerID = UUID().uuidString
        let key = Curve25519.KeyAgreement.PrivateKey()
        self.localPrivateKey = key
        self.localEphemeralBase64 = key.publicKey.rawRepresentation.base64EncodedString()
        self.relayEnabled = relayEnabled
    }

    func start(endpoint: URL) {
        guard !started else { return }
        started = true
        signaling.onOpen = { [weak self] in self?.announce() }
        signaling.onClose = { [weak self] in self?.handleSignalingClosed() }
        signaling.onMessage = { [weak self] message in
            self?.handleSignal(message)
        }
        signaling.connect(to: endpoint)
        onSessionChanged()
    }

    func stop() {
        fallbackTimer?.cancel()
        signaling.disconnect()
        links.values.forEach { $0.close() }
        links.removeAll()
        relayActive = false
        started = false
    }

    private func announce() {
        signaling.send(SignalMessage(type: "join", room: circleID.uuidString, peer: selfPeerID, eph: localEphemeralBase64))
    }

    private func handleSignalingClosed() {
        relayActive = false
        onSessionChanged()
    }

    private func handleSignal(_ message: SignalMessage) {
        switch message.type {
        case "peers":
            adoptPeers(message.peers ?? [])
        case "signal":
            handlePeerSignal(message)
        case "relay":
            handleRelay(message)
        default:
            break
        }
    }

    private func adoptPeers(_ announcements: [SignalMessage.PeerAnnouncement]) {
        for entry in announcements where entry.peer != selfPeerID && links[entry.peer] == nil {
            guard let link = makeLink(for: entry.peer) else { continue }
            link.adoptEphemeralKey(entry.eph ?? "")
            links[entry.peer] = link
            // Deterministic glare avoidance: the lower peer id offers.
            if entry.peer < selfPeerID {
                link.makeOffer()
            }
        }
        scheduleRelayFallback()
        onSessionChanged()
    }

    private func handlePeerSignal(_ message: SignalMessage) {
        guard let from = message.from ?? message.to, let link = links[from] else { return }
        if let sdp = message.sdp {
            if sdp.type == "offer" {
                link.acceptOffer(sdp)
            } else {
                link.acceptAnswer(sdp)
            }
        } else if let candidate = message.candidate {
            link.addCandidate(candidate)
        }
    }

    private func handleRelay(_ message: SignalMessage) {
        guard let from = message.from,
              let sealed = message.sealed,
              let data = Data(base64Encoded: sealed),
              let link = links[from],
              let key = link.sharedKey
        else { return }
        guard let opened = RelaySealer.open(data, key: key) else { return }
        link.handleRelayMessage(opened) { [weak self] reply in
            self?.sendThroughSignaling(reply)
        }
    }

    private func sendThroughSignaling(_ message: SignalMessage) {
        var message = message
        message.room = circleID.uuidString
        message.from = selfPeerID
        signaling.send(message)
    }

    private func makeLink(for peerID: String) -> PeerLink? {
        let config = RTCConfiguration()
        config.iceServers = [RTCIceServer(urlStrings: ["stun:stun.l.google.com:19302"], username: nil, credential: nil)]
        config.sdpSemantics = .unifiedPlan
        config.continualGatheringPolicy = .gatherContinually
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = CircleConnectionFactory.makePeerConnection(config: config, constraints: constraints) else { return nil }

        return PeerLink(
            peerID: peerID,
            circleID: circleID,
            localPrivateKey: localPrivateKey,
            peerConnection: pc,
            onStateChange: { [weak self] in self?.onSessionChanged() },
            onWireMessage: { [weak self] message in
                guard let self else { return }
                if message.kind == "pong" && self.pongsPending > 0 {
                    self.pongsPending -= 1
                    self.updatePingSummary()
                } else if message.kind == "app",
                          let body = message.body,
                          let data = body.data(using: .utf8) {
                    self.onAppPayload?(peerID, data)
                }
            }
        ).withSignalSender { [weak self] signal in
            self?.sendThroughSignaling(signal)
        }
    }

    /// If nothing connected directly after a grace period and the circle
    /// enabled the fallback, switch the circle over to the sealed relay.
    private func scheduleRelayFallback() {
        fallbackTimer?.cancel()
        guard relayEnabled, !relayActive else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self,
                  self.started,
                  !self.links.values.contains(where: { $0.channelOpen })
            else { return }
            self.relayActive = true
            self.onSessionChanged()
        }
        fallbackTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    /// Delivers a payload to every reachable peer. Returns how many peers
    /// received it, and through which path the circle is currently talking.
    @discardableResult
    func broadcast(_ data: Data) -> Int {
        var reached = 0
        for link in links.values {
            let sent = link.send(WireMessage(kind: "app", body: String(data: data, encoding: .utf8))) { [weak self] signal in
                self?.sendThroughSignaling(signal)
            }
            if sent { reached += 1 }
        }
        return reached
    }

    func sendPing() {
        pongsPending = links.count
        lastPingSummary = nil
        for link in links.values {
            let sent = link.send(WireMessage(kind: "ping")) { [weak self] signal in
                self?.sendThroughSignaling(signal)
            }
            if !sent && pongsPending > 0 { pongsPending -= 1 }
        }
        if links.isEmpty { lastPingSummary = "Nobody from the circle is online." }
        updatePingSummary()
    }

    private func updatePingSummary() {
        let sent = links.count
        let answered = sent - max(0, pongsPending)
        let path = relayActive ? "relayed" : "direct"
        if sent == 0 {
            lastPingSummary = "Nobody from the circle is online."
        } else {
            lastPingSummary = "\(answered) of \(sent) peers answered (\(path))."
        }
        onSessionChanged()
    }

    var currentState: CircleLinkState {
        if !started { return .offline }
        if links.values.contains(where: { $0.channelOpen }) { return .direct }
        if relayActive { return .relayed }
        return .connecting
    }
}

extension PeerLink {
    func withSignalSender(_ sender: @escaping (SignalMessage) -> Void) -> PeerLink {
        signalSender = sender
        return self
    }
}

// MARK: - WebRTC factory

enum CircleConnectionFactory {
    static let shared: RTCPeerConnectionFactory = {
        RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }()

    static func makePeerConnection(config: RTCConfiguration, constraints: RTCMediaConstraints) -> RTCPeerConnection? {
        shared.peerConnection(with: config, constraints: constraints, delegate: nil)
    }
}

// MARK: - Engine (all circles)

/// The app-facing object: starts and stops sessions per circle and publishes
/// each circle's connection state for the UI.
final class CircleConnectionEngine: ObservableObject {
    /// One app-wide instance: the circles UI and the Quiet Quitting Playbook
    /// both use it, so a line shared from the playbook lands in the same live
    /// room the chat shows — same session, same feed, same connection state.
    static let shared = CircleConnectionEngine()

    @Published private(set) var states: [UUID: CircleLinkState] = [:]
    @Published private(set) var summaries: [UUID: String] = [:]

    private var sessions: [UUID: CircleSession] = [:]

    /// Fired when one of the circle's members closed it: the session state
    /// on this device has been destroyed and the circle is gone.
    var onCircleClosed: ((UUID) -> Void)?

    /// Starts (or restarts) the connection for a circle using its configured
    /// signaling endpoint. Returns false when the circle has no endpoint.
    @discardableResult
    func connect(circle: CircleSpace) -> Bool {
        guard let urlString = circle.signalingURL,
              let url = URL(string: urlString)
        else { return false }

        sessions[circle.id]?.stop()
        let session = CircleSession(circleID: circle.id, relayEnabled: circle.relayEnabled)
        session.onSessionChanged = { [weak self, circleID = circle.id] in
            self?.publishState(for: circleID)
        }
        session.onAppPayload = { [weak self, circleID = circle.id] peerID, data in
            self?.receiveAppPayload(from: peerID, data: data, circleID: circleID)
        }
        sessions[circle.id] = session
        session.start(endpoint: url)
        states[circle.id] = .connecting
        summaries[circle.id] = nil
        return true
    }

    func disconnect(circleID: UUID) {
        sessions[circleID]?.stop()
        sessions[circleID] = nil
        states[circleID] = .offline
        summaries[circleID] = nil
    }

    func sendPing(circleID: UUID) {
        sessions[circleID]?.sendPing()
        publishState(for: circleID)
    }

    /// Membership control: closing. Everyone connected is told the circle is
    /// closed, then every device — this one included — destroys its session
    /// state. Nothing is stored anywhere.
    func announceClose(circleID: UUID) {
        let payload = LivePayload(id: UUID(), type: "closed")
        guard let data = try? JSONEncoder().encode(payload) else {
            disconnect(circleID: circleID)
            return
        }
        sessions[circleID]?.broadcast(data)
        disconnect(circleID: circleID)
    }

    func state(for circleID: UUID) -> CircleLinkState {
        states[circleID] ?? .offline
    }

    func connectedPeerCount(for circleID: UUID) -> Int {
        guard let session = sessions[circleID] else { return 0 }
        return session.links.values.filter { $0.channelOpen }.count
    }

    private func publishState(for circleID: UUID) {
        guard let session = sessions[circleID] else { return }
        states[circleID] = session.currentState
        if let summary = session.lastPingSummary {
            summaries[circleID] = summary
        }
    }

    // MARK: - Live circle messaging (in-memory only)

    /// One live-only item in a circle's feed. It exists only in memory:
    /// nothing is written to disk, there is no archive, and when the session
    /// ends the room is empty again.
    struct CircleLiveMessage: Identifiable, Equatable {
        enum Kind: String { case text, poll, decision, pledge, census, pact }
        enum Delivery: Equatable {
            case delivered(Int)
            case undelivered
        }

        let id: UUID
        let senderPeerID: String
        let senderName: String
        let kind: Kind
        let text: String
        let options: [String]
        var votes: [String: String] = [:]
        var confirms: Set<String> = []
        var pactCheckins: [String: Date] = [:]
        var weekday: Int? = nil
        /// Marks the session's closing census, posed from the minutes sheet.
        var isClosingCensus: Bool = false
        let sentAt: Date
        var delivery: Delivery = .undelivered
    }

    /// What actually travels the wire. Display names ride along — they are
    /// temporary labels the circle already knows, not directory data.
    private struct LivePayload: Codable {
        var id: UUID
        var type: String // "text", "poll", "decision", "vote", "confirm", "pledge", "pledgeSign", "pledgeUnsign", "census", "pact", "pactCheck", "pactUncheck"
        var text: String?
        var options: [String]?
        var choice: String?
        var weekday: Int?
        var senderName: String?
        var messageID: UUID?
    }

    @Published private(set) var feeds: [UUID: [CircleLiveMessage]] = [:]

    private func append(_ message: CircleLiveMessage, to circleID: UUID) {
        feeds[circleID, default: []].append(message)
    }

    private func update(_ messageID: UUID, circleID: UUID, _ mutate: (inout CircleLiveMessage) -> Void) {
        guard feeds[circleID] != nil,
              let index = feeds[circleID]?.firstIndex(where: { $0.id == messageID })
        else { return }
        mutate(&feeds[circleID]![index])
    }

    private func deliver(_ payload: LivePayload, mine: CircleLiveMessage, circleID: UUID) {
        guard let data = try? JSONEncoder().encode(payload), let session = sessions[circleID] else {
            append(mine, to: circleID)
            return
        }
        let reached = session.broadcast(data)
        var mine = mine
        mine.delivery = reached > 0 ? .delivered(reached) : .undelivered
        append(mine, to: circleID)
    }

    /// The peer id this device is using inside the circle right now.
    func selfPeerID(for circleID: UUID) -> String? {
        sessions[circleID]?.selfPeerID
    }

    func feed(for circleID: UUID) -> [CircleLiveMessage] {
        feeds[circleID] ?? []
    }

    func sendText(_ text: String, circleID: UUID, senderName: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .text,
            text: trimmed,
            options: [],
            sentAt: Date()
        )
        deliver(
            LivePayload(id: mine.id, type: "text", text: trimmed, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    func sendPoll(question: String, options: [String], circleID: UUID, senderName: String) {
        let valid = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard valid.count >= 2 else { return }
        let mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .poll,
            text: question.trimmingCharacters(in: .whitespacesAndNewlines),
            options: valid,
            sentAt: Date()
        )
        deliver(
            LivePayload(id: mine.id, type: "poll", text: mine.text, options: valid, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    /// Raises a team decision the circle confirms together.
    func sendDecision(_ text: String, circleID: UUID, senderName: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .decision,
            text: trimmed,
            options: [],
            sentAt: Date()
        )
        deliver(
            LivePayload(id: mine.id, type: "decision", text: trimmed, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    /// Tap-to-vote on a poll. Your vote updates live for everyone connected.
    func vote(messageID: UUID, choice: String, circleID: UUID) {
        guard let me = selfPeerID(for: circleID) else { return }
        update(messageID, circleID: circleID) { $0.votes[me] = choice }
        let payload = LivePayload(id: UUID(), type: "vote", choice: choice, messageID: messageID)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        sessions[circleID]?.broadcast(data)
    }

    /// Confirms a raised decision. The card shows how many people confirmed.
    func confirmDecision(messageID: UUID, circleID: UUID) {
        guard let me = selfPeerID(for: circleID) else { return }
        update(messageID, circleID: circleID) { $0.confirms.insert(me) }
        let payload = LivePayload(id: UUID(), type: "confirm", messageID: messageID)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        sessions[circleID]?.broadcast(data)
    }

    /// Has everyone currently online confirmed this decision?
    func decisionFullyConfirmed(messageID: UUID, circleID: UUID) -> Bool {
        guard let feed = feeds[circleID],
              let message = feed.first(where: { $0.id == messageID }),
              let me = selfPeerID(for: circleID)
        else { return false }
        let online = Set(sessions[circleID]?.links.values.filter { $0.channelOpen }.map { $0.peerID } ?? [])
        return online.isSubset(of: message.confirms.union([me]))
    }

    // MARK: - Solidarity pledges (live-only, like everything else in the room)

    /// Proposes a collective refusal. The proposer's tap to raise it is their
    /// signature; everyone else signs with one tap after it arrives.
    func sendPledge(_ text: String, circleID: UUID, senderName: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .pledge,
            text: trimmed,
            options: [],
            sentAt: Date()
        )
        if let me = selfPeerID(for: circleID) {
            mine.confirms.insert(me)
        }
        deliver(
            LivePayload(id: mine.id, type: "pledge", text: trimmed, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    /// Signing and unsigning are the same tap: insert or remove this device's
    /// peer from the signature set, then broadcast the new state.
    func togglePledgeSignature(messageID: UUID, circleID: UUID) {
        guard let me = selfPeerID(for: circleID) else { return }
        var nowSigned = false
        update(messageID, circleID: circleID) { message in
            if message.confirms.contains(me) {
                message.confirms.remove(me)
                nowSigned = false
            } else {
                message.confirms.insert(me)
                nowSigned = true
            }
        }
        let payload = LivePayload(id: UUID(), type: nowSigned ? "pledgeSign" : "pledgeUnsign", messageID: messageID)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        sessions[circleID]?.broadcast(data)
    }

    /// Everyone who showed up: the peers discovered in the room, plus this device.
    func onlineCount(circleID: UUID) -> Int {
        guard let session = sessions[circleID] else { return 0 }
        return session.links.count + 1
    }

    func pledgeOnlineCount(circleID: UUID) -> Int {
        onlineCount(circleID: circleID)
    }

    /// A majority of the members who showed up have signed. That is what
    /// unlocks attaching the badge to commitments on the board.
    func pledgeHasMajority(messageID: UUID, circleID: UUID) -> Bool {
        guard let message = feeds[circleID]?.first(where: { $0.id == messageID }),
              message.kind == .pledge
        else { return false }
        let online = pledgeOnlineCount(circleID: circleID)
        guard online > 0 else { return false }
        return message.confirms.count * 2 > online
    }

    // MARK: - Solidarity census (live-only, aggregate only)

    /// The two answers a census collects: one tap each, no free text.
    enum CensusOptions {
        static let all = ["Yes", "No"]
    }

    /// The closing census: the one question a leaving circle asks its room,
    /// with three one-tap answers.
    enum ClosingCensus {
        static let question = "Same time next week?"
        static let options = ["Yes", "Later", "Never"]
    }

    /// Starts a one-question census. Answers travel the same live connection
    /// as votes; the card shows aggregate counts only — no individual
    /// attribution of any kind, nothing persisted beyond the session.
    func sendCensus(question: String, circleID: UUID, senderName: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .census,
            text: trimmed,
            options: CensusOptions.all,
            sentAt: Date()
        )
        deliver(
            LivePayload(id: mine.id, type: "census", text: trimmed, options: CensusOptions.all, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    /// Poses the closing census from the Session Minutes sheet as a member
    /// leaves a live circle. Rides the same live connection as everything
    /// else in the room; only aggregate counts are ever shown.
    func sendClosingCensus(circleID: UUID, senderName: String) {
        let mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .census,
            text: ClosingCensus.question,
            options: ClosingCensus.options,
            isClosingCensus: true,
            sentAt: Date()
        )
        deliver(
            LivePayload(id: mine.id, type: "closingCensus", text: ClosingCensus.question, options: ClosingCensus.options, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    /// The session's closing census, if one was posed — the minutes sheet
    /// reads this live while it is open.
    func closingCensus(circleID: UUID) -> CircleLiveMessage? {
        (feeds[circleID] ?? []).last(where: { $0.isClosingCensus })
    }

    // MARK: - Shared refusals with a clock (live-only, aggregate only)

    /// Schedules a recurring shared refusal — 'No meetings Wednesday.' The
    /// pact rides the same live connection as everything else in the room;
    /// nothing about it is persisted beyond the session.
    func sendPact(_ text: String, weekday: Int, circleID: UUID, senderName: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let mine = CircleLiveMessage(
            id: UUID(),
            senderPeerID: selfPeerID(for: circleID) ?? "self",
            senderName: senderName,
            kind: .pact,
            text: trimmed,
            options: [],
            weekday: weekday,
            sentAt: Date()
        )
        deliver(
            LivePayload(id: mine.id, type: "pact", text: trimmed, weekday: weekday, senderName: senderName),
            mine: mine,
            circleID: circleID
        )
    }

    /// The one-tap "I'm holding it today" check-in. Tapping again un-holds.
    /// Only aggregate counts are ever shown — no names, no attribution.
    func togglePactCheckin(messageID: UUID, circleID: UUID) {
        guard let me = selfPeerID(for: circleID) else { return }
        var nowHolding = false
        update(messageID, circleID: circleID) { message in
            if let held = message.pactCheckins[me], Calendar.current.isDateInToday(held) {
                message.pactCheckins.removeValue(forKey: me)
                nowHolding = false
            } else {
                message.pactCheckins[me] = Date()
                nowHolding = true
            }
        }
        let payload = LivePayload(id: UUID(), type: nowHolding ? "pactCheck" : "pactUncheck", messageID: messageID)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        sessions[circleID]?.broadcast(data)
        // The private no ledger: a pact you held is a no you marked. Recorded
        // on this device only — the circle never sees your notebook.
        if nowHolding, let pactText = feeds[circleID]?.first(where: { $0.id == messageID })?.text {
            NoLedgerStore.shared.recordLoggingOffCheckin(pactText: pactText)
        }
    }

    /// The next occurrence of the pact's weekday, from the given moment.
    /// Calendar arithmetic only — it stays on whatever device is looking.
    func nextPactOccurrence(weekday: Int, now: Date = Date()) -> Date? {
        var components = DateComponents()
        components.weekday = weekday
        return Calendar.current.nextDate(after: now, matching: components, matchingPolicy: .nextTime)
    }

    /// Watches a pact: when its day has fully passed with nobody holding the
    /// line, the pact is marked once — the circle then says so, exactly once.
    @Published private(set) var pactsHeldInSpirit: Set<UUID> = []

    func observePact(messageID: UUID, weekday: Int, createdAt: Date, checkins: [String: Date]) {
        guard !pactsHeldInSpirit.contains(messageID) else { return }
        guard let day = nextPactOccurrence(weekday: weekday, now: createdAt),
              let nextDay = nextPactOccurrence(weekday: weekday, now: day)
        else { return }
        guard Date() >= nextDay else { return }
        let held = checkins.values.contains { $0 >= day && $0 < nextDay }
        if !held {
            pactsHeldInSpirit.insert(messageID)
        }
    }

    func pactHeldInSpirit(messageID: UUID) -> Bool {
        pactsHeldInSpirit.contains(messageID)
    }

    /// True when a pact's day has hands on it and quorum reached — check-ins
    /// from more than half of those online (everyone, or a majority of whoever
    /// showed up). That is what unlocks attaching the 'Held the line' note to
    /// commitments on the board.
    func pactQuorumReached(messageID: UUID, circleID: UUID) -> Bool {
        guard let message = feeds[circleID]?.first(where: { $0.id == messageID }),
              message.kind == .pact
        else { return false }
        let todays = message.pactCheckins.values.filter { Calendar.current.isDateInToday($0) }.count
        guard todays > 0 else { return false }
        let online = onlineCount(circleID: circleID)
        guard online > 0 else { return false }
        return todays * 2 > online
    }

    // MARK: - Solidarity index (collective action only, never individuals)

    /// Collective actions noted during a circle's session that aren't in the feed:
    /// commitments declined under a majority-signed pledge badge. Counted per
    /// circle, cleared when the circle closes — no names, no attribution.
    @Published private(set) var sessionBadgeDeclines: [UUID: Int] = [:]

    /// Called when a majority-signed pledge lands on a commitment. A stiffened no
    /// is collective action; the index counts it, the way it counts everything.
    func notePledgeBadgeAttached(circleID: UUID) {
        sessionBadgeDeclines[circleID, default: 0] += 1
    }

    /// The circle's collective actions this session: pledge signatures, census
    /// answers, and decisions confirmed together — plus badge declines. It counts
    /// actions, never people: no names, no attribution, no leaderboard.
    func solidarityActions(circleID: UUID) -> Int {
        var actions = 0
        for message in feeds[circleID] ?? [] {
            switch message.kind {
            case .pledge: actions += message.confirms.count
            case .census: actions += message.votes.count
            case .decision: actions += message.confirms.count
            case .pact: actions += message.pactCheckins.count
            case .text, .poll: break
            }
        }
        return actions + (sessionBadgeDeclines[circleID] ?? 0)
    }

    /// The fake-metrics feed: collective actions across every circle's live
    /// session this device has seen. "Management has no metric for this."
    func totalSolidarityActions() -> Int {
        feeds.keys.reduce(0) { $0 + solidarityActions(circleID: $1) }
    }

    private func receiveAppPayload(from peerID: String, data: Data, circleID: UUID) {
        guard let payload = try? JSONDecoder().decode(LivePayload.self, from: data) else { return }
        switch payload.type {
        case "text", "poll", "decision":
            let kind: CircleLiveMessage.Kind = payload.type == "poll" ? .poll : (payload.type == "decision" ? .decision : .text)
            append(
                CircleLiveMessage(
                    id: payload.id,
                    senderPeerID: peerID,
                    senderName: payload.senderName ?? "Someone",
                    kind: kind,
                    text: payload.text ?? "",
                    options: payload.options ?? [],
                    sentAt: Date()
                ),
                to: circleID
            )
        case "vote":
            guard let id = payload.messageID, let choice = payload.choice else { return }
            update(id, circleID: circleID) { $0.votes[peerID] = choice }
        case "confirm":
            guard let id = payload.messageID else { return }
            update(id, circleID: circleID) { $0.confirms.insert(peerID) }
        case "pledge":
            append(
                CircleLiveMessage(
                    id: payload.id,
                    senderPeerID: peerID,
                    senderName: payload.senderName ?? "Someone",
                    kind: .pledge,
                    text: payload.text ?? "",
                    options: [],
                    sentAt: Date()
                ),
                to: circleID
            )
        case "pledgeSign":
            guard let id = payload.messageID else { return }
            update(id, circleID: circleID) { $0.confirms.insert(peerID) }
        case "pledgeUnsign":
            guard let id = payload.messageID else { return }
            update(id, circleID: circleID) { $0.confirms.remove(peerID) }
        case "census":
            append(
                CircleLiveMessage(
                    id: payload.id,
                    senderPeerID: peerID,
                    senderName: payload.senderName ?? "Someone",
                    kind: .census,
                    text: payload.text ?? "",
                    options: payload.options ?? CensusOptions.all,
                    sentAt: Date()
                ),
                to: circleID
            )
        case "pact":
            append(
                CircleLiveMessage(
                    id: payload.id,
                    senderPeerID: peerID,
                    senderName: payload.senderName ?? "Someone",
                    kind: .pact,
                    text: payload.text ?? "",
                    options: [],
                    weekday: payload.weekday,
                    sentAt: Date()
                ),
                to: circleID
            )
        case "closingCensus":
            append(
                CircleLiveMessage(
                    id: payload.id,
                    senderPeerID: peerID,
                    senderName: payload.senderName ?? "Someone",
                    kind: .census,
                    text: payload.text ?? ClosingCensus.question,
                    options: payload.options ?? ClosingCensus.options,
                    isClosingCensus: true,
                    sentAt: Date()
                ),
                to: circleID
            )
        case "pactCheck":
            guard let id = payload.messageID else { return }
            update(id, circleID: circleID) { $0.pactCheckins[peerID] = Date() }
        case "pactUncheck":
            guard let id = payload.messageID else { return }
            update(id, circleID: circleID) { $0.pactCheckins.removeValue(forKey: peerID) }
        case "closed":
            // A member closed the circle. Session state dies here too.
            handleCircleClosed(circleID)
        default:
            break
        }
    }

    private func handleCircleClosed(_ circleID: UUID) {
        feeds[circleID] = nil
        // A closed circle's session is gone everywhere — the index resets with it.
        sessionBadgeDeclines[circleID] = nil
        disconnect(circleID: circleID)
        onCircleClosed?(circleID)
    }
}