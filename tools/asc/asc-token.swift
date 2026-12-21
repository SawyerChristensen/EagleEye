// Prints a short-lived App Store Connect API token (ES256 JWT, 20 minutes).
//
//   set -a && source ~/.appstoreconnect/config.env && set +a
//   TOKEN=$(swift tools/asc/asc-token.swift)
//   curl -H "Authorization: Bearer $TOKEN" https://api.appstoreconnect.apple.com/v1/apps
//
// Reads ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (the AuthKey_*.p8). Capture the
// output into a variable; don't echo it or paste it anywhere.

import CryptoKit
import Foundation

let env = ProcessInfo.processInfo.environment
guard let keyID = env["ASC_KEY_ID"], let issuer = env["ASC_ISSUER_ID"], let keyPath = env["ASC_KEY_PATH"] else {
    FileHandle.standardError.write(Data("Set ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (source ~/.appstoreconnect/config.env).\n".utf8))
    exit(1)
}

func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

let pem = try String(contentsOfFile: (keyPath as NSString).expandingTildeInPath, encoding: .utf8)
let key = try P256.Signing.PrivateKey(pemRepresentation: pem)

let now = Int(Date().timeIntervalSince1970)
let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"])
let claims = try JSONSerialization.data(withJSONObject: [
    "iss": issuer, "iat": now, "exp": now + 20 * 60, "aud": "appstoreconnect-v1",
] as [String: Any])

let signingInput = base64URL(header) + "." + base64URL(claims)
let signature = try key.signature(for: Data(signingInput.utf8))
print(signingInput + "." + base64URL(signature.rawRepresentation))
