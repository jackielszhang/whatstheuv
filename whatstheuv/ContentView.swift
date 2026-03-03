//
//  ContentView.swift
//  whatstheuv
//
//  Created by Jackie Zhang on 2026/02/27.
//

import SwiftUI
internal import CoreLocation
internal import Combine

// MARK: - Design tokens (dark + light for system appearance)

private enum UVDesign {
    enum Dark {
        static let background = Color.black
        static let cardBackground = Color(white: 0.11)
        static let textPrimary = Color.white
        static let textSecondary = Color(white: 0.6)
        static let barFill = Color(red: 0.72, green: 0.68, blue: 0.35) // olive/gold
        static let barTrack = Color(white: 0.18)
        static let trendLine = Color.white
        static let categoryLabel = Color(red: 0.9, green: 0.85, blue: 0.5)
    }
    enum Light {
        static let background = Color(white: 0.96)
        static let cardBackground = Color.white
        static let textPrimary = Color(white: 0.12)
        static let textSecondary = Color(white: 0.4)
        static let barFill = Color(red: 0.72, green: 0.68, blue: 0.35) // olive/gold
        static let barTrack = Color(white: 0.85)
        static let trendLine = Color(white: 0.2)
        static let categoryLabel = Color(red: 0.45, green: 0.42, blue: 0.22)
    }
    static let cardCornerRadius: CGFloat = 20
}

