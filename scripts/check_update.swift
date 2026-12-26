// Prüft wie Sparkle in der App, ob ein Update vom richtigen Schlüssel unterschrieben ist.
// Aufruf: check_update.swift DATEI UNTERSCHRIFT ÖFFENTLICHER_SCHLÜSSEL
import CryptoKit
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 4,
      let file = FileManager.default.contents(atPath: arguments[1]),
      let signature = Data(base64Encoded: arguments[2]),
      let raw = Data(base64Encoded: arguments[3]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
      key.isValidSignature(signature, for: file)
else { exit(1) }
