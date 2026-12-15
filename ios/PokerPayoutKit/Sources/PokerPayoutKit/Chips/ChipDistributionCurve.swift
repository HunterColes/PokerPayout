// Ports the curves of core/utils/ChipDistributionCurve.kt; the optimizer that plans stacks with them is
// ChipDistributionOptimizer.swift, and its results' types are there too.
import Foundation

/// The shapes a stack's chip counts can follow: x is the chip's place from smallest (0) to largest (1),
/// the value is its relative count (0 fewest, 1 most). `id` is saved; `displayName` is the old
/// calculator's saved name. Never rename either.
public enum ChipDistributionCurve: String, CaseIterable, Sendable {
    case linearSteep = "linear_steep"
    case linearModerate = "linear_moderate"
    case bellCurve = "bell"
    case positiveLinear = "positive_linear"
    case exponentialDecay = "exponential"

    public var id: String { rawValue }

    public func value(at x: Double) -> Double {
        switch self {
        case .linearSteep: -x + 1.0
        case .linearModerate: -0.5 * x + 1.0
        case .bellCurve: exp(-(pow(x - 0.5, 2) / (2 * pow(0.2, 2))))
        case .positiveLinear: x
        case .exponentialDecay: exp(-3.0 * x)
        }
    }

    public var displayName: String {
        switch self {
        case .linearSteep: "Linear Steep"
        case .linearModerate: "Linear Moderate"
        case .bellCurve: "Bell Curve (Balanced)"
        case .positiveLinear: "Linear (More Large Chips)"
        case .exponentialDecay: "Exponential (Cash Game)"
        }
    }

    /// The curve the chip calculator saved as `name` (`displayName`), or nil.
    public static func byName(_ name: String) -> ChipDistributionCurve? { allCases.first { $0.displayName == name } }

    /// The curve saved as `id`, or nil for an unknown id.
    public static func fromId(_ id: String) -> ChipDistributionCurve? { ChipDistributionCurve(rawValue: id) }
}
