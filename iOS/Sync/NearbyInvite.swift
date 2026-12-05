import Foundation
import MultipeerConnectivity
import Observation

/// Hand the household invite to an iPhone right next to you, no texting or scanning.
/// Uses Apple's nearby device connection (the same kind AirDrop uses), encrypted end to end.
/// The invite is only sent after the person sharing taps Allow.
@MainActor
@Observable
final class NearbyInvite: NSObject {
    static let shared = NearbyInvite()

    enum Mode { case idle, sharing, looking }

    private(set) var mode: Mode = .idle
    /// iPhones nearby that are sharing an invite (seen by the person joining).
    private(set) var found: [MCPeerID] = []
    /// Someone nearby wants to join; waiting for Allow or Not now.
    private(set) var asking: MCPeerID?
    private(set) var status: String?
    /// A nearby iPhone that's sharing, offered as a "Join Martin?" popup the moment it's found.
    var offer: MCPeerID?
    /// Set when joining worked ("You're in!" popup): the name of the person who shared.
    var joinedFrom: String?
    @ObservationIgnored private var declined: Set<MCPeerID> = []
    @ObservationIgnored private var askedPeer: MCPeerID?

    private static let service = "lokiwalks"
    @ObservationIgnored private var me = MCPeerID(displayName: "LOKI")
    @ObservationIgnored private var session: MCSession?
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?
    @ObservationIgnored private var invite: URL?
    @ObservationIgnored private var answer: ((Bool, MCSession?) -> Void)?

    private func freshSession(name: String) -> MCSession {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        me = MCPeerID(displayName: trimmed.isEmpty ? "Someone with LOKI" : String(trimmed.prefix(40)))
        let session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
        return session
    }

    /// The person who already shares: wait for a nearby iPhone to ask.
    func startSharing(_ invite: URL, name: String) {
        stop()
        self.invite = invite
        _ = freshSession(name: name)
        let advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: Self.service)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        mode = .sharing
        status = "Ready. On their iPhone: LOKI, Settings, Household, Join a phone nearby."
    }

    /// The person joining: look for a nearby iPhone that's sharing.
    func startLooking(name: String) {
        stop()
        let session = freshSession(name: name)
        let browser = MCNearbyServiceBrowser(peer: session.myPeerID, serviceType: Self.service)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
        mode = .looking
        status = "Looking for a nearby iPhone that's sharing…"
    }

    func ask(_ peer: MCPeerID) {
        guard let session, let browser else { return }
        askedPeer = peer
        if offer == peer { offer = nil }
        browser.invitePeer(peer, to: session, withContext: nil, timeout: 45)
        status = "Asked \(peer.displayName). They need to tap Allow."
    }

    func respond(allow: Bool) {
        answer?(allow, allow ? session : nil)
        answer = nil
        if let asking { status = allow ? "Sending the invite to \(asking.displayName)…" : "Not shared." }
        asking = nil
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        invite = nil
        answer = nil
        asking = nil
        found = []
        offer = nil
        declined = []
        askedPeer = nil
        mode = .idle
        status = nil
    }

    /// "Not now" on the Join popup: don't offer that iPhone again while looking.
    func decline(_ peer: MCPeerID) {
        declined.insert(peer)
        if offer == peer { offer = nil }
    }

    fileprivate func connected(_ peer: MCPeerID) {
        guard mode == .sharing, let invite, let session else { return }
        do {
            try session.send(Data(invite.absoluteString.utf8), toPeers: [peer], with: .reliable)
            status = "Sent to \(peer.displayName). They're joining now."
        } catch {
            status = "Couldn't send it. Try again, or use the QR code."
        }
    }

    fileprivate func received(_ data: Data) {
        guard mode == .looking, let text = String(data: data, encoding: .utf8), let url = URL(string: text) else { return }
        status = "Got the invite. Joining…"
        Task {
            let ok = await InviteRouter.open(url)
            if ok { joinedFrom = askedPeer?.displayName ?? "them" }
            let problem = url.host == "pass" ? PassSync.shared.problem : HouseholdSync.shared.problem
            status = ok ? (url.host == "pass" ? "Got it! The dog will show up in a moment." : "You're in! Their dogs will show up in a moment.") : (problem ?? "That didn't work. Try the QR code.")
            browser?.stopBrowsingForPeers()
            session?.disconnect()
            mode = .idle
        }
    }
}

extension NearbyInvite: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in
            // Only one at a time, and never without the owner's say-so.
            guard self.mode == .sharing, self.asking == nil else { invitationHandler(false, nil); return }
            self.answer = invitationHandler
            self.asking = peerID
        }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in self.status = "Couldn't start. Check that Local Network is allowed for LOKI in iPhone Settings." }
    }
}

extension NearbyInvite: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in
            if !self.found.contains(peerID) { self.found.append(peerID) }
            // Pop up "Join Martin?" right away, instead of a button that's easy to miss.
            if self.offer == nil, self.askedPeer == nil, !self.declined.contains(peerID) { self.offer = peerID }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in
            self.found.removeAll { $0 == peerID }
            if self.offer == peerID { self.offer = nil }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in self.status = "Couldn't look. Check that Local Network is allowed for LOKI in iPhone Settings." }
    }
}

extension NearbyInvite: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        guard state == .connected else { return }
        Task { @MainActor in self.connected(peerID) }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.received(data) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
