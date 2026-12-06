/// What a tap on the card's refresh button does. The button stays tappable during a background refresh:
/// it can keep turning for the feel of it, but it never queues a second refresh.
enum RefreshTapPolicy {
    static func startsRefresh(isRefreshing: Bool) -> Bool {
        !isRefreshing
    }

    /// One turn at a time; when it ends the button can turn again. Reduce Motion never turns.
    static func startsTurn(isTurning: Bool, reduceMotion: Bool) -> Bool {
        !isTurning && !reduceMotion
    }
}
