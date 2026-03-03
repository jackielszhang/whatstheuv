//
//  UVService.swift
//  whatstheuv
//
//  Created by Jackie Zhang on 2026/02/27.
//

import Foundation

enum UVServiceError: Error {
    case invalidURL
    case networkError(Error)
    case apiError(message: String)
    case noData
    case decodingError(Error)
}

struct UVService {
    private static let baseURL = "https://currentuvindex.com/api/v1/uvi"

    static func fetch(latitude: Double, longitude: Double) async throws -> UVSnapshot {
        var components = URLComponents(string: baseURL)
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
        ]
        guard let url = components?.url else { throw UVServiceError.invalidURL }

        let data: Data
        do {
            let (responseData, urlResponse) = try await URLSession.shared.data(from: url)
            guard let http = urlResponse as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode) else {
                throw UVServiceError.apiError(message: "Bad response")
            }
            data = responseData
        } catch {
            throw UVServiceError.networkError(error)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let response: UVAPIResponse
        do {
            response = try decoder.decode(UVAPIResponse.self, from: data)
        } catch {
            throw UVServiceError.decodingError(error)
        }

        guard response.ok else {
            throw UVServiceError.apiError(message: response.message ?? "Unknown error")
        }
        guard let now = response.now else {
            throw UVServiceError.noData
        }

        let trend: UVTrend
        var nextHourUVI: Double?
        var forecast: [UVForecastEntry]?
        if let frc = response.forecast, !frc.isEmpty {
            if let first = frc.first {
                if first.uvi > now.uvi { trend = .up }
                else if first.uvi < now.uvi { trend = .down }
                else { trend = .stable }
                nextHourUVI = first.uvi
            } else {
                trend = .stable
                nextHourUVI = nil
            }
            // Use up to 8 points for the trend graph
            forecast = Array(frc.prefix(8))
        } else {
            trend = .stable
            nextHourUVI = nil
            forecast = nil
        }

        let timestamp: Date
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = formatter.date(from: now.time) {
            timestamp = parsed
        } else {
            formatter.formatOptions = [.withInternetDateTime]
            timestamp = formatter.date(from: now.time) ?? Date()
        }

        return UVSnapshot(
            currentUVI: now.uvi,
            trend: trend,
            nextHourUVI: nextHourUVI,
            forecast: forecast,
            timestamp: timestamp,
            latitude: response.latitude ?? latitude,
            longitude: response.longitude ?? longitude
        )
    }
}
