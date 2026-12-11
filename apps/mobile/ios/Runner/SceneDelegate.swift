import Flutter
import UIKit

/// App-switcher privacy: when the scene stops being active (the app switcher, Control
/// Centre, a call, going to the background), an opaque cover is placed over the window
/// before iOS takes its snapshot, so the snapshot shows no textbook content. It is removed
/// when the scene is active again; the in-app cover then stays until access is checked.
/// Screenshots are not blocked.
class SceneDelegate: FlutterSceneDelegate {
  private var privacyCover: UIView?

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard privacyCover == nil, let window = window else { return }
    let cover = UIView(frame: window.bounds)
    cover.backgroundColor = .systemBackground
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.accessibilityElementsHidden = true
    window.addSubview(cover)
    privacyCover = cover
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    privacyCover?.removeFromSuperview()
    privacyCover = nil
  }
}