struct ContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var locationManager = LocationManager()
    @State private var snapshot: UVSnapshot?
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var design: (background: Color, cardBackground: Color, textPrimary: Color, textSecondary: Color, barFill: Color, barTrack: Color, trendLine: Color, categoryLabel: Color) {
        colorScheme == .dark
            ? (UVDesign.Dark.background, UVDesign.Dark.cardBackground, UVDesign.Dark.textPrimary, UVDesign.Dark.textSecondary, UVDesign.Dark.barFill, UVDesign.Dark.barTrack, UVDesign.Dark.trendLine, UVDesign.Dark.categoryLabel)
            : (UVDesign.Light.background, UVDesign.Light.cardBackground, UVDesign.Light.textPrimary, UVDesign.Light.textSecondary, UVDesign.Light.barFill, UVDesign.Light.barTrack, UVDesign.Light.trendLine, UVDesign.Light.categoryLabel)
    }

    var body: some View {
        ZStack {
            design.background
                .ignoresSafeArea()

            if isLoading {
                loadingView
            } else if let err = errorMessage {
                errorView(err)
            } else if let snap = snapshot {
                uvCardView(snap)
            } else {
                placeholderView
            }
        }
        .onAppear(perform: handleAppear)
        .onChange(of: locationManager.location) { _, _ in
            fetchUVIfNeeded()
        }
        .onReceive(Timer.publish(every: 30 * 60, on: .main, in: .common).autoconnect()) { _ in
            if (snapshot?.currentUVI ?? 0) > 1 {
                fetchUVIfNeeded()
            }
        }
    }

    // MARK: - Main UV view (simple, no nested container; trend graph on the side)

    private func uvCardView(_ snap: UVSnapshot) -> some View {
        HStack(alignment: .center, spacing: 20) {
            // Left: header + status + detail (match image)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(design.textSecondary)
                    Text("UV Index")
                        .font(.subheadline)
                        .foregroundStyle(design.textSecondary)
                }

                if snap.currentUVI > 1 {
                    Text(formatUVI(snap.currentUVI))
                        .font(.system(size: 42, weight: .bold))
                        .foregroundStyle(design.textPrimary)
                    HStack(spacing: 6) {
                        Text("Next hour")
                            .font(.caption)
                            .foregroundStyle(design.textSecondary)
                        if let next = snap.nextHourUVI {
                            Text(formatUVI(next))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(design.textPrimary)
                            Text(UVCategory.from(uvi: next).rawValue)
                                .font(.caption)
                                .foregroundStyle(design.textSecondary)
                        } else {
                            Text("—")
                                .font(.subheadline)
                                .foregroundStyle(design.textSecondary)
                        }
                    }
                } else {
                    Text("It's night time")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(design.textPrimary)
                    Text("UV is 1 or below")
                        .font(.caption)
                        .foregroundStyle(design.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right: smooth UV trend graph
            uvTrendGraphView(snap)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
    }

    /// Smooth line chart for UV trend (current + forecast). Uses forecast when available; otherwise current + next hour.
    private func uvTrendGraphView(_ snap: UVSnapshot) -> some View {
        let points = uvGraphPoints(snap)
        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let linePath = smoothUVLinePath(points: points, width: w, height: h)
            let fillPath = smoothUVFillPath(points: points, width: w, height: h)
            ZStack(alignment: .bottomLeading) {
                fillPath
                    .fill(
                        LinearGradient(
                            colors: [design.trendLine.opacity(0.35), design.trendLine.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                linePath
                    .stroke(design.trendLine, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: 88, height: 56)
    }

    /// Build [0...1] normalized Y values for graph: current UVI + forecast (capped at 11 for scale).
    private func uvGraphPoints(_ snap: UVSnapshot) -> [Double] {
        let cap: Double = 11
        let current = min(snap.currentUVI, cap)
        if let forecast = snap.forecast, !forecast.isEmpty {
            let values = [current] + forecast.map { min($0.uvi, cap) }
            return values.map { $0 / cap }
        }
        if let next = snap.nextHourUVI {
            return [current / cap, min(next, cap) / cap]
        }
        return [current / cap]
    }

    /// Open path for the trend line (stroke only).
    private func smoothUVLinePath(points: [Double], width w: CGFloat, height h: CGFloat) -> Path {
        guard !points.isEmpty else { return Path() }
        if points.count == 1 {
            let y = h * (1 - CGFloat(points[0]))
            return Path { p in
                p.move(to: CGPoint(x: 0, y: y))
                p.addLine(to: CGPoint(x: w, y: y))
            }
        }
        let stepX = w / CGFloat(points.count - 1)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h * (1 - CGFloat(points[0]))))
        for i in 1 ..< points.count {
            path.addLine(to: CGPoint(x: stepX * CGFloat(i), y: h * (1 - CGFloat(points[i]))))
        }
        return path
    }

    /// Closed path for gradient fill (line + bottom edge).
    private func smoothUVFillPath(points: [Double], width w: CGFloat, height h: CGFloat) -> Path {
        guard points.count >= 2 else { return Path() }
        let stepX = w / CGFloat(points.count - 1)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h * (1 - CGFloat(points[0]))))
        for i in 1 ..< points.count {
            path.addLine(to: CGPoint(x: stepX * CGFloat(i), y: h * (1 - CGFloat(points[i]))))
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
        return path
    }

    private var loadingView: some View {
        VStack(spacing: 10) {
            ProgressView()
                .tint(design.textSecondary)
            Text("Getting UV…")
                .font(.caption)
                .foregroundStyle(design.textSecondary)
        }
        .padding(24)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .multilineTextAlignment(.center)
                .foregroundStyle(design.textSecondary)
        }
        .padding(24)
    }

    private var placeholderView: some View {
        VStack(spacing: 10) {
            Text("--")
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(design.textSecondary)
            Text("Open app and allow location")
                .font(.caption)
                .foregroundStyle(design.textSecondary.opacity(0.8))
        }
        .padding(24)
    }

    private func handleAppear() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUse()
        #if os(iOS)
        case .authorized, .authorizedAlways, .authorizedWhenInUse:
            locationManager.requestLocation()
        #elseif os(macOS)
        case .authorized:
            locationManager.requestLocation()
        #endif
        default:
            errorMessage = "Location access needed for UV at your location."
            return
        }
        if locationManager.location != nil {
            fetchUVIfNeeded()
        }
    }

    private func fetchUVIfNeeded() {
        guard let loc = locationManager.location else {
            if locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted {
                errorMessage = "Location access denied."
            }
            return
        }
        errorMessage = nil
        isLoading = true
        Task {
            do {
                let result = try await UVService.fetch(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
                await MainActor.run {
                    snapshot = result
                    SharedUVStore.save(result)
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                    if let last = SharedUVStore.load() {
                        snapshot = last
                    }
                }
            }
        }
    }

    private func formatUVI(_ uvi: Double) -> String {
        if uvi.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(uvi))
        }
        return String(format: "%.1f", uvi)
    }
}

#Preview {
    ContentView()
}
