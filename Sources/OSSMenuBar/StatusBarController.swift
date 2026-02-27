import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let viewModel: MenuBarViewModel

    private var settingsWindowController: NSWindowController?
    private var previewWindowController: NSWindowController?
    private var previewHostingController: NSHostingController<AnyView>?
    private var dropTargetView: StatusBarDropTargetView?

    init(viewModel: MenuBarViewModel) {
        self.viewModel = viewModel
        super.init()

        configurePopover()
        configureStatusItem()
    }

    private func configurePopover() {
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self

        let rootView = MenuBarContentView(
            viewModel: viewModel,
            openSettings: { [weak self] in
                self?.openSettingsWindow()
            },
            openPreview: { [weak self] record in
                self?.openPreviewWindow(record: record)
            }
        )
        .frame(width: 360)
        .padding(12)

        popover.contentViewController = NSHostingController(rootView: rootView)
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else {
            return
        }

        button.image = NSImage(systemSymbolName: "photo.badge.arrow.down", accessibilityDescription: "Picπ")
        button.image?.isTemplate = true
        button.toolTip = "Picπ"
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseUp])

        let dropView = StatusBarDropTargetView(frame: button.bounds)
        dropView.autoresizingMask = [.width, .height]
        dropView.onClick = { [weak self] in
            self?.togglePopover(nil)
        }
        dropView.onDropImageURLs = { [weak self] urls in
            guard let self else {
                return
            }
            self.viewModel.upload(fileURLs: urls)
            self.showPopover()
        }

        button.addSubview(dropView)
        dropTargetView = dropView
    }

    @objc
    private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else {
            return
        }

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    private func openSettingsWindow() {
        if settingsWindowController == nil {
            let rootView = SettingsView(
                viewModel: viewModel,
                onSaveSuccess: { [weak self] in
                    self?.settingsWindowController?.close()
                }
            )
            .frame(width: 500, height: 420)

            let hostingController = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hostingController)
            window.title = "设置"
            window.setContentSize(NSSize(width: 500, height: 420))
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()

            settingsWindowController = NSWindowController(window: window)
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
    }

    private func openPreviewWindow(record: UploadRecord) {
        guard let previewURL = viewModel.previewURL(record: record) else {
            return
        }

        let previewView = AnyView(
            ImagePreviewView(record: record, previewURL: previewURL)
                .frame(minWidth: 760, minHeight: 520)
        )

        if previewHostingController == nil {
            previewHostingController = NSHostingController(rootView: previewView)
        } else {
            previewHostingController?.rootView = previewView
        }

        if previewWindowController == nil, let previewHostingController {
            let window = NSWindow(contentViewController: previewHostingController)
            window.setContentSize(NSSize(width: 820, height: 620))
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.center()
            previewWindowController = NSWindowController(window: window)
        }

        previewWindowController?.window?.title = "预览 - \(record.sourceName)"
        NSApp.activate(ignoringOtherApps: true)
        previewWindowController?.showWindow(nil)
        previewWindowController?.window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
private final class StatusBarDropTargetView: NSView {
    var onClick: (() -> Void)?
    var onDropImageURLs: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseUp(with event: NSEvent) {
        onClick?()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let urls = imageURLs(from: sender.draggingPasteboard)
        return urls.isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = imageURLs(from: sender.draggingPasteboard)
        guard !urls.isEmpty else {
            return false
        }

        onDropImageURLs?(urls)
        return true
    }

    private func imageURLs(from pasteboard: NSPasteboard) -> [URL] {
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] else {
            return []
        }

        return urls.filter { url in
            guard !url.pathExtension.isEmpty else {
                return false
            }
            guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else {
                return false
            }
            return type.conforms(to: .image)
        }
    }
}
