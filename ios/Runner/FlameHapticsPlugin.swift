import CoreHaptics
import Flutter
import UIKit

/// Plays the Core Haptics pattern synchronized to `flame.lottie` (700ms) on
/// the `ziggle/haptics` channel.
///
/// Methods:
/// - `prepareFlame`: warms up the `CHHapticEngine` and caches patterns.
/// - `playFlame`: cancels any active flame players and plays the ignition
///   pattern. Returns `true` if handled, or `false` so Dart falls back to
///   `HapticFeedback.mediumImpact()`.
/// - `stopFlame`: immediately cancels any playing flame pattern.
final class FlameHapticsPlugin: NSObject {
  private var engine: CHHapticEngine?
  private var isEngineStarted = false
  private var activePlayers: [CHHapticPatternPlayer] = []
  private var cachedPatterns: [CHHapticPattern]?
  private var engineGeneration: UInt64 = 0

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "ziggle/haptics",
      binaryMessenger: registrar.messenger()
    )
    let instance = FlameHapticsPlugin()
    channel.setMethodCallHandler(instance.handle)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "prepareFlame":
      prepareFlame()
      result(nil)
    case "playFlame":
      result(playFlame())
    case "stopFlame":
      stopFlame()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private var supportsHaptics: Bool {
    CHHapticEngine.capabilitiesForHardware().supportsHaptics
  }

  private func prepareFlame() {
    guard supportsHaptics else { return }
    do {
      _ = try ensureEngineStarted()
      _ = try ensurePatterns()
    } catch {
      isEngineStarted = false
    }
  }

  private func playFlame() -> Bool {
    guard supportsHaptics else { return false }
    stopFlame()
    do {
      let patterns = try ensurePatterns()
      do {
        try startPlayers(for: patterns)
        return true
      } catch {
        // Auto-shutdown or media-server reset may have stopped the engine
        // before its async callback reached the main queue; restart once.
        isEngineStarted = false
        try startPlayers(for: patterns)
        return true
      }
    } catch {
      isEngineStarted = false
      stopFlame()
      return false
    }
  }

  private func stopFlame() {
    for player in activePlayers {
      try? player.cancel()
    }
    activePlayers.removeAll()
  }

  private func startPlayers(for patterns: [CHHapticPattern]) throws {
    let engine = try ensureEngineStarted()
    var players: [CHHapticPatternPlayer] = []
    players.reserveCapacity(patterns.count)
    for pattern in patterns {
      players.append(try engine.makePlayer(with: pattern))
    }
    var started: [CHHapticPatternPlayer] = []
    started.reserveCapacity(players.count)
    do {
      for player in players {
        try player.start(atTime: CHHapticTimeImmediate)
        started.append(player)
      }
    } catch {
      for player in started {
        try? player.cancel()
      }
      throw error
    }
    activePlayers = started
  }

  private func ensureEngineStarted() throws -> CHHapticEngine {
    let engine: CHHapticEngine
    if let existing = self.engine {
      engine = existing
    } else {
      let created = try CHHapticEngine()
      created.playsHapticsOnly = true
      created.isAutoShutdownEnabled = true
      engineGeneration &+= 1
      let generation = engineGeneration
      created.stoppedHandler = { [weak self] _ in
        DispatchQueue.main.async {
          guard let self, self.engineGeneration == generation else { return }
          self.isEngineStarted = false
          self.activePlayers.removeAll()
        }
      }
      created.resetHandler = { [weak self] in
        DispatchQueue.main.async {
          guard let self, self.engineGeneration == generation else { return }
          self.isEngineStarted = false
          self.activePlayers.removeAll()
        }
      }
      self.engine = created
      engine = created
    }

    if !isEngineStarted {
      try engine.start()
      isEngineStarted = true
    }
    return engine
  }

  private func ensurePatterns() throws -> [CHHapticPattern] {
    if let cached = cachedPatterns {
      return cached
    }

    // Keep transients and the curved continuous rise in separate patterns so
    // the continuous intensity curve (ending at 0.0) never attenuates the
    // peak and spark transients.
    let transientEvents = [
      // 0ms: initial press feel
      CHHapticEvent(
        eventType: .hapticTransient,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
        ],
        relativeTime: 0.0
      ),
      // 283ms: ignition peak
      CHHapticEvent(
        eventType: .hapticTransient,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.55),
        ],
        relativeTime: 0.283
      ),
      // 342ms: first spark
      CHHapticEvent(
        eventType: .hapticTransient,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.9),
        ],
        relativeTime: 0.342
      ),
      // 433ms: second spark
      CHHapticEvent(
        eventType: .hapticTransient,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.28),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: 1.0),
        ],
        relativeTime: 0.433
      ),
    ]
    let transientPattern = try CHHapticPattern(
      events: transientEvents,
      parameters: []
    )

    // 90~283ms rise (intensity 0.15 -> 0.6, sharpness 0.2 -> 0.5),
    // 283~420ms decay (intensity 0.6 -> 0.0).
    let riseEvent = CHHapticEvent(
      eventType: .hapticContinuous,
      parameters: [
        CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.0),
      ],
      relativeTime: 0.090,
      duration: 0.330
    )
    let intensityCurve = CHHapticParameterCurve(
      parameterID: .hapticIntensityControl,
      controlPoints: [
        CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.15),
        CHHapticParameterCurve.ControlPoint(relativeTime: 0.193, value: 0.6),
        CHHapticParameterCurve.ControlPoint(relativeTime: 0.330, value: 0.0),
      ],
      relativeTime: 0.090
    )
    let sharpnessCurve = CHHapticParameterCurve(
      parameterID: .hapticSharpnessControl,
      controlPoints: [
        CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.2),
        CHHapticParameterCurve.ControlPoint(relativeTime: 0.193, value: 0.5),
        CHHapticParameterCurve.ControlPoint(relativeTime: 0.330, value: 0.5),
      ],
      relativeTime: 0.090
    )
    let continuousPattern = try CHHapticPattern(
      events: [riseEvent],
      parameterCurves: [intensityCurve, sharpnessCurve]
    )

    let patterns = [transientPattern, continuousPattern]
    cachedPatterns = patterns
    return patterns
  }
}
