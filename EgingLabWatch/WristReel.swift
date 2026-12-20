import CoreMotion
import Observation
import WatchConnectivity
import WatchKit

/// The hand on the reel: feels the wrist go round and tells the phone, where the line is.
@Observable
final class WristReel: NSObject {
    private(set) var turns = 0.0
    private(set) var isNearPhone = true

    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var crank = WristCrank()
    @ObservationIgnored private var lastSample: TimeInterval?
    @ObservationIgnored private let session = Int.random(in: 1...Int(Int32.max))
    @ObservationIgnored private var sent = 0.0
    @ObservationIgnored private var sentAt: TimeInterval = 0
    /// Keeps the watch awake while the wrist goes round: the screen goes dark as soon as it turns away.
    @ObservationIgnored private var awake: WKExtendedRuntimeSession?

    func start() {
        if WCSession.default.activationState != .activated {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        if awake == nil || awake?.state == .invalid {
            awake = WKExtendedRuntimeSession()
            awake?.start()
        }
        #if DEBUG
        // `-wind 2` turns the handle twice a second, for a simulator, which has no wrist.
        let rate = UserDefaults.standard.double(forKey: "wind")
        if rate > 0 {
            Timer.scheduledTimer(withTimeInterval: 1.0 / 15, repeats: true) { [weak self] _ in self?.wind(rate / 15, at: Date.now.timeIntervalSince1970) }
        }
        #endif
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        lastSample = nil
        motion.deviceMotionUpdateInterval = 1.0 / 50
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] data, _ in
            if let data { self?.feel(data) }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        awake?.invalidate()
        awake = nil
    }

    private func feel(_ data: CMDeviceMotion) {
        defer { lastSample = data.timestamp }
        guard let lastSample else { return }
        // Turned from the watch's own directions into the world's, which stay put as the wrist rolls.
        let a = data.userAcceleration, m = data.attitude.rotationMatrix
        let world = SIMD3(a.x * m.m11 + a.y * m.m21 + a.z * m.m31,
                          a.x * m.m12 + a.y * m.m22 + a.z * m.m32,
                          a.x * m.m13 + a.y * m.m23 + a.z * m.m33)
        wind(crank.feel(world, dt: min(0.1, data.timestamp - lastSample)), at: data.timestamp)
    }

    private func wind(_ wound: Double, at time: TimeInterval) {
        if wound > 0 { turns += wound }
        // Fifteen messages a second are as many as the radio keeps up with, and the phone smooths between them.
        guard turns > sent, time - sentAt > 0.06, WCSession.default.isReachable else { return }
        sent = turns
        sentAt = time
        WCSession.default.sendMessage(WristTurns(session: session, total: turns).message, replyHandler: nil)
    }
}

extension WristReel: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        sessionReachabilityDidChange(session)
        // Where the handle stands, so that the first turn already counts.
        if state == .activated { session.sendMessage(WristTurns(session: self.session, total: 0).message, replyHandler: nil) }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        var near = session.isReachable
        #if DEBUG
        if UserDefaults.standard.double(forKey: "wind") > 0 { near = true }     // a screenshot, with no phone beside it
        #endif
        DispatchQueue.main.async { [near] in self.isNearPhone = near }
    }
}
