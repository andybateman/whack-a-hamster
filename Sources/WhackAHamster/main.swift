import AppKit
import Hamsters
import ImageIO
import OpenKeypad
import SwiftUI

/// What the window says. The game itself is all on the panel.
final class Status: ObservableObject {
    @Published var title = "Looking for your keypad"
    @Published var detail = ""
    @Published var needsPermission = false
    @Published var ready = false

    func hear(_ news: Game.News) {
        needsPermission = false; ready = false
        switch news {
        case .looking, .unplugged:
            title = "Looking for your keypad"; detail = "Plug it into your Mac with its USB lead."
        case .ready:
            ready = true
            title = "Game on!"; detail = "It's on the panel. Press a hamster to play."
        case .trouble(.notAllowed):
            needsPermission = true
            title = "macOS needs your say-so"; detail = "Allow Whack-a-Hamster under Input Monitoring, then open it again. It only reads the keypad."
        case .trouble(.claimed):
            title = "Another app has the keypad"; detail = "Quit the other app and the game will take over by itself."
        case .trouble(.other(let s)):
            title = "The keypad's in a mood"; detail = s.prefix(1).uppercased() + s.dropFirst() + "."
        }
    }
}

struct Panel: View {
    @ObservedObject var status: Status
    let picture = NSImage(cgImage: Hamster.portrait(440), size: NSSize(width: 110, height: 110))

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                Image(nsImage: picture).accessibilityLabel("A hamster in his burrow")
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(status.ready ? .green : .orange).frame(width: 10, height: 10)
                        Text(status.title).font(.title2.bold())
                    }
                    Text(status.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if status.needsPermission {
                        Button("Open Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!) }
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                rule("hammer.fill", "Hit the hamsters before they hide. Three misses and you're out.")
                rule("hare.fill", "Leave the bunny alone. She costs a life, whatever she's wearing.")
                rule("pawprint.fill", "Press Possums on the title screen to swap the hamsters for possums. Same rules, greyer.")
                rule("circle.lefthalf.filled", "Press Light, Random or Dark on the title screen to change the scenery.")
                rule("arrow.uturn.backward", "Hold the best score to reset it.")
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "iphone").frame(width: 20).foregroundStyle(.orange).accessibilityHidden(true)
                    // A link inside the words. A Link view comes out of the README's picture as a yellow no-entry sign, which isn't the welcome we're after.
                    Text(.init("Away from the keypad? [Play it on your phone](https://www.andybateman.com/hamster/)."))
                }
            }
        }
        .padding(24).frame(width: 460, alignment: .leading)
    }

    private func rule(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).frame(width: 20).foregroundStyle(.orange).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

final class App: NSObject, NSApplicationDelegate {
    let game = Game(), status = Status()
    var window: NSWindow?

    func applicationDidFinishLaunching(_: Notification) {
        let w = NSWindow(contentViewController: NSHostingController(rootView: Panel(status: status)))
        w.title = "Whack-a-Hamster"; w.styleMask = [.titled, .closable, .miniaturizable]
        w.center(); w.makeKeyAndOrderFront(nil); window = w
        NSApp.activate(ignoringOtherApps: true)
        game.onNews = { [status] in status.hear($0) }
        game.onQuit = { DispatchQueue.main.async { NSApp.terminate(nil) } } // not from inside the button's own report
        game.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
    func applicationWillTerminate(_: Notification) { game.stop() } // every way out leads here, so the panel's always handed back
}

func save(_ i: CGImage, _ path: String) {
    guard let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) else { exit(1) }
    CGImageDestinationAddImage(d, i, nil)
    if !CGImageDestinationFinalize(d) { exit(1) }
}

// For build.sh and the README: draws without touching the panel
let words = Array(CommandLine.arguments.dropFirst())
if words.count == 3, words[0] == "icon", let n = Int(words[1]) { save(Hamster.portrait(n, rounded: true), words[2]); exit(0) }
if words.count == 2, words[0] == "screens" {
    let game = Game(), all = [game.pose()] + game.screens()
    let c = CGContext(data: nil, width: 420 * all.count - 40, height: 380, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (x, i) in all.enumerated() { c.draw(i, in: CGRect(x: x * 420, y: 0, width: 380, height: 380)) }
    save(c.makeImage()!, words[1]); exit(0)
}

if words.count == 2, words[0] == "possums" {
    let all = Game().possums()
    let c = CGContext(data: nil, width: 420 * all.count - 40, height: 380, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (x, i) in all.enumerated() { c.draw(i, in: CGRect(x: x * 420, y: 0, width: 380, height: 380)) }
    save(c.makeImage()!, words[1]); exit(0)
}

if words.count == 2, words[0] == "window" {
    MainActor.assumeIsolated {
        let status = Status(); status.hear(.ready(firmware: ""))
        let r = ImageRenderer(content: Panel(status: status).background(.white).environment(\.colorScheme, .light)); r.scale = 2
        if let i = r.cgImage { save(i, words[1]) }
    }
    exit(0)
}

let app = NSApplication.shared, delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
let bar = NSMenu(), item = NSMenuItem(), menu = NSMenu()
menu.addItem(withTitle: "About Whack-a-Hamster", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
menu.addItem(.separator())
menu.addItem(withTitle: "Hide Whack-a-Hamster", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
menu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
menu.addItem(withTitle: "Quit Whack-a-Hamster", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
item.submenu = menu; bar.addItem(item); app.mainMenu = bar
app.run()
