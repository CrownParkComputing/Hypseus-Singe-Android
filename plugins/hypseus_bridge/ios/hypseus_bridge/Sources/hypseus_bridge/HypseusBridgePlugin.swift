import Flutter
import UIKit
import Darwin

private typealias HypseusMainFn = @convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32
private typealias VoidC_fn = @convention(c) () -> Void
private typealias KeyFromScancodeFn = @convention(c) (Int32) -> Int32
private typealias PushEventFn = @convention(c) (UnsafeMutableRawPointer?) -> Int32

private final class LaunchContext {
  let mainFn: HypseusMainFn
  let homeDir: String
  var cStrings: [UnsafeMutablePointer<CChar>] = []
  var argv: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
  let argc: Int32
  let onFinish: (Int32) -> Void

  init(mainFn: HypseusMainFn, args: [String], homeDir: String, onFinish: @escaping (Int32) -> Void) {
    self.mainFn = mainFn
    self.homeDir = homeDir
    self.onFinish = onFinish
    self.cStrings = args.map { strdup($0) }
    self.argv = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: cStrings.count + 1)
    for (index, value) in cStrings.enumerated() {
      self.argv?[index] = value
    }
    self.argv?[cStrings.count] = nil
    self.argc = Int32(cStrings.count)
  }

  func run() -> Int32 {
    FileManager.default.changeCurrentDirectoryPath(homeDir)
    NSLog("[hypseus-bridge] emulator thread entering HypseusMain")
    let code = mainFn(argc, argv)
    NSLog("[hypseus-bridge] HypseusMain exited with %d", code)
    return code
  }

  deinit {
    for value in cStrings { free(value) }
    argv?.deallocate()
  }
}

private final class PassthroughView: UIView {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event)
    return hit === self ? nil : hit
  }
}

private final class TouchControlsViewController: UIViewController {
  var keyHandler: (Int32, Bool) -> Void = { _, _ in }
  var actionHandler: (Bool) -> Void = { _ in }
  var quitHandler: () -> Void = {}
  // "sword"/"fire": directional pad + labelled action button.
  // "gun": lightgun game, no dpad/action - taps on the video area reach the
  // SDL window directly (this view passes through outside its buttons) and
  // SDL translates them into mouse aim/shoot events.
  var profile: String = "sword"

  private let scanUp: Int32 = 82
  private let scanLeft: Int32 = 80
  private let scanDown: Int32 = 81
  private let scanRight: Int32 = 79
  private let scanStart: Int32 = 30
  private let scanCoin: Int32 = 34
  private let actionTag = 901
  private let quitTag = 902

  override func loadView() {
    view = PassthroughView()
    view.backgroundColor = .clear
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    buildControls()
  }

  private func makeButton(_ title: String, tag: Int, size: CGFloat = 62) -> UIButton {
    let button = UIButton(type: .system)
    button.setTitle(title, for: .normal)
    button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
    button.setTitleColor(.white, for: .normal)
    button.backgroundColor = UIColor.black.withAlphaComponent(0.48)
    button.layer.cornerRadius = size / 2
    button.layer.borderWidth = 1
    button.layer.borderColor = UIColor.white.withAlphaComponent(0.45).cgColor
    button.tag = tag
    button.translatesAutoresizingMaskIntoConstraints = false
    button.widthAnchor.constraint(equalToConstant: size).isActive = true
    button.heightAnchor.constraint(equalToConstant: size).isActive = true
    button.addTarget(self, action: #selector(buttonDown(_:)), for: .touchDown)
    button.addTarget(self, action: #selector(buttonUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    return button
  }

  private func buildControls() {
    let isGun = profile == "gun"
    let start = makeButton("START", tag: Int(scanStart), size: 70)
    let coin = makeButton("COIN", tag: Int(scanCoin), size: 70)
    let quit = makeButton("EXIT", tag: quitTag, size: 70)
    quit.backgroundColor = UIColor.systemRed.withAlphaComponent(0.55)

    var constraints: [NSLayoutConstraint] = [
      start.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -22),
      start.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -92),
      coin.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -22),
      coin.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
    ]

