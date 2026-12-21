import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let plugins = engineBridge.pluginRegistry
    GeneratedPluginRegistrant.register(with: plugins)
    if let registrar = plugins.registrar(forPlugin: "ShuttleControls") {
      registrar.register(ShuttleControlFactory(messenger: registrar.messenger()),
                         withId: "marchkov/controls")
    }
  }
}

/// Geometry comes from the scene hosting this Flutter view. Device names,
/// orientations and display resolution cannot reliably identify a vertical bar
/// (for instance in Split View, or when moving between the two displays).
@objc(ShuttleViewController)
final class ShuttleViewController: FlutterViewController, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var lastLayout: [Double]?
  private var barGuide: UILayoutGuide?

  override func viewDidLoad() {
    super.viewDidLoad()
    let channel = FlutterEventChannel(name: "marchkov/display-division", binaryMessenger: binaryMessenger)
    channel.setStreamHandler(self)

    #if compiler(>=6.4.1)
    if #available(iOS 27.1, *) {
      updateBarGuide()
      registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
        (controller: ShuttleViewController, _) in
        controller.updateBarGuide()
      }
    }
    #endif
  }

  #if compiler(>=6.4.1)
  @available(iOS 27.1, *)
  private func updateBarGuide() {
    let edge: NSDirectionalRectEdge
    switch traitCollection.verticalBarEdge {
    case .leading: edge = .leading
    case .trailing: edge = .trailing
    default:
      barGuide = nil
      view.setNeedsLayout()
      return
    }

    #if compiler(>=6.4.2)
    if #available(iOS 27.2, *) {
      barGuide = view.layoutGuide(for: .bar(onEdge: edge))
    } else {
      barGuide = view.layoutGuide(for: .bar(onEdge: edge, extent: 64))
    }
    #else
    barGuide = view.layoutGuide(for: .bar(onEdge: edge, extent: 64))
    #endif
    view.setNeedsLayout()
  }
  #endif

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    lastLayout = nil
    view.setNeedsLayout()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    guard let sink else { return }

    var fold = CGRect.zero
    #if compiler(>=6.4.1)
    if #available(iOS 27.1, *),
       let region = view.reservedRegions(kind: .division).first {
      fold = region.frame
    }
    #endif
    // A layout guide is already in the local coordinate space, including
    // any displacement from the status bar, camera or live activities.
    let bar = barGuide?.layoutFrame ?? .zero
    let layout = [view.bounds.width, view.bounds.height,
                  fold.minX, fold.minY, fold.maxX, fold.maxY,
                  bar.minX, bar.minY, bar.maxX, bar.maxY].map { Double($0) }
    if layout != lastLayout {
      lastLayout = layout
      sink(layout)
    }
  }
}
