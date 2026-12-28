import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    coverUntilFirstFrame()
  }

  // The system removes the launch screen before Flutter draws. Without a cover
  // the empty, black Flutter surface flashes between the two.
  private func coverUntilFirstFrame() {
    let background = UIColor(named: "LaunchBackground")
    window?.backgroundColor = background
    guard let controller = window?.rootViewController as? FlutterViewController else { return }
    let cover = UIView(frame: controller.view.bounds)
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.backgroundColor = background
    cover.isUserInteractionEnabled = false
    controller.view.addSubview(cover)
    controller.setFlutterViewDidRenderCallback { [weak cover] in cover?.removeFromSuperview() }
  }
}
