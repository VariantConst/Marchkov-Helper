import Flutter
import UIKit

/// No credentials, trips, account identifiers or QR payloads cross this bridge.
final class ShuttleControlFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    ShuttleControl(frame: frame, id: viewId, messenger: messenger, state: args as? [String: Any] ?? [:])
  }
}

private extension UIColor {
  convenience init(argb: Int) {
    self.init(red: CGFloat((argb >> 16) & 255) / 255,
              green: CGFloat((argb >> 8) & 255) / 255,
              blue: CGFloat(argb & 255) / 255, alpha: 1)
  }
}

private final class ShuttleControl: NSObject, FlutterPlatformView {
  private let root: UIView
  private let channel: FlutterMethodChannel

  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, state: [String: Any]) {
    channel = FlutterMethodChannel(name: "marchkov/controls/\(id)", binaryMessenger: messenger)
    if state["index"] != nil {
      root = DestinationBar(frame: frame)
    } else {
      root = UIButton(type: .system)
    }
    super.init()
    root.frame = frame
    let select: (Int) -> Void = { [weak self] index in
      self?.channel.invokeMethod("select", arguments: index)
    }
    if let bar = root as? DestinationBar {
      bar.onSelect = select
    } else if let action = root as? UIButton {
      action.addAction(UIAction { _ in select(0) }, for: .touchUpInside)
    }
    update(state)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let state = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(state)
      result(nil)
    }
  }

  func view() -> UIView { root }

  private func update(_ state: [String: Any]) {
    root.overrideUserInterfaceStyle = state["dark"] as? Bool == true ? .dark : .light
    let tint = UIColor(argb: state["tint"] as? Int ?? 0)
    root.tintColor = tint
    if let bar = root as? DestinationBar {
      bar.update(index: state["index"] as? Int ?? 0,
                 vertical: state["rail"] as? Bool == true, accent: tint)
    } else if let action = root as? UIButton {
      let back = state["back"] as? Bool == true
      var config = back ? UIButton.Configuration.gray() : .filled()
      #if compiler(>=6.2)
      if #available(iOS 26.0, *) {
        config = back ? .glass() : .prominentGlass()
      }
      #endif
      config.cornerStyle = .capsule
      if back {
        config.image = UIImage(systemName: "chevron.backward")
        config.baseForegroundColor = .label
        config.preferredSymbolConfigurationForImage = .init(pointSize: 17, weight: .semibold)
        config.contentInsets = .zero
        action.accessibilityLabel = "返回"
        action.accessibilityIdentifier = "shuttle.back"
      } else {
        config.title = state["label"] as? String
        action.accessibilityIdentifier = "shuttle.primary"
        let ink = (state["onTint"] as? Int).map { UIColor(argb: $0) } ?? .white
        config.baseForegroundColor = ink
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
          var output = attrs
          output.font = .preferredFont(forTextStyle: .headline)
          output.foregroundColor = ink
          return output
        }
        action.isEnabled = state["busy"] as? Bool != true
        config.showsActivityIndicator = !action.isEnabled
      }
      action.configuration = config
    }
  }

  deinit { channel.setMethodCallHandler(nil) }
}

/// A single system material contains one moving selection and three full-size
/// hit targets. UIKit's bar guide controls the frame, including in Split View.
private final class DestinationBar: UIView {
  var onSelect: ((Int) -> Void)?
  private let glass = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
  private let selection = UIView()
  private let labels = ["乘车", "预约", "设置"]
  private let symbols = ["bus", "calendar", "gearshape"]
  private let selectedSymbols = ["bus.fill", "calendar", "gearshape.fill"]
  private var buttons: [UIButton] = []
  private var selected = -1
  private var vertical = false
  private var accent: UIColor = .tintColor
  private var compact = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    accessibilityTraits = .tabBar
    glass.clipsToBounds = true
    glass.layer.cornerCurve = .continuous
    #if compiler(>=6.2)
    if #available(iOS 26.0, *) {
      glass.effect = UIGlassEffect(style: .regular)
      glass.cornerConfiguration = .capsule()
      glass.clipsToBounds = false
    }
    #endif
    addSubview(glass)
    selection.isUserInteractionEnabled = false
    selection.layer.cornerCurve = .continuous
    glass.contentView.addSubview(selection)
    for (index, label) in labels.enumerated() {
      let button = UIButton(type: .system)
      button.accessibilityLabel = label
      button.accessibilityIdentifier = ["shuttle.ride", "shuttle.book", "shuttle.settings"][index]
      button.isAccessibilityElement = true
      button.largeContentTitle = label
      button.showsLargeContentViewer = true
      button.scalesLargeContentImage = true
      button.addAction(UIAction { [weak self] _ in
        self?.onSelect?(index)
      }, for: .touchUpInside)
      glass.contentView.addSubview(button)
      buttons.append(button)
    }
    accessibilityElements = buttons
    addInteraction(UILargeContentViewerInteraction())
  }

  required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

  func update(index: Int, vertical: Bool, accent: UIColor) {
    guard buttons.indices.contains(index) else { return }
    let animate = selected >= 0 && selected != index && self.vertical == vertical
        && !UIAccessibility.isReduceMotionEnabled && window != nil
    selected = index
    self.vertical = vertical
    self.accent = accent
    configureButtons()
    setNeedsLayout()
    if animate {
      UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.87,
                     initialSpringVelocity: 0.4, options: [.beginFromCurrentState, .allowUserInteraction]) {
        self.layoutIfNeeded()
      }
    }
  }

  private func configureButtons() {
    selection.backgroundColor = UIColor { [accent] traits in
      accent.withAlphaComponent(traits.accessibilityContrast == .high ? 0.24 : 0.13)
    }
    for (i, button) in buttons.enumerated() {
      let active = i == selected
      let symbol = active ? selectedSymbols[i] : symbols[i]
      var config = UIButton.Configuration.plain()
      config.baseForegroundColor = active ? accent : .label
      config.image = UIImage(systemName: symbol)
      config.preferredSymbolConfigurationForImage =
        .init(pointSize: vertical ? 16 : 18, weight: active ? .semibold : .medium, scale: .medium)
      config.imagePlacement = .top
      config.imagePadding = 3
      config.contentInsets = .zero
      if !compact {
        config.title = labels[i]
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
          var output = attrs
          output.font = .systemFont(ofSize: 11, weight: active ? .semibold : .medium)
          return output
        }
      }
      button.largeContentImage = config.image
      button.configuration = config
      button.accessibilityTraits = active ? [.button, .selected] : .button
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    glass.frame = bounds
    #if compiler(>=6.2)
    if #unavailable(iOS 26.0) { glass.layer.cornerRadius = min(bounds.height, bounds.width) / 2 }
    #else
    glass.layer.cornerRadius = min(bounds.height, bounds.width) / 2
    #endif
    let step = (vertical ? bounds.height : bounds.width) / CGFloat(buttons.count)
    let iconsOnly = vertical && step < 54
    if compact != iconsOnly {
      compact = iconsOnly
      configureButtons()
    }
    for (index, button) in buttons.enumerated() {
      let offset = step * CGFloat(index)
      button.frame = vertical
        ? CGRect(x: 0, y: offset, width: bounds.width, height: step)
        : CGRect(x: offset, y: 0, width: step, height: bounds.height)
    }
    guard buttons.indices.contains(selected) else { return }
    selection.frame = buttons[selected].frame.insetBy(dx: vertical ? 3 : 5, dy: vertical ? 4 : 5)
    selection.layer.cornerRadius = min(selection.bounds.width, selection.bounds.height) / 2
  }
}
