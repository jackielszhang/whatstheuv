//
//  UVModel.swift
//  whatstheuv
//
//  Created by Jackie Zhang on 2026/02/27.
//

import Foundation

// MARK: - API response (currentuvindex.com)

struct UVAPIResponse: Codable {
    let ok: Bool
    let latitude: Double?
    let longitude: Double?
    let now: UVNow?
    let forecast: [UVForecastEntry]?
    let message: String?
}

struct UVNow: Codable {
    let time: String
    let uvi: Double
}

struct UVForecastEntry: Codable, Equatable {
    let time: String
    let uvi: Double
}

// MARK: - App model (UI + shared store)

enum UVTrend: String, Codable {
    case up
    case down
    case stable
}

struct UVSnapshot: Codable, Equatable {
    let currentUVI: Double
    let trend: UVTrend
    /// UV index predicted for the next hour (from forecast); nil when no forecast.
    let nextHourUVI: Double?
    /// Hourly forecast points for trend graph (e.g. next 8 hours).
    let forecast: [UVForecastEntry]?
    let timestamp: Date
    let latitude: Double
    let longitude: Double
}

// MARK: - UV category for UI (matches common scale: 6 = Moderate, 7 = High)

enum UVCategory: String {
    case low = "Low"
    case moderate = "Moderate"
    case high = "High"
    case veryHigh = "Very High"

    static func from(uvi: Double) -> UVCategory {
        switch uvi {
        case ..<3: return .low
        case ..<7: return .moderate
        case ..<10: return .high
        default: return .veryHigh
        }
    }

    /// Bar fill ratio 0...1 for a 0–11 scale
    static func barProgress(uvi: Double) -> Double {
        min(1, max(0, uvi / 11))
    }
}
