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
  }
}

/// Renders one page of a local PDF to PNG with PDFKit (`adhyay/pdf` → `renderPage`).
/// Only the requested page is rasterised, at the requested width.
enum PdfPageChannel {
  static let maxWidthPx = 2400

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
      DispatchQueue.global(qos: .userInitiated).async {
        let reply = render(path: path, index: index, width: min(width, maxWidthPx))
        DispatchQueue.main.async { result(reply) }
      }
    }
  }

  private static func render(path: String, index: Int, width: Int) -> Any {
    guard let document = PDFDocument(url: URL(fileURLWithPath: path)) else {
      return FlutterError(code: "invalid_pdf", message: nil, details: nil)
    }
    guard index >= 0, index < document.pageCount, let page = document.page(at: index) else {
      return FlutterError(code: "page_out_of_range", message: nil, details: nil)
    }
    let box = page.bounds(for: .mediaBox)
    let height = Int((CGFloat(width) * box.height / box.width).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
      .image { context in
        UIColor.white.setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cg = context.cgContext
        // PDF space is bottom-up; flip, then scale the media box onto the bitmap.
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: CGFloat(width) / box.width, y: -CGFloat(height) / box.height)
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
