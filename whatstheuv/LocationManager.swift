//
//  LocationManager.swift
//  whatstheuv
//
//  Created by Jackie Zhang on 2026/02/27.
//

internal import CoreLocation
import SwiftUI

private let debugLogPath = "/Users/jackiez/Documents/GitHub/whatstheuv/whatstheuv/.cursor/debug-fa2560.log"

private func debugLog(location: String, message: String, data: [String: Any], hypothesisId: String) {
    let payload: [String: Any] = [
        "sessionId": "fa2560",
        "location": location,
        "message": message,
        "data": data,
        "timestamp": Int(Date().timeIntervalSince1970 * 1000),
        "hypothesisId": hypothesisId
    ]
    guard let json = try? JSONSerialization.data(withJSONObject: payload),
          let line = String(data: json, encoding: .utf8) else { return }
    let logLine = line + "\n"
    if !FileManager.default.fileExists(atPath: debugLogPath) {
        try? logLine.write(toFile: debugLogPath, atomically: false, encoding: .utf8)
        return
    }
    guard let handle = FileHandle(forWritingAtPath: debugLogPath) else { return }
    defer { try? handle.close() }
    handle.seekToEndOfFile()
    handle.write(Data(logLine.utf8))
}

@Observable
final class LocationManager: NSObject {
    private let manager = CLLocationManager()

    var location: CLLocation?
    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var lastError: Error?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authorizationStatus = manager.authorizationStatus
    }

    func requestWhenInUse() {
        // #region agent log
        debugLog(location: "LocationManager.swift:requestWhenInUse", message: "requestWhenInUse called", data: ["authorizationStatus": "\(authorizationStatus.rawValue)"], hypothesisId: "H5")
        // #endregion
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation() {
        lastError = nil
        // #region agent log
        debugLog(location: "LocationManager.swift:requestLocation", message: "requestLocation called", data: ["authorizationStatus": "\(authorizationStatus.rawValue)"], hypothesisId: "H2")
        // #endregion
        manager.requestLocation()
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // #region agent log
        if let loc = locations.last {
            debugLog(location: "LocationManager.swift:didUpdateLocations", message: "location update", data: ["lat": loc.coordinate.latitude, "lon": loc.coordinate.longitude], hypothesisId: "H4")
        }
        // #endregion
        Task { @MainActor in
            location = locations.last
            lastError = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // #region agent log
        let ns = error as NSError
        debugLog(location: "LocationManager.swift:didFailWithError", message: "location failed", data: ["domain": ns.domain, "code": ns.code, "description": error.localizedDescription], hypothesisId: "H1")
        // #endregion
        Task { @MainActor in
            lastError = error
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            authorizationStatus = manager.authorizationStatus
            // #region agent log
            debugLog(location: "LocationManager.swift:locationManagerDidChangeAuthorization", message: "authorization changed", data: ["status": "\(authorizationStatus.rawValue)"], hypothesisId: "H3")
            // #endregion
            #if os(iOS)
            if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
                manager.requestLocation()
            }
            #elseif os(macOS)
            if authorizationStatus == .authorized {
                manager.requestLocation()
            }
            #endif
        }
    }
}
