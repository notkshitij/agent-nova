import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let appState: AppState
    private let permissions: PermissionsManager
    private var settingsWindow: NSWindow?

    var onToggleListen: (() -> Void)?
    var onToggleMute: (() -> Void)?
    var onToggleOrb: (() -> Void)?

    init(appState: AppState, permissions: PermissionsManager) {
        self.appState = appState
        self.permissions = permissions
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureMenu()
        updateIcon()
    }

    func updateIcon() {
        guard let button = statusItem.button else { return }
        button.toolTip = appState.errorMessage ?? appState.status.label
        let symbolName = appState.isMuted ? "mic.slash.circle" : "waveform.circle.fill"
        button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Nova")
    }

    private func configureMenu() {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Listen Now", action: #selector(listenNowClicked), keyEquivalent: "l"))
        #if (PERSONAL || NOVA_PREVIEW)
        menu.addItem(NSMenuItem(title:"Open Nova Drafts",action:#selector(showDrafts),keyEquivalent:""))
        #endif
        menu.addItem(NSMenuItem(title: "Mute / Unmute", action: #selector(muteClicked), keyEquivalent: "m"))
        menu.addItem(NSMenuItem(title: "Show / Hide Orb", action: #selector(orbClicked), keyEquivalent: "o"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Permissions & Settings...", action: #selector(settingsClicked), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Nova", action: #selector(quitClicked), keyEquivalent: "q"))

        for item in menu.items {
            item.target = self
        }
        statusItem.menu = menu
    }

    @objc private func listenNowClicked() { onToggleListen?() }
    @objc private func muteClicked() { onToggleMute?() }
    @objc private func orbClicked() { onToggleOrb?() }

    #if (PERSONAL || NOVA_PREVIEW)
    @objc private func showDrafts() {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Nova Drafts")
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            NSWorkspace.shared.open(folder)
        } catch { NSApp.presentError(error) }
    }
    #endif

    @objc func settingsClicked() {
        if settingsWindow == nil {
            let view = SettingsView(appState: appState, permissions: permissions)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 440, height: 455),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            #if (PERSONAL || NOVA_PREVIEW)
            window.setContentSize(NSSize(width:440,height:555))
            #endif
            window.title = "Nova Settings"
            window.contentView = NSHostingView(rootView: view)
            window.center()
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitClicked() {
        NSApp.terminate(nil)
    }
}