    if isGun {
      for button in [start, coin, quit] { view.addSubview(button) }
      constraints += [
        quit.trailingAnchor.constraint(equalTo: start.leadingAnchor, constant: -14),
        quit.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
      ]
    } else {
      let up = makeButton("▲", tag: Int(scanUp))
      let left = makeButton("◀", tag: Int(scanLeft))
      let right = makeButton("▶", tag: Int(scanRight))
      let down = makeButton("▼", tag: Int(scanDown))
      for button in [up, left, right, down] { view.addSubview(button) }

      let actionLabel = profile == "fire" ? "FIRE" : "SWORD"
      let action = makeButton(actionLabel, tag: actionTag, size: 70)
      for button in [action, start, coin, quit] { view.addSubview(button) }

      constraints += [
        up.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 84),
        up.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -92),
        left.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 18),
        left.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -28),
        right.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 150),
        right.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -28),
        down.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 84),
        down.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
        action.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -22),
        action.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -170),
        quit.trailingAnchor.constraint(equalTo: action.leadingAnchor, constant: -14),
        quit.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
      ]
    }
    NSLayoutConstraint.activate(constraints)
  }

  @objc private func buttonDown(_ sender: UIButton) {
    handle(sender, down: true)
  }

  @objc private func buttonUp(_ sender: UIButton) {
    handle(sender, down: false)
  }

  private func handle(_ sender: UIButton, down: Bool) {
    if sender.tag == quitTag {
      if down { quitHandler() }
    } else if sender.tag == actionTag {
      actionHandler(down)
    } else {
      keyHandler(Int32(sender.tag), down)
    }
  }
}

