import CoreHaptics
import Foundation

/// Thin wrapper over Core Haptics: one-shot taps plus continuous layers that are steered every frame.
/// Haptics only play on a real iPhone, not in the simulator.
final class HapticsEngine {
    struct Tap {
        let time: TimeInterval
        let intensity: Double
        let sharpness: Double
    }

    private var engine: CHHapticEngine?
    /// Continuous layers, each with its own player so they can overlap.
    enum Layer: CaseIterable { case weight, texture }
    private var players: [Layer: CHHapticAdvancedPatternPlayer] = [:]
    private var running: Set<Layer> = []
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    func start() {
        guard supported else { return }
        if engine == nil {
            do {
                let newEngine = try CHHapticEngine()
                newEngine.isAutoShutdownEnabled = false
                newEngine.resetHandler = { [weak self] in
                    DispatchQueue.main.async { self?.restart() }
                }
                engine = newEngine
            } catch {
                engine = nil
                return
            }
        }
        do {
            try engine?.start()
            buildContinuousPlayers()
        } catch {
            engine = nil
        }
    }

    func stop() {
        running = []
        players = [:]
        engine?.stop(completionHandler: nil)
    }

    private func restart() {
        running = []
        players = [:]
        start()
    }

    // MARK: One-shot taps

    func tap(_ intensity: Double, sharpness: Double) {
        play([Tap(time: 0, intensity: intensity, sharpness: sharpness)])
    }

    func play(_ taps: [Tap]) {
        guard let engine else { return }
        let events = taps
            .filter { $0.intensity > 0.02 }
            .map { tap in
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(min(1, tap.intensity))),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(min(1, max(0, tap.sharpness))))
                    ],
                    relativeTime: tap.time
                )
            }
        guard !events.isEmpty else { return }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Dropping a single tap is fine.
        }
    }

    // MARK: Continuous layers

    private func buildContinuousPlayers() {
        running = []
        players = [:]
        guard let engine else { return }
        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
            ],
            relativeTime: 0,
            duration: 30
        )
        for layer in Layer.allCases {
            guard let pattern = try? CHHapticPattern(events: [event], parameters: []),
                  let player = try? engine.makeAdvancedPlayer(with: pattern) else { continue }
            player.loopEnabled = true
            players[layer] = player
        }
    }

    /// Steer one continuous layer. Call every frame; an intensity near zero stops it.
    func setContinuous(_ layer: Layer, intensity: Double, sharpness: Double) {
        guard let player = players[layer] else { return }
        if intensity < 0.02 {
            if running.contains(layer) {
                try? player.stop(atTime: CHHapticTimeImmediate)
                running.remove(layer)
            }
            return
        }
        if !running.contains(layer) {
            do {
                try player.start(atTime: CHHapticTimeImmediate)
                running.insert(layer)
            } catch {
                return
            }
        }
        let parameters = [
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl,
                                     value: Float(min(1, intensity)),
                                     relativeTime: 0),
            // The event's own sharpness is 0.5; this control adds to it.
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl,
                                     value: Float(min(1, max(0, sharpness)) - 0.5),
                                     relativeTime: 0)
        ]
        try? player.sendParameters(parameters, atTime: CHHapticTimeImmediate)
    }
}
