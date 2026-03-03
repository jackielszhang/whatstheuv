//
//  WhatstheuvWidget.swift
//  WhatstheuvWidget
//
//  Created by Jackie Zhang on 2026/02/27.
//

import SwiftUI
import WidgetKit

private let appGroupID = "group.com.jackie.whatstheuv"

private let uvPlistFileName = "uv.plist"

// MARK: - UV category (mirrors app scale: 6 = Moderate, 7 = High)

private enum WidgetUVCategory: String {
    case low = "Low"
    case moderate = "Moderate"
    case high = "High"
    case veryHigh = "Very High"

    static func from(uvi: Double) -> WidgetUVCategory {
        switch uvi {
        case ..<3: return .low
        case ..<7: return .moderate
        case ..<10: return .high
        default: return .veryHigh
        }
    }

    static func barProgress(uvi: Double) -> Double {
        min(1, max(0, uvi / 11))
    }
}

private enum WidgetUVDesign {
    enum Dark {
        static let background = Color.black
        static let cardBackground = Color(white: 0.11)
        static let textPrimary = Color.white
        static let textSecondary = Color(white: 0.6)
        static let barFill = Color(red: 0.72, green: 0.68, blue: 0.35)
        static let barTrack = Color(white: 0.18)
        static let trendLine = Color.white
        static let categoryLabel = Color(red: 0.9, green: 0.85, blue: 0.5)
    }
    enum Light {
        static let background = Color(white: 0.96)
        static let cardBackground = Color.white
        static let textPrimary = Color(white: 0.12)
        static let textSecondary = Color(white: 0.4)
        static let barFill = Color(red: 0.72, green: 0.68, blue: 0.35)
        static let barTrack = Color(white: 0.85)
        static let trendLine = Color(white: 0.2)
        static let categoryLabel = Color(red: 0.45, green: 0.42, blue: 0.22)
    }
    static let cardCornerRadius: CGFloat = 16
}

private struct UVWidgetEntry: TimelineEntry {
    let date: Date
    let uvi: Double
    let trend: String // "up", "down", "stable"
    let nextHourUVI: Double?
    let hasData: Bool
}

private struct UVWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> UVWidgetEntry {
        UVWidgetEntry(date: Date(), uvi: 0, trend: "stable", nextHourUVI: nil, hasData: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (UVWidgetEntry) -> Void) {
        let entry = loadEntry()
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UVWidgetEntry>) -> Void) {
        let entry = loadEntry()
        // Refresh in 30 min when UV > 1 so widget stays current; when UV ≤ 1 still refresh periodically so we catch sunrise
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(30 * 60)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry() -> UVWidgetEntry {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return UVWidgetEntry(date: Date(), uvi: 0, trend: "stable", nextHourUVI: nil, hasData: false)
        }
        let url = container.appendingPathComponent(uvPlistFileName)
        guard let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              dict["hasUVData"] as? Bool == true else {
            return UVWidgetEntry(date: Date(), uvi: 0, trend: "stable", nextHourUVI: nil, hasData: false)
        }
        let uvi = dict["currentUVI"] as? Double ?? 0
        let trendRaw = dict["trendRaw"] as? String ?? "stable"
        let nextHourUVI = dict["nextHourUVI"] as? Double
        return UVWidgetEntry(
            date: Date(),
            uvi: uvi,
            trend: trendRaw,
            nextHourUVI: nextHourUVI,
            hasData: true
        )
    }
}

