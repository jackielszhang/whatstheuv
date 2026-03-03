//
//  SharedUVStore.swift
//  whatstheuv
//
//  Created by Jackie Zhang on 2026/02/27.
//

import Foundation
import WidgetKit

enum SharedUVStore {
    static let appGroupID = "group.com.jackie.whatstheuv"

    /// Shared data is stored in a plist file in the app group container to avoid
    /// UserDefaults/cfprefsd and the "kCFPreferencesAnyUser with a container" warning.
    private static let fileName = "uv.plist"

    private static var fileURL: URL? {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return nil }
        return container.appendingPathComponent(fileName)
    }

    static func save(_ snapshot: UVSnapshot) {
        guard let url = fileURL else { return }
        var dict: [String: Any] = [
            "hasUVData": true,
            "currentUVI": snapshot.currentUVI,
            "trendRaw": snapshot.trend.rawValue,
            "timestamp": snapshot.timestamp,
            "latitude": snapshot.latitude,
            "longitude": snapshot.longitude
        ]
        if let next = snapshot.nextHourUVI {
            dict["nextHourUVI"] = next
        }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0) else { return }
        try? data.write(to: url)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func load() -> UVSnapshot? {
        guard let url = fileURL else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              dict["hasUVData"] as? Bool == true else { return nil }
        let uvi = dict["currentUVI"] as? Double ?? 0
        let trendRaw = dict["trendRaw"] as? String ?? UVTrend.stable.rawValue
        let trend = UVTrend(rawValue: trendRaw) ?? .stable
        let nextHourUVI = dict["nextHourUVI"] as? Double
        let timestamp = dict["timestamp"] as? Date ?? Date()
        let lat = dict["latitude"] as? Double ?? 0
        let lon = dict["longitude"] as? Double ?? 0
        return UVSnapshot(
            currentUVI: uvi,
            trend: trend,
            nextHourUVI: nextHourUVI,
            forecast: nil,
            timestamp: timestamp,
            latitude: lat,
            longitude: lon
        )
    }
}
