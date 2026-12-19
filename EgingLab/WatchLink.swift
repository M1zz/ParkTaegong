import Foundation
import Observation
import WatchConnectivity

/// Winding that comes from a wrist wearing a watch: the phone is the rod in one hand, the watch is on the hand at the reel.
@Observable
final class WatchLink: NSObject {
    /// Whether there is a watch to wind with at all. Without one nothing is said about it.
    private(set) var hasWatch = false
    @ObservationIgnored var onTurns: ((Double) -> Void)?
    @ObservationIgnored private var last: WristTurns?

    func start() {
        guard WCSession.isSupported(), WCSession.default.activationState != .activated else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func look(at session: WCSession) {
        let paired = session.activationState == .activated && session.isPaired
        DispatchQueue.main.async { self.hasWatch = paired }
    }
}

extension WatchLink: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { look(at: session) }
    func sessionWatchStateDidChange(_ session: WCSession) { look(at: session) }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    // The wearer put on another watch.
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let now = WristTurns(message) else { return }
        DispatchQueue.main.async {
            // Messages may overtake one another; an old one says nothing new.
            if let last = self.last, last.session == now.session, now.total <= last.total { return }
            let turns = now.since(self.last)
            self.last = now
            if turns > 0 { self.onTurns?(turns) }
        }
    }
}
