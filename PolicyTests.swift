@main
struct PolicyTests {
    static func main() {
        var p = SwitchPolicy()
        precondition(!p.shouldHideChat(sky: .absent, now: 1))
        p.willLaunchSky(now: 2)
        precondition(p.shouldHideChat(sky: .absent, now: 3))
        precondition(!p.allowChat(sky: .absent, now: 4))
        precondition(!p.shouldHideChat(sky: .absent, now: 11))
        precondition(p.shouldHideChat(sky: .shown, now: 12))
        precondition(!p.allowChat(sky: .shown, now: 13))
        precondition(p.shouldHideChat(sky: .hidden, now: 14))
        precondition(p.allowChat(sky: .hidden, now: 15))
        precondition(!p.shouldHideChat(sky: .hidden, now: 16))
        precondition(p.shouldHideChat(sky: .shown, now: 17))
        precondition(p.shouldHideChat(sky: .hidden, now: 18))
        precondition(p.allowChat(sky: .hidden, now: 19))
        precondition(!p.shouldHideChat(sky: .absent, now: 20))
        precondition(p.shouldHideChat(sky: .hidden, now: 21))
        p.prepare(now: 22)
        precondition(p.shouldHideChat(sky: .absent, now: 81))
        precondition(!p.shouldHideChat(sky: .absent, now: 82))
        p.prepare(now: 83)
        precondition(p.allowChat(sky: .absent, now: 84))
        precondition(!p.shouldHideChat(sky: .absent, now: 85))
        print("PASS: launch, timeout, preparation, handoff, reactivation and relaunch")
    }
}
