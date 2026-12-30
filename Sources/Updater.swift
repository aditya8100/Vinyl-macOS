import AppKit
import Sparkle

/// In-app updates via Sparkle. The feed lives in this repo (appcast.xml),
/// and every release signs its zip with the EdDSA key whose public half is
/// in Info.plist, so only builds we made can ever install themselves.
final class UpdaterController: NSObject {
    static let shared = UpdaterController()

    private var controller: SPUStandardUpdaterController?

    func start() {
        guard controller == nil else { return }
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}
