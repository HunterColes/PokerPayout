// Ports core/constants/TournamentConstants.kt (payout weights) and TournamentDefaults.kt (money).

/// The money a new game starts with, in cents.
public enum TournamentDefaults {
    public static let buyInCents: Int64 = 2_000
    public static let foodPerPlayerCents: Int64 = 500
    public static let bountyPerPlayerCents: Int64 = 0
    public static let rebuyPerPlayerCents: Int64 = 0
    public static let addOnPerPlayerCents: Int64 = 0
    public static let playerCount = 5
    public static let gameDurationHours = 3
    public static let roundLengthMinutes = 20
    public static let smallestChip = 50
    public static let startingChips = 5_000
    /// TimerPreferences' defaults on Android.
    public static let durationMinutes = gameDurationHours * 60
    public static let breakEveryLevels = 0
    public static let breakLengthMinutes = 10
}

public enum TournamentConstants {
    /// The Standard payout weights, cut to the places paid.
    public static let defaultPayoutWeights = [35, 20, 15, 10, 8, 6, 3, 2, 1]
}
