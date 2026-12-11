import Flutter
import PDFKit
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
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AdhyayPdfPage") {
      PdfPageChannel.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AdhyayStorage") {
      StorageChannel.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AdhyayAppearance") {
      let channel = FlutterMethodChannel(
        name: "adhyay/appearance", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        if call.method == "reduceTransparency" {
          result(UIAccessibility.isReduceTransparencyEnabled)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}

/// Keeps a directory out of iCloud and computer backups (`adhyay/storage` →
/// `excludeFromBackup`). Used for downloaded books, their PDFs and the rights record: a
/// restored copy would come back without the server's current permission.
enum StorageChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "adhyay/storage", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup" else { return result(FlutterMethodNotImplemented) }
      guard let path = call.arguments as? String, path.hasPrefix("/") else {
        return result(FlutterError(code: "bad_arguments", message: nil, details: nil))
      }
      do {
        try FileManager.default.createDirectory(
          atPath: path, withIntermediateDirectories: true)
        var url = URL(fileURLWithPath: path, isDirectory: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(code: "backup", message: error.localizedDescription, details: nil))
      }
    }
  }
}

/// Renders one page of a local PDF to PNG with PDFKit (`adhyay/pdf` → `renderPage`).
/// Only the requested page is rasterised, at the requested width. With `region`
/// ([left, top, right, bottom] as fractions of the page), only that part is drawn, at
/// `widthPx` for the region: a sharp detail tile for a zoomed view, in bounded memory.
enum PdfPageChannel {
  static let maxWidthPx = 2400
  /// The whole page a tile is cut from is never larger than this many pixels wide.
  static let maxVirtualWidthPx: CGFloat = 24000

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "adhyay/pdf", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "renderPage" else { return result(FlutterMethodNotImplemented) }
      guard let args = call.arguments as? [String: Any],
        let path = args["path"] as? String,
        let index = args["pageIndex"] as? Int,
        let width = args["widthPx"] as? Int, width > 0
      else {
        return result(FlutterError(code: "bad_arguments", message: nil, details: nil))
      }
      var region = CGRect(x: 0, y: 0, width: 1, height: 1)
      if let r = args["region"] as? [Double] {
        guard r.count == 4, r[0] >= 0, r[1] >= 0, r[2] <= 1, r[3] <= 1,
          r[2] - r[0] >= 0.01, r[3] - r[1] >= 0.01
        else {
          return result(FlutterError(code: "bad_arguments", message: nil, details: nil))
        }
        region = CGRect(x: r[0], y: r[1], width: r[2] - r[0], height: r[3] - r[1])
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let reply = render(
          path: path, index: index, width: min(width, maxWidthPx), region: region)
        DispatchQueue.main.async { result(reply) }
      }
    }
  }

  private static func render(path: String, index: Int, width: Int, region: CGRect) -> Any {
    guard let document = PDFDocument(url: URL(fileURLWithPath: path)) else {
      return FlutterError(code: "invalid_pdf", message: nil, details: nil)
    }
    guard index >= 0, index < document.pageCount, let page = document.page(at: index) else {
      return FlutterError(code: "page_out_of_range", message: nil, details: nil)
    }
    let box = page.bounds(for: .mediaBox)
    // The whole page at the scale that makes the region `width` pixels wide.
    let fullWidth = min(CGFloat(width) / region.width, maxVirtualWidthPx)
    let fullHeight = fullWidth * box.height / box.width
    let width = Int((fullWidth * region.width).rounded())
    let height = Int((fullHeight * region.height).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
      .image { context in
        UIColor.white.setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cg = context.cgContext
        // Move the region to the origin; PDF space is bottom-up, so flip, then scale the
        // media box onto the whole (virtual) page.
        cg.translateBy(x: -region.minX * fullWidth, y: -region.minY * fullHeight)
        cg.translateBy(x: 0, y: fullHeight)
        cg.scaleBy(x: fullWidth / box.width, y: -fullHeight / box.height)
        cg.translateBy(x: -box.minX, y: -box.minY)
        page.draw(with: .mediaBox, to: cg)
      }
    guard let png = image.pngData() else {
      return FlutterError(code: "encode_failed", message: nil, details: nil)
    }
    return [
      "png": FlutterStandardTypedData(bytes: png),
      "width": width,
      "height": height,
      "pageCount": document.pageCount,
    ] as [String: Any]
  }
}
