import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApp.windows.first?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct ReSynthApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var engine = ReSynthEngine()

    var body: some Scene {
        WindowGroup("re.synth") {
            ContentView(engine: engine)
                .frame(minWidth: 960, minHeight: 680)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandMenu("Instrument") {
                Button("Tare Sensors (Zero Center)") {
                    engine.tareSensors()
                }
                .keyboardShortcut(" ", modifiers: [])

                Button("MIDI Panic (All Notes Off)") {
                    engine.panic()
                }
                .keyboardShortcut(".", modifiers: [.command])

                Divider()

                Toggle("Use Hardware Simulator", isOn: $engine.useSimulator)
                Toggle("Audition Synth", isOn: $engine.synthEnabled)
            }
        }
    }
}