private struct UVWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    var entry: UVWidgetEntry

    private var d: (background: Color, cardBackground: Color, textPrimary: Color, textSecondary: Color, barFill: Color, barTrack: Color, trendLine: Color, categoryLabel: Color) {
        colorScheme == .dark
            ? (WidgetUVDesign.Dark.background, WidgetUVDesign.Dark.cardBackground, WidgetUVDesign.Dark.textPrimary, WidgetUVDesign.Dark.textSecondary, WidgetUVDesign.Dark.barFill, WidgetUVDesign.Dark.barTrack, WidgetUVDesign.Dark.trendLine, WidgetUVDesign.Dark.categoryLabel)
            : (WidgetUVDesign.Light.background, WidgetUVDesign.Light.cardBackground, WidgetUVDesign.Light.textPrimary, WidgetUVDesign.Light.textSecondary, WidgetUVDesign.Light.barFill, WidgetUVDesign.Light.barTrack, WidgetUVDesign.Light.trendLine, WidgetUVDesign.Light.categoryLabel)
    }

    var body: some View {
        Group {
            switch family {
            case .systemMedium, .systemLarge:
                mediumOrLargeView
            #if !os(macOS)
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular, .accessoryInline:
                accessoryRectangularView
            #endif
            default:
                smallView
            }
        }
        .containerBackground(d.background, for: .widget)
    }

    private func formatUVIValue(_ uvi: Double) -> String {
        if uvi.truncatingRemainder(dividingBy: 1) == 0 { return String(Int(uvi)) }
        return String(format: "%.1f", uvi)
    }

    private func trendPath(trend: String) -> Path {
        Path { p in
            let w: CGFloat = 80
            let h: CGFloat = 20
            p.move(to: CGPoint(x: 0, y: h / 2))
            switch trend {
            case "up": p.addQuadCurve(to: CGPoint(x: w, y: 2), control: CGPoint(x: w / 2, y: h + 2))
            case "down": p.addQuadCurve(to: CGPoint(x: w, y: h - 2), control: CGPoint(x: w / 2, y: -2))
            default: p.addLine(to: CGPoint(x: w, y: h / 2))
            }
        }
    }

    // MARK: - Small (systemSmall) – same layout as medium/large: left text, right graph, no card, no bar
    private var smallView: some View {
        Group {
            if entry.hasData && entry.uvi > 1 {
                smallContentView
            } else {
                placeholderSmallView
            }
        }
    }

    /// Small: left = header + value + Next row; right = trend graph. No card, no progress bar.
    private var smallContentView: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(d.textSecondary)
                }
                Text(formatUVIValue(entry.uvi))
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(d.textPrimary)
                HStack(spacing: 4) {
                    if let next = entry.nextHourUVI {
                        Text(formatUVIValue(next))
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(d.textPrimary)
                    } else {
                        Text("—")
                            .font(.caption2)
                            .foregroundStyle(d.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            smallWidgetTrendGraph
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    /// Small trend graph for systemSmall widget – right side, same style as medium/large.
    private var smallWidgetTrendGraph: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let points = smallWidgetGraphPoints()
            let linePath = smallWidgetLinePath(points: points, width: w, height: h)
            let fillPath = smallWidgetFillPath(points: points, width: w, height: h)
            ZStack(alignment: .bottomLeading) {
                fillPath
                    .fill(
                        LinearGradient(
                            colors: [d.trendLine.opacity(0.25), d.trendLine.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                linePath
                    .stroke(d.trendLine, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(maxWidth: 56)
        .frame(height: 40)
    }

    private func smallWidgetGraphPoints() -> [Double] {
        let cap: Double = 11
        let current = min(entry.uvi, cap) / cap
        guard let next = entry.nextHourUVI else { return [current] }
        return [current, min(next, cap) / cap]
    }

    private func smallWidgetLinePath(points: [Double], width w: CGFloat, height h: CGFloat) -> Path {
        guard points.count >= 2 else {
            if let y = points.first {
                let yCoord = h * (1 - CGFloat(y))
                return Path { p in
                    p.move(to: CGPoint(x: 0, y: yCoord))
                    p.addLine(to: CGPoint(x: w, y: yCoord))
                }
            }
            return Path()
        }
        let y0 = h * (1 - CGFloat(points[0]))
        let y1 = h * (1 - CGFloat(points[1]))
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y0))
        switch entry.trend {
        case "up":
            let cpy = min(y0, y1) - 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: max(2, cpy)))
        case "down":
            let cpy = max(y0, y1) + 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: min(h - 2, cpy)))
        default:
            path.addLine(to: CGPoint(x: w, y: y1))
        }
        return path
    }

    private func smallWidgetFillPath(points: [Double], width w: CGFloat, height h: CGFloat) -> Path {
        guard points.count >= 2 else { return Path() }
        let y0 = h * (1 - CGFloat(points[0]))
        let y1 = h * (1 - CGFloat(points[1]))
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y0))
        switch entry.trend {
        case "up":
            let cpy = min(y0, y1) - 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: max(2, cpy)))
        case "down":
            let cpy = max(y0, y1) + 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: min(h - 2, cpy)))
        default:
            path.addLine(to: CGPoint(x: w, y: y1))
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
        return path
    }

    private var placeholderSmallView: some View {
        VStack(alignment: .leading, spacing: 4) {
            if entry.hasData && entry.uvi <= 1 {
                Text("Night")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundStyle(d.textPrimary)
                Text("UV ≤ 1")
                    .font(.caption)
                    .foregroundStyle(d.textSecondary)
            } else {
                Text("--")
                    .font(.title2)
                    .foregroundStyle(d.textSecondary)
                Text("Open app for UV")
                    .font(.caption)
                    .foregroundStyle(d.textSecondary.opacity(0.8))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Medium / Large – simple layout, graph on the right (no nested container)
    private var mediumOrLargeView: some View {
        Group {
            if entry.hasData && entry.uvi > 1 {
                mediumLargeContentView
            } else {
                mediumLargePlaceholderView
            }
        }
    }

    /// Medium/Large: left = header + value + next hour; right = smooth trend graph. No card.
    private var mediumLargeContentView: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(d.textSecondary)
                    Text("UV Index")
                        .font(.subheadline)
                        .foregroundStyle(d.textSecondary)
                }
                Text(formatUVIValue(entry.uvi))
                    .font(.system(size: family == .systemLarge ? 40 : 34, weight: .bold))
                    .foregroundStyle(d.textPrimary)
                HStack(spacing: 6) {
                    Text("Next")
                        .font(.caption)
                        .foregroundStyle(d.textSecondary)
                    if let next = entry.nextHourUVI {
                        Text(formatUVIValue(next))
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(d.textPrimary)
                    } else {
                        Text("—")
                            .font(.subheadline)
                            .foregroundStyle(d.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            mediumLargeTrendGraph
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    /// Smooth trend graph for medium/large widget – right side, gradient fill under curve.
    private var mediumLargeTrendGraph: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let points = mediumLargeGraphPoints()
            let linePath = mediumLargeLinePath(points: points, width: w, height: h)
            let fillPath = mediumLargeFillPath(points: points, width: w, height: h)
            ZStack(alignment: .bottomLeading) {
                fillPath
                    .fill(
                        LinearGradient(
                            colors: [d.trendLine.opacity(0.25), d.trendLine.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                linePath
                    .stroke(d.trendLine, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(maxWidth: 120)
        .frame(height: 52)
    }

    private func mediumLargeGraphPoints() -> [Double] {
        let cap: Double = 11
        let current = min(entry.uvi, cap) / cap
        guard let next = entry.nextHourUVI else { return [current] }
        return [current, min(next, cap) / cap]
    }

    private func mediumLargeLinePath(points: [Double], width w: CGFloat, height h: CGFloat) -> Path {
        guard points.count >= 2 else {
            if let y = points.first {
                let yCoord = h * (1 - CGFloat(y))
                return Path { p in
                    p.move(to: CGPoint(x: 0, y: yCoord))
                    p.addLine(to: CGPoint(x: w, y: yCoord))
                }
            }
            return Path()
        }
        let y0 = h * (1 - CGFloat(points[0]))
        let y1 = h * (1 - CGFloat(points[1]))
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y0))
        switch entry.trend {
        case "up":
            let cpy = min(y0, y1) - 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: max(2, cpy)))
        case "down":
            let cpy = max(y0, y1) + 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: min(h - 2, cpy)))
        default:
            path.addLine(to: CGPoint(x: w, y: y1))
        }
        return path
    }

    private func mediumLargeFillPath(points: [Double], width w: CGFloat, height h: CGFloat) -> Path {
        guard points.count >= 2 else { return Path() }
        let y0 = h * (1 - CGFloat(points[0]))
        let y1 = h * (1 - CGFloat(points[1]))
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y0))
        switch entry.trend {
        case "up":
            let cpy = min(y0, y1) - 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: max(2, cpy)))
        case "down":
            let cpy = max(y0, y1) + 0.2 * h
            path.addQuadCurve(to: CGPoint(x: w, y: y1), control: CGPoint(x: w / 2, y: min(h - 2, cpy)))
        default:
            path.addLine(to: CGPoint(x: w, y: y1))
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
        return path
    }

    private var mediumLargePlaceholderView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if entry.hasData && entry.uvi <= 1 {
                Text("It's night time")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(d.textPrimary)
                Text("UV is 1 or below")
                    .font(.caption)
                    .foregroundStyle(d.textSecondary)
            } else {
                Text("--")
                    .font(.title2)
                    .foregroundStyle(d.textSecondary)
                Text("Open app for UV")
                    .font(.caption)
                    .foregroundStyle(d.textSecondary.opacity(0.8))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Accessory circular (Lock Screen) – dark
    private var accessoryCircularView: some View {
        ZStack {
            if entry.hasData && entry.uvi > 1 {
                Text(formatUVIValue(entry.uvi))
                    .font(.headline)
                    .foregroundStyle(d.textPrimary)
            } else {
                Text("--")
                    .font(.headline)
                    .foregroundStyle(d.textSecondary)
            }
        }
    }

    // MARK: - Accessory rectangular / inline – dark
    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            if entry.hasData {
                if entry.uvi > 1 {
                    Text(formatUVIValue(entry.uvi))
                        .font(.headline)
                        .foregroundStyle(d.textPrimary)
                    Text(trendLabel)
                        .font(.caption2)
                        .foregroundStyle(d.textSecondary)
                } else {
                    Text("Night")
                        .font(.headline)
                        .foregroundStyle(d.textPrimary)
                    Text("UV ≤ 1")
                        .font(.caption2)
                        .foregroundStyle(d.textSecondary)
                }
            } else {
                Text("--")
                    .font(.headline)
                    .foregroundStyle(d.textSecondary)
                Text("Open app")
                    .font(.caption2)
                    .foregroundStyle(d.textSecondary.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var trendLabel: String {
        let indexStr: String
        if let next = entry.nextHourUVI {
            indexStr = next.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(next)) : String(format: "%.1f", next)
        } else {
            indexStr = ""
        }
        switch entry.trend {
        case "up": return indexStr.isEmpty ? "↑ Next" : "↑ \(indexStr)"
        case "down": return indexStr.isEmpty ? "↓ Next" : "↓ \(indexStr)"
        default: return indexStr.isEmpty ? "→ Next" : "→ \(indexStr)"
        }
    }
}

struct WhatstheuvWidget: Widget {
    let kind: String = "WhatstheuvWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: UVWidgetProvider()) { entry in
            UVWidgetView(entry: entry)
        }
        .configurationDisplayName("What's the UV")
        .description("Shows UV index at your location.")
        #if os(macOS)
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        #else
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #endif
    }
}

#Preview(as: .systemSmall) {
    WhatstheuvWidget()
} timeline: {
    UVWidgetEntry(date: Date(), uvi: 4.2, trend: "up", nextHourUVI: 5.5, hasData: true)
}

#Preview("Medium - like screenshot", as: .systemMedium) {
    WhatstheuvWidget()
} timeline: {
    UVWidgetEntry(date: Date(), uvi: 1.7, trend: "up", nextHourUVI: 3.1, hasData: true)
}
