import AVFoundation
import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let prototypeChannel = PrototypeChannel()
  private let memoryPlayer = MemoryPlayer()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SudurPrototypeChannel") {
      prototypeChannel.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SudurMemoryPlayer") {
      memoryPlayer.register(messenger: registrar.messenger())
    }
  }
}

/// «Послушать себя» from memory (review F34.1, ЗВ-02/07): the samples go
/// straight into an AVAudioPCMBuffer and AVAudioEngine plays it. Nothing is
/// written to a file, unlike audioplayers' BytesSource on iOS.
final class MemoryPlayer: NSObject {
  private var channel: FlutterMethodChannel?
  private let engine = AVAudioEngine()
  private let node = AVAudioPlayerNode()
  private var attached = false

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kz.sudur/memory_player", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    self.channel = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "play":
      guard let arguments = call.arguments as? [String: Any],
        let samples = arguments["samples"] as? FlutterStandardTypedData,
        let sampleRate = arguments["sampleRate"] as? Int,
        sampleRate > 0
      else {
        result(FlutterError(code: "invalidRequest", message: "The audio request is invalid.", details: nil))
        return
      }
      do {
        try play(samples.data, sampleRate: Double(sampleRate))
        result(nil)
      } catch {
        result(FlutterError(code: "playFailed", message: "The audio cannot be played.", details: nil))
      }
    case "stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// [bytes] are native-endian Float32 samples in −1…1, mono.
  private func play(_ bytes: Data, sampleRate: Double) throws {
    stop()
    let count = bytes.count / MemoryLayout<Float>.size
    guard count > 0,
      let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
      let channelData = buffer.floatChannelData
    else {
      throw MemoryPlayerError.invalidAudio
    }
    buffer.frameLength = AVAudioFrameCount(count)
    bytes.withUnsafeBytes { raw in
      let source = raw.bindMemory(to: Float.self)
      if let base = source.baseAddress {
        channelData[0].update(from: base, count: count)
      }
    }
    if !attached {
      engine.attach(node)
      attached = true
    }
    engine.disconnectNodeOutput(node)
    engine.connect(node, to: engine.mainMixerNode, format: format)
    if !engine.isRunning {
      try engine.start()
    }
    node.scheduleBuffer(buffer, completionHandler: nil)
    node.play()
  }

  private func stop() {
    if attached {
      node.stop()
    }
    if engine.isRunning {
      engine.stop()
    }
  }
}

enum MemoryPlayerError: Error {
  case invalidAudio
}

/// iOS side of the `kz.sudur/prototype` channel, the same calls as Android's
/// MainActivity: the app's private folder (the database lives there), picking
/// a WAV or a user-data archive, and sharing an app file.
final class PrototypeChannel: NSObject, UIDocumentPickerDelegate {
  private var channel: FlutterMethodChannel?
  private var pendingPick: FlutterResult?
  private var pendingIsWav = false

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kz.sudur/prototype", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    self.channel = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "applicationDirectory":
      do {
        result(try applicationDirectory().path)
      } catch {
        result(FlutterError(code: "directory", message: "The app folder cannot be created.", details: nil))
      }
    case "pickWav":
      pick(types: [UTType.wav], isWav: true, result: result)
    case "pickUserDataArchive":
      pick(types: [UTType.zip], isWav: false, result: result)
    case "shareFile":
      share(call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Application Support/prototype: private, kept in the device backup.
  private func applicationDirectory() throws -> URL {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let directory = base.appendingPathComponent("prototype", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func pick(types: [UTType], isWav: Bool, result: @escaping FlutterResult) {
    if pendingPick != nil {
      result(FlutterError(code: "pickerBusy", message: "A file picker is already open.", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "noWindow", message: "There is no screen to show the picker on.", details: nil))
      return
    }
    pendingPick = result
    pendingIsWav = isWav
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    presenter.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = pendingPick else { return }
    pendingPick = nil
    guard let picked = urls.first else {
      result(nil)
      return
    }
    // A private copy like on Android; the app deletes it once read.
    do {
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
        pendingIsWav ? "prototype-wav" : "user-data-import", isDirectory: true)
      try? FileManager.default.removeItem(at: folder)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let copy = folder.appendingPathComponent(
        pendingIsWav ? "measurement-input.wav" : "sudur-user-data.zip")
      try FileManager.default.copyItem(at: picked, to: copy)
      try? FileManager.default.removeItem(at: picked)
      result(copy.path)
    } catch {
      result(FlutterError(code: "fileCopyFailed", message: "The selected file cannot be read.", details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pendingPick?(nil)
    pendingPick = nil
  }

  private func share(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let arguments = call.arguments as? [String: Any], let path = arguments["path"] as? String else {
      result(FlutterError(code: "missingPath", message: "A file path is required.", details: nil))
      return
    }
    let file = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    guard let root = try? applicationDirectory().standardizedFileURL.resolvingSymlinksInPath(),
      file.path.hasPrefix(root.path + "/"),
      FileManager.default.fileExists(atPath: file.path)
    else {
      result(FlutterError(code: "invalidPath", message: "The shared file is outside app storage.", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "noWindow", message: "There is no screen to share from.", details: nil))
      return
    }
    let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    // iPad shows the sheet as a popover, which needs an anchor.
    sheet.popoverPresentationController?.sourceView = presenter.view
    sheet.popoverPresentationController?.sourceRect = CGRect(
      x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
    presenter.present(sheet, animated: true)
    result(nil)
  }

  private func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}
