import AppKit

/// Run in a logged-in desktop session with the FIXTURES build of the guard.
/// Both app bundles are temporary copies of this test executable.
@MainActor @main
final class Smoke: NSObject {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    static func main() {
        if CommandLine.arguments.dropFirst().first == "--fixture" {
            let app = NSApplication.shared
            let window = NSWindow(contentRect: NSRect(x: 40, y: 60, width: 240, height: 48),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Guard test · \(ProcessInfo.processInfo.processName)"
            window.orderFront(nil)
            withExtendedLifetime(window) { app.run() }
            return
        }
        do { try Smoke().run() }
        catch {
            FileHandle.standardError.write(Data("FAIL: \(error)\n".utf8))
            exit(1)
        }
    }

    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var children: [Process] = []
    private var observedChat: NSRunningApplication?
    private var sawUnhide = false

    @objc private func didUnhide(_ event: Notification) {
        if let app = event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           app == observedChat { sawUnhide = true }
    }

    // NSRunningApplication refreshes its properties between main run loop turns.
    private func wait(_ message: String, until condition: () throws -> Bool) throws {
        let deadline = Date().addingTimeInterval(5)
        while try !condition() {
            if Date() >= deadline { throw Failure(message) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    private func handoff(_ action: String, hiding source: NSRunningApplication,
                         revealing target: NSRunningApplication) throws {
        guard !source.isHidden, target.isHidden else { throw Failure("\(action): unexpected initial visibility") }
        let name = Notification.Name("org.wechatskydiveguard.fixture.\(action)")
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
        // Hold the expected state across a guard timer tick. Retain the original
        // application references so a quit and relaunch cannot pass the test.
        var readySince: Date?
        try wait("\(action): handoff did not complete") {
            guard !source.isTerminated, !target.isTerminated else { throw Failure("\(action): a fixture quit") }
            guard source.isHidden || target.isHidden else { throw Failure("\(action): both fixtures visible") }
            if source.isHidden && !target.isHidden {
                let since = readySince ?? Date()
                readySince = since
                return Date().timeIntervalSince(since) >= 0.75
            }
            if readySince != nil { throw Failure("\(action): handoff did not persist") }
            return false
        }
        print("PASS: \(action) switches visibility while keeping both fixtures running")
    }

    private func launch(_ name: String) throws -> NSRunningApplication {
        let id = "org.wechatskydiveguard.fixture.\(name)"
        let contents = root.appendingPathComponent("\(name).app/Contents")
        let bin = contents.appendingPathComponent("MacOS")
        let executable = bin.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let plist = ["CFBundleIdentifier": id, "CFBundleName": name,
                     "CFBundleExecutable": name, "CFBundlePackageType": "APPL"]
        try PropertyListEncoder().encode(plist).write(to: contents.appendingPathComponent("Info.plist"))
        try FileManager.default.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[0]), to: executable)

        let child = Process()
        child.executableURL = executable
        child.arguments = ["--fixture"]
        try child.run()
        children.append(child)
        func ownApp() -> NSRunningApplication? {
            NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .first { $0.processIdentifier == child.processIdentifier }
        }
        try wait("\(name) did not launch") { ownApp()?.isFinishedLaunching == true }
        guard let app = ownApp() else { throw Failure("\(name) vanished") }
        return app
    }

    private func run() throws {
        let center = NSWorkspace.shared.notificationCenter
        defer {
            center.removeObserver(self)
            for child in children where child.isRunning {
                child.terminate()
                child.waitUntilExit()
            }
            try? FileManager.default.removeItem(at: root)
        }

        let chat = try launch("wechat")
        guard !chat.isHidden else { throw Failure("chat started hidden") }
        let sky = try launch("skydive")
        try wait("chat was not hidden on launch") { chat.isHidden && !chat.isTerminated }
        print("PASS: launching the Skydive fixture hides chat")

        observedChat = chat
        center.addObserver(self, selector: #selector(didUnhide), name: NSWorkspace.didUnhideApplicationNotification,
                           object: nil)
        chat.unhide()
        // Require an actual unhide event to exclude stale isHidden values.
        try wait("chat did not unhide and hide again") {
            sawUnhide && chat.isHidden && !chat.isTerminated && !sky.isTerminated
        }
        print("PASS: manually revealed chat is hidden again")

        try handoff("chat", hiding: sky, revealing: chat)
        try handoff("prepare", hiding: chat, revealing: sky)

        guard sky.terminate() else { throw Failure("could not quit the Skydive fixture") }
        try wait("Skydive fixture did not quit") { sky.isTerminated }
        if chat.isHidden { chat.unhide() }
        try wait("chat did not reappear") { !chat.isHidden }
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        guard !chat.isHidden, !chat.isTerminated else { throw Failure("chat did not stay visible") }
        print("PASS: chat stays visible after the Skydive fixture quits")
    }
}
