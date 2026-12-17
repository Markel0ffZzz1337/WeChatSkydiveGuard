/// Only process presence and visibility are used. A hidden process can still be active.
struct Presence: Equatable {
    var running: Bool
    var visible: Bool // macOS reports at least one instance as not hidden
    static let absent = Self(running: false, visible: false)
    static let hidden = Self(running: true, visible: false)
    static let shown = Self(running: true, visible: true)
}

struct SwitchPolicy {
    /// Only an explicit user handoff may reveal WeChat while Skydive is hidden.
    private(set) var handedOff = false
    private(set) var preparingUntil: Double = 0
    private var launchingUntil: Double = 0

    mutating func willLaunchSky(now: Double) {
        handedOff = false
        launchingUntil = now + 8
    }

    mutating func prepare(now: Double) {
        handedOff = false
        preparingUntil = now + 60
    }

    mutating func allowChat(sky: Presence, now: Double) -> Bool {
        guard !sky.visible, now >= launchingUntil else { return false }
        preparingUntil = 0
        handedOff = sky.running
        return true
    }

    mutating func shouldHideChat(sky: Presence, now: Double) -> Bool {
        if sky.running {
            launchingUntil = 0
            preparingUntil = 0
        }
        if !sky.running || sky.visible { handedOff = false }
        return now < launchingUntil || now < preparingUntil || (sky.running && !handedOff)
    }
}
