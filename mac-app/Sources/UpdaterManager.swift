import AppKit
import Combine
import Foundation

#if RAYCLIP_ENABLE_SPARKLE
import Sparkle
#endif

final class UpdaterManager: NSObject, ObservableObject {
    static let shared = UpdaterManager()

    @Published private(set) var canCheckForUpdates = false

#if RAYCLIP_ENABLE_SPARKLE
    private let controller: SPUStandardUpdaterController
    private var cancellables = Set<AnyCancellable>()

    let isSparkleAvailable = true
    let statusMessage = "Rayclip checks for new Mac updates in the background."

    var automaticallyChecksForUpdates: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    private override init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        super.init()

        canCheckForUpdates = controller.updater.canCheckForUpdates
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] canCheck in
                self?.canCheckForUpdates = canCheck
            }
            .store(in: &cancellables)
    }

    func start() {
        controller.startUpdater()
    }

    func checkForUpdates() {
        let presentUpdateWindow = { [controller] in
            NSApp.setActivationPolicy(.regular)
            if #available(macOS 14.0, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }
            controller.checkForUpdates(nil)
        }

        if Thread.isMainThread {
            presentUpdateWindow()
        } else {
            DispatchQueue.main.async(execute: presentUpdateWindow)
        }
    }
#else
    let isSparkleAvailable = false
    let statusMessage = "Available in release builds once Sparkle is bundled."

    var automaticallyChecksForUpdates: Bool {
        get { false }
        set {}
    }

    private override init() {
        super.init()
    }

    func start() {}
    func checkForUpdates() {}
#endif
}
