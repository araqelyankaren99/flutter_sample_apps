import Flutter
import Foundation

final class LineFidoHandler {

    private static let channel = "FLUTTER_SPARSA_PLATFORM_CHANNEL"
    private static let codeRed = "RED"

    private let dispatcher = LineFidoLegacyDispatcher()

    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: Self.channel, binaryMessenger: messenger)
        let handler = LineFidoHandler()
        channel.setMethodCallHandler { call, result in
            handler.onCall(call, result: result)
        }
    }

    private func onCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = (call.arguments as? [String: Any]) ?? [:]
        // Flutter expects the result to be delivered on the main thread.
        Task { @MainActor in
            do {
                let json = try await dispatcher.dispatch(method: call.method, args: args)
                result(json)
            } catch let error as LineFidoError {
                result(FlutterError(code: error.legacyChannelCode, message: "\(error)", details: nil))
            } catch {
                result(FlutterError(code: Self.codeRed, message: "\(error)", details: nil))
            }
        }
    }
}