public final class HypseusBridgePlugin: NSObject, FlutterPlugin {
  private var channel: FlutterMethodChannel?
  private var libraryHandle: UnsafeMutableRawPointer?
  private var hypseusMain: HypseusMainFn?
  private var sdlSetMainReady: VoidC_fn?
  private var sdlGetKeyFromScancode: KeyFromScancodeFn?
  private var sdlPushEvent: PushEventFn?
  private var running = false
  private var worker: pthread_t?
  private var overlayWindow: UIWindow?
  private var controlProfile = "sword"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "retrobluth/hypseus", binaryMessenger: registrar.messenger())
    let instance = HypseusBridgePlugin()
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "launch":
      guard let arguments = call.arguments as? [String: Any],
            let args = arguments["args"] as? [String],
            let homeDir = arguments["homeDir"] as? String else {
        result(FlutterError(code: "bad_args", message: "launch expects args and homeDir", details: nil))
        return
      }
      controlProfile = (arguments["controls"] as? String) ?? "sword"
      launch(args: args, homeDir: homeDir, result: result)
    case "quit":
      quitEmulation()
      result(true)
    case "isRunning":
      result(running)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func loadCore() -> Bool {
    if hypseusMain != nil { return true }
    let executable = Bundle.main.privateFrameworksPath! + "/hypseus.framework/hypseus"
    guard FileManager.default.fileExists(atPath: executable) else { return false }
    libraryHandle = dlopen(executable, RTLD_NOW | RTLD_GLOBAL)
    guard let handle = libraryHandle else { return false }

    func symbol<T>(_ name: String, as type: T.Type) -> T? {
      guard let pointer = dlsym(handle, name) else { return nil }
      return unsafeBitCast(pointer, to: type)
    }

    hypseusMain = symbol("HypseusMain", as: HypseusMainFn.self)
    sdlSetMainReady = symbol("SDL_SetMainReady", as: VoidC_fn.self)
    sdlGetKeyFromScancode = symbol("SDL_GetKeyFromScancode", as: KeyFromScancodeFn.self)
    sdlPushEvent = symbol("SDL_PushEvent", as: PushEventFn.self)
    return hypseusMain != nil && sdlSetMainReady != nil
  }

  private func launch(args: [String], homeDir: String, result: @escaping FlutterResult) {
    if running {
      result(FlutterError(code: "already_running", message: "A game is already running", details: nil))
      return
    }
    guard loadCore(), let mainFn = hypseusMain else {
      result(FlutterError(code: "core_missing", message: "hypseus.framework could not be loaded", details: nil))
      return
    }
    NSLog("[hypseus-bridge] core loaded, launching args=%@", args.joined(separator: " "))
    // The core's printf output is fully buffered when stdout is not a TTY;
    // force unbuffered so it reaches the captured device log immediately.
    setvbuf(stdout, nil, _IONBF, 0)
    setvbuf(stderr, nil, _IONBF, 0)

    sdlSetMainReady?()

// SDL's UIKit video driver expects the application runloop; bringing the
    // video subsystem up on the main thread here means the emulator thread's
    // own SDL_Init finds it already initialized (SDL refcounting) and any
    // main-thread-only setup has been performed on the real main thread.
    if !Thread.isMainThread {
      DispatchQueue.main.sync {
        preinitSdlVideo()
      }
    } else {
      preinitSdlVideo()
    }
    running = true
    showTouchControls()
    hoistSdlWindow(attempts: 40)

    let fullArgs = ["hypseus"] + args
    let context = LaunchContext(mainFn: mainFn, args: fullArgs, homeDir: homeDir) { [weak self] code in
      DispatchQueue.main.async {
        self?.running = false
        self?.hideTouchControls()
        self?.hideSdlWindows()
        self?.channel?.invokeMethod("onExit", arguments: ["code": code])
      }
    }

    let opaque = Unmanaged.passRetained(context).toOpaque()
    var thread: pthread_t?
    let created = pthread_create(&thread, nil, { pointer in
      let context = Unmanaged<LaunchContext>.fromOpaque(pointer).takeRetainedValue()
      let code = context.run()
      context.onFinish(code)
      return nil
    }, opaque)

    if created == 0 {
      worker = thread
      pthread_detach(thread!)
      result(true)
    } else {
      Unmanaged<LaunchContext>.fromOpaque(opaque).release()
      running = false
      hideTouchControls()
      result(FlutterError(code: "thread_failed", message: "Could not start the emulator thread", details: nil))
    }
  }

  private typealias InitSubSystemFn = @convention(c) (UInt32) -> Int32

  private func preinitSdlVideo() {
    guard let handle = libraryHandle else { return }
    guard let pointer = dlsym(handle, "SDL_InitSubSystem") else { return }
    let initSubSystem = unsafeBitCast(pointer, to: InitSubSystemFn.self)
    // SDL_INIT_VIDEO = 0x20; the SDL core itself is initialized implicitly.
    let videoResult = initSubSystem(0x20)
    var errorText = "?"
    if let errorPointer = dlsym(handle, "SDL_GetError"),
       let cstr = unsafeBitCast(errorPointer, to: (@convention(c) () -> UnsafePointer<CChar>?).self)() {
      errorText = String(cString: cstr)
    }
    NSLog("[hypseus-bridge] main-thread SDL video preinit result=%d error=%@", videoResult, errorText)
  }

  private func pushSdlEvent(type: UInt32, scancode: Int32? = nil, pressed: Bool = false) {
    guard let pushEvent = sdlPushEvent else { return }
    var bytes = [UInt8](repeating: 0, count: 56)
    func write<T>(_ value: T, at offset: Int) {
      withUnsafeBytes(of: value) { source in
        bytes.replaceSubrange(offset..<(offset + source.count), with: source)
      }
    }
    write(type, at: 0)
    write(UInt32(0), at: 4)
    if let scancode {
      write(UInt32(0), at: 8)
      bytes[12] = pressed ? 1 : 0
      bytes[13] = 0
      write(scancode, at: 16)
      let keycode = sdlGetKeyFromScancode?(scancode) ?? 0
      write(keycode, at: 20)
    }
    bytes.withUnsafeMutableBytes { buffer in
      _ = pushEvent(buffer.baseAddress)
    }
  }

  private func sendKey(_ scancode: Int32, down: Bool) {
    pushSdlEvent(type: down ? 0x300 : 0x301, scancode: scancode, pressed: down)
  }

  private func sendAction(down: Bool) {
    sendKey(44, down: down)   // space
    sendKey(224, down: down)  // left ctrl
  }

  private func quitEmulation() {
    pushSdlEvent(type: 0x100) // SDL_QUIT
    sendKey(41, down: true)         // escape
    sendKey(41, down: false)
  }

  private func activeWindowScene() -> UIWindowScene? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
  }

  private func showTouchControls() {
    hideTouchControls()
    let controller = TouchControlsViewController()
    controller.profile = controlProfile
    controller.keyHandler = { [weak self] scancode, down in self?.sendKey(scancode, down: down) }
    controller.actionHandler = { [weak self] down in self?.sendAction(down: down) }
    controller.quitHandler = { [weak self] in self?.quitEmulation() }

    let window: UIWindow
    if #available(iOS 13.0, *), let scene = activeWindowScene() {
      window = UIWindow(windowScene: scene)
    } else {
      window = UIWindow(frame: UIScreen.main.bounds)
    }
    window.windowLevel = UIWindow.Level.alert + 2
    window.backgroundColor = .clear
    window.rootViewController = controller
    window.isHidden = false
    overlayWindow = window
  }

  private func hideTouchControls() {
    overlayWindow?.isHidden = true
    overlayWindow = nil
  }

  // SDL creates its own UIWindow inside the emulator thread. Because the
  // Flutter scene window is already key, the SDL window can end up behind it
  // (the game runs but nothing is visible). Poll briefly after launch and
  // raise any SDL window above the Flutter window, keeping it below the
  // touch-controls overlay (alert + 2).
  private func hideSdlWindows() {
    for scene in UIApplication.shared.connectedScenes {
      guard let windowScene = scene as? UIWindowScene else { continue }
      for window in windowScene.windows {
        let className = NSStringFromClass(type(of: window))
        let controllerName = window.rootViewController.map { NSStringFromClass(type(of: $0)) } ?? ""
        if window !== overlayWindow,
           className.contains("SDL") || controllerName.contains("SDL") {
          window.isHidden = true
        }
      }
    }
    // The SDL window can sit above the Flutter window even when hidden state
    // is ambiguous; also re-assert the Flutter window as key.
    for scene in UIApplication.shared.connectedScenes {
      guard let windowScene = scene as? UIWindowScene else { continue }
      for window in windowScene.windows {
        let controllerName = window.rootViewController.map { NSStringFromClass(type(of: $0)) } ?? ""
        if controllerName.contains("Flutter") {
          window.windowLevel = UIWindow.Level.normal
          window.isHidden = false
          window.makeKeyAndVisible()
        }
      }
    }
  }

  private func hoistSdlWindow(attempts: Int) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
      guard let self, self.running else { return }
      var found = false
      for scene in UIApplication.shared.connectedScenes {
        guard let windowScene = scene as? UIWindowScene else { continue }
        for window in windowScene.windows {
          let className = NSStringFromClass(type(of: window))
          let controllerName = window.rootViewController.map { NSStringFromClass(type(of: $0)) } ?? ""
          if attempts == 40 || attempts == 20 || attempts == 1 {
            NSLog("[hypseus-bridge] window %@ ctrl=%@ level=%f hidden=%d frame=%@ key=%d",
                  className, controllerName, window.windowLevel.rawValue,
                  window.isHidden ? 1 : 0, NSCoder.string(for: window.frame), window.isKeyWindow ? 1 : 0)
          }
          if window !== self.overlayWindow,
             className.contains("SDL") || controllerName.contains("SDL") {
            if window.windowLevel != UIWindow.Level.alert + 1 {
              window.windowLevel = UIWindow.Level.alert + 1
            }
            window.isHidden = false
            window.makeKeyAndVisible()
            found = true
          }
        }
      }
      if !found && attempts > 0 {
        self.hoistSdlWindow(attempts: attempts - 1)
      }
    }
  }
}
