//
//  CyclingChartsView.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-08-31.
//

import SwiftUI
import CoreData

// MARK: - Section container (shown inside StatisticsView's Form)

struct CyclingChartsView: View {
    var body: some View {
        Section(header: Text(RecordsFormatting.headerStrings[1]), footer: Text(RecordsFormatting.footerStrings[0])) {
            ChartRows()
        }
    }
}

// MARK: - Rows

private struct ChartRows: View {
    var body: some View {
        NavigationLink(destination: CyclingChartsDetailView()) {
            CyclingChartsMiniCard()
        }
        #if DEBUG
        // For the App Store screenshot UI tests; not in release builds
        .accessibilityIdentifier("Cycling Charts Card")
        #endif
        NavigationLink(destination: ActivityHeatmapDetailView()) {
            HeatmapMiniCard()
        }
        #if DEBUG
        // For the App Store screenshot UI tests; not in release builds
        .accessibilityIdentifier("Activity Heatmap Card")
        #endif
    }
}

// MARK: - Mini cards

private struct CyclingChartsMiniCard: View {
    @AppStorage("lastChartPeriod") private var lastChartPeriodRaw: Int = ChartPeriod.oneWeek.rawValue
    @StateObject private var loader = ChartMiniCardLoader()
    @EnvironmentObject var preferences: Preferences

    var period: ChartPeriod { ChartPeriod(rawValue: lastChartPeriodRaw) ?? .oneWeek }

    var themeColor: Color {
        Color(UserPreferences.convertColourChoiceToUIColor(colour: preferences.colourChoiceConverted))
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Cycling Charts")
                    .font(.headline)
                    .foregroundColor(themeColor)
                Spacer()
                Text(period.label)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(.systemGray5)))
            }
            HStack {
                Text("Distance")
                Spacer()
                Text(MetricsFormatting.formatDistance(distance: loader.totalDistance, usingMetric: preferences.usingMetric))
                    .bold()
                Text(loader.changeString(for: loader.distanceChangePct))
                    .bold()
                    .foregroundColor(loader.distanceChangePct >= 0 ? .green : .red)
            }
            HStack {
                Text("Elevation")
                Spacer()
                Text(MetricsFormatting.formatElevationWithoutUnits(elevation: loader.totalElevationGain, usingMetric: preferences.usingMetric) + " " + MetricsFormatting.getElevationUnits(usingMetric: preferences.usingMetric))
                    .bold()
                Text(loader.changeString(for: loader.elevationChangePct))
                    .bold()
                    .foregroundColor(loader.elevationChangePct >= 0 ? .green : .red)
            }
            HStack {
                Text("Time")
                Spacer()
                Text(MetricsFormatting.formatTime(time: loader.totalTime))
                    .bold()
                Text(loader.changeString(for: loader.timeChangePct))
                    .bold()
                    .foregroundColor(loader.timeChangePct >= 0 ? .green : .red)
            }
            HStack {
                Text("Rides")
                Spacer()
                Text("\(loader.totalRoutes)")
                    .bold()
                Text(loader.changeString(for: loader.routesChangePct))
                    .bold()
                    .foregroundColor(loader.routesChangePct >= 0 ? .green : .red)
            }
        }
        .onAppear { loader.load(period: period) }
        .onChange(of: lastChartPeriodRaw) { _ in loader.load(period: period) }
    }
}

private class ChartMiniCardLoader: ObservableObject {
    @Published var totalDistance: Double = 0
    @Published var totalTime: Double = 0
    @Published var totalElevationGain: Double = 0
    @Published var distanceChangePct: Double = 0
    @Published var timeChangePct: Double = 0
    @Published var routesChangePct: Double = 0
    @Published var elevationChangePct: Double = 0
    @Published var totalRoutes: Int = 0

    func changeString(for pct: Double) -> String {
        let rounded = Int(round(pct))
        if rounded == 0 { return "0%" }
        let sym = rounded > 0 ? "↑" : "↓"
        let mag = abs(rounded) < 999 ? "\(abs(rounded))" : ">999"
        return "\(sym)\(mag)%"
    }

    func load(period: ChartPeriod) {
        let vm = StatisticsChartsViewModel(period: period)
        totalDistance      = vm.totalCurrentDistance
        totalTime          = vm.totalCurrentTime
        totalElevationGain = vm.totalCurrentElevationGain
        totalRoutes         = vm.totalCurrentRoutes
        distanceChangePct   = vm.distanceChangePct
        timeChangePct       = vm.timeChangePct
        elevationChangePct  = vm.elevationChangePct
        let prev = vm.totalPreviousRoutes
        routesChangePct = prev > 0
            ? Double(vm.totalCurrentRoutes - prev) / Double(prev) * 100
            : (vm.totalCurrentRoutes > 0 ? 100 : 0)
    }
}

private struct HeatmapMiniCard: View {
    @StateObject private var loader = HeatmapMiniCardLoader()
    @EnvironmentObject var preferences: Preferences

    var themeColor: Color {
        Color(UserPreferences.convertColourChoiceToUIColor(colour: preferences.colourChoiceConverted))
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Activity Heatmap")
                    .font(.headline)
                    .foregroundColor(themeColor)
                Spacer()
            }
            HStack {
                Text("This year")
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(loader.yearlyRideCount) \(loader.yearlyRideCount == 1 ? "ride" : "rides")")
                    .bold()
            }
        }
        .onAppear { loader.load() }
    }
}

private class HeatmapMiniCardLoader: ObservableObject {
    @Published var yearlyRideCount: Int = 0

    func load() {
        let vm = StatisticsChartsViewModel(period: .yearToDate)
        yearlyRideCount = vm.totalCurrentRoutes
    }
}
