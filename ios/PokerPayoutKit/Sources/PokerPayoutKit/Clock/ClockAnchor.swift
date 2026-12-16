// Ports core/time/TimeSource.kt (TimeSource, ClockAnchor). Android's boot count becomes a boot id: iOS
// has no boot counter, so `SystemTimeSource` uses the kernel's boot time (see `restarted`).
import Foundation

/// The clocks the tournament timer reads. A protocol so tests can drive time (and act out sleep, a killed
/// app and a reboot) without real waiting.
public protocol TimeSource: Sendable {
    /// Monotonic milliseconds since boot, including sleep.
    func elapsedRealtimeMillis() -> Int64
    /// Wall-clock milliseconds. Only used to bridge a reboot, which resets `elapsedRealtimeMillis`.
    func wallClockMillis() -> Int64
    /// Identifies the current boot, so a saved `elapsedRealtimeMillis` is only trusted on the same boot;
    /// -1 if unknown.
    func bootCount() -> Int
    /// Whether the phone has not restarted since an anchor with these readings was taken.
    func sameBoot(asBoot bootCount: Int, realtimeMillis: Int64) -> Bool
}

public extension TimeSource {
    func sameBoot(asBoot saved: Int, realtimeMillis: Int64) -> Bool {
        let bootNow = bootCount()
        return saved >= 0 && bootNow >= 0 ? saved == bootNow : elapsedRealtimeMillis() >= realtimeMillis
    }
}

/// The phone's own clocks: on Apple systems `CLOCK_MONOTONIC` keeps counting through sleep, like Android's
/// `SystemClock.elapsedRealtime`.
public struct SystemTimeSource: TimeSource {
    public init() {}

    public func elapsedRealtimeMillis() -> Int64 {
        #if canImport(Darwin)
        Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1_000_000)
        #else
        0
        #endif
    }

    public func wallClockMillis() -> Int64 {
        Int64((Date().timeIntervalSince1970 * 1_000).rounded(.down))
    }

    public func bootCount() -> Int {
        #if canImport(Darwin)
        var bootTime = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &bootTime, &size, nil, 0) == 0 else { return -1 }
        return Int(bootTime.tv_sec)
        #else
        return -1
        #endif
    }

    /// iOS moves the boot time along when the phone's time is changed, by hand or from the network, so a
    /// different boot time alone is no restart.
    public func sameBoot(asBoot saved: Int, realtimeMillis: Int64) -> Bool {
        let bootNow = bootCount()
        guard saved >= 0, bootNow >= 0 else { return elapsedRealtimeMillis() >= realtimeMillis }
        return !Self.restarted(bootTime: saved, uptimeMillis: realtimeMillis, bootTimeNow: bootNow)
    }

    /// A restart comes after the anchor, so it moves the boot time (in seconds) on by at least the phone's
    /// uptime at the anchor; anything less is a changed clock. 2 s covers the rounding.
    static func restarted(bootTime: Int, uptimeMillis: Int64, bootTimeNow: Int) -> Bool {
        Int64(bootTimeNow - bootTime) >= max(uptimeMillis / 1_000 - 2, 1)
    }
}

/// Where the tournament clock stood at one instant: `elapsedMillis` of play (pauses left out) and, while
/// `running`, the readings of every clock at that instant. Play time at any later moment comes from the
/// monotonic clock, so it can't drift, stall in sleep, or be lost with the app.
public struct ClockAnchor: Equatable, Codable, Sendable {
    public var elapsedMillis: Int64
    public var running: Bool
    public var realtimeMillis: Int64
    public var wallMillis: Int64
    public var bootCount: Int

    public init(elapsedMillis: Int64 = 0, running: Bool = false, realtimeMillis: Int64 = 0, wallMillis: Int64 = 0, bootCount: Int = -1) {
        self.elapsedMillis = elapsedMillis
        self.running = running
        self.realtimeMillis = realtimeMillis
        self.wallMillis = wallMillis
        self.bootCount = bootCount
    }

    /// Play time at the current moment of `time`.
    public func elapsedAt(_ time: TimeSource) -> Int64 {
        running ? elapsedMillis + sinceAnchor(time) : elapsedMillis
    }

    private func sinceAnchor(_ time: TimeSource) -> Int64 {
        let now = time.elapsedRealtimeMillis()
        let sameBoot = time.sameBoot(asBoot: bootCount, realtimeMillis: realtimeMillis)
        if sameBoot && now >= realtimeMillis { return now - realtimeMillis }
        // Rebooted since the anchor: the monotonic clock restarted, so fall back to wall time.
        return max(0, time.wallClockMillis() - wallMillis)
    }

    public static func stopped(_ elapsedMillis: Int64) -> ClockAnchor {
        ClockAnchor(elapsedMillis: max(0, elapsedMillis))
    }

    public static func runningFrom(_ elapsedMillis: Int64, _ time: TimeSource) -> ClockAnchor {
        ClockAnchor(
            elapsedMillis: max(0, elapsedMillis), running: true,
            realtimeMillis: time.elapsedRealtimeMillis(), wallMillis: time.wallClockMillis(), bootCount: time.bootCount()
        )
    }
}
