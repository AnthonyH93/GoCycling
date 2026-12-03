//
//  CategoryDetailView.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import SwiftUI
import CoreData
import CoreLocation
import Charts

struct CategoryDetailView: View {
    let categoryName: String

    @EnvironmentObject var preferences: Preferences

    // Newest first. Updates by itself when rides are added, edited or synced
    @FetchRequest var bikeRides: FetchedResults<BikeRide>

    @State private var hasAppeared = false

    let telemetryManager = TelemetryManager.sharedTelemetryManager
    let telemetryTab = TelemetryTab.History

    init(categoryName: String) {
        self.categoryName = categoryName
        let request: NSFetchRequest<BikeRide> = BikeRide.fetchRequest()
        request.predicate = NSPredicate(format: "cyclingRouteName == %@", categoryName)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \BikeRide.cyclingStartTime, ascending: false)]
        _bikeRides = FetchRequest<BikeRide>(fetchRequest: request)
    }

    private var themeColor: Color {
        Color(UserPreferences.convertColourChoiceToUIColor(colour: preferences.colourChoiceConverted))
    }

    var body: some View {
        let rides = Array(bikeRides)
        let stats = rides.map { CategoryRide($0) }
        let summary = CategorySummary.summary(name: categoryName, rides: stats)
        let bests = CategoryPersonalBests(rides: stats)

        return Group {
            if (rides.isEmpty) {
                VStack {
                    Spacer()
                    Text("There are no rides in this category.")
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }
            else {
                List {
                    summarySection(summary)
                    personalBestsSection(rides: rides, stats: stats, bests: bests)
                    trendSection(rides: rides, stats: stats)
                    Section(header: Text("Rides")) {
                        ForEach(rides) { bikeRide in
                            NavigationLink(destination: rideDestination(bikeRide)) {
                                BikeRideRowView(bikeRide: bikeRide)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationBarTitle(categoryName, displayMode: .inline)
        .onAppear {
            // onAppear also fires when returning from a ride, so only count the first appearance
            if (!hasAppeared) {
                hasAppeared = true
                telemetryManager.sendCyclingSignal(tab: telemetryTab, action: TelemetryCyclingAction.OpenCategoryDetail)
            }
        }
    }

    // MARK: Sections

    private func summarySection(_ summary: CategorySummary) -> some View {
        Section(header: Text("Summary")) {
            CategoryDetailRow(title: "Rides", value: "\(summary.rideCount)")
            CategoryDetailRow(title: "Total Distance", value: MetricsFormatting.formatDistance(distance: summary.totalDistance, usingMetric: preferences.usingMetric))
            CategoryDetailRow(title: "Total Time", value: MetricsFormatting.formatTime(time: summary.totalTime))
            if let first = summary.firstRideDate {
                CategoryDetailRow(title: "First Ride", value: MetricsFormatting.formatDate(date: first))
            }
            if let last = summary.lastRideDate {
                CategoryDetailRow(title: "Last Ride", value: MetricsFormatting.formatDate(date: last))
            }
        }
    }

    private func personalBestsSection(rides: [BikeRide], stats: [CategoryRide], bests: CategoryPersonalBests) -> some View {
        Section(header: Text("Personal Bests"), footer: fastestTimeFooter(stats: stats)) {
            if let index = bests.fastestTimeIndex {
                personalBestRow(title: "Fastest Time", value: MetricsFormatting.formatTime(time: rides[index].cyclingTime), bikeRide: rides[index])
            }
            if let index = bests.fastestAverageSpeedIndex {
                personalBestRow(title: "Fastest Average Speed", value: MetricsFormatting.formatAverageSpeed(speedMetresPerSecond: rides[index].resolvedAverageSpeed, usingMetric: preferences.usingMetric), bikeRide: rides[index])
            }
            if let index = bests.longestDistanceIndex {
                personalBestRow(title: "Longest Distance", value: MetricsFormatting.formatDistance(distance: rides[index].cyclingDistance, usingMetric: preferences.usingMetric), bikeRide: rides[index])
            }
        }
    }

    private func fastestTimeFooter(stats: [CategoryRide]) -> some View {
        Group {
            if let median = CategoryPersonalBests.medianDistance(of: stats) {
                Text("Fastest time only counts rides within \(Int(CategoryPersonalBests.fastestTimeDistanceTolerance * 100))% of this category's usual distance of \(MetricsFormatting.formatDistance(distance: median, usingMetric: preferences.usingMetric)).")
            }
        }
    }

    private func personalBestRow(title: String, value: String, bikeRide: BikeRide) -> some View {
        NavigationLink(destination: rideDestination(bikeRide)) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                    Spacer()
                    Text(value)
                        .font(.headline)
                }
                Text(MetricsFormatting.formatDate(date: bikeRide.cyclingStartTime))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder
    private func trendSection(rides: [BikeRide], stats: [CategoryRide]) -> some View {
        if #available(iOS 16, *) {
            let points = rides
                .filter { $0.resolvedAverageSpeed > 0 }
                .map { CategorySpeedPoint(date: $0.cyclingStartTime, speed: $0.resolvedAverageSpeed) }
            Section(header: Text("Average Speed Trend")) {
                if (points.count >= 2) {
                    CategorySpeedTrendChart(points: points, themeColor: themeColor, usingMetric: preferences.usingMetric)
                        .padding(.vertical, 8)
                }
                else {
                    Text("Ride this category again to see your trend.")
                        .foregroundColor(.secondary)
                }
            }
        }
        else if let comparison = CategorySpeedComparison(rides: stats) {
            Section(header: Text("Average Speed Trend")) {
                CategoryDetailRow(title: comparison.recentRideCount == 1 ? "Last Ride" : "Last \(comparison.recentRideCount) Rides", value: MetricsFormatting.formatAverageSpeed(speedMetresPerSecond: comparison.recentAverageSpeed, usingMetric: preferences.usingMetric))
                CategoryDetailRow(title: "All Rides", value: MetricsFormatting.formatAverageSpeed(speedMetresPerSecond: comparison.overallAverageSpeed, usingMetric: preferences.usingMetric))
            }
        }
    }

    private func rideDestination(_ bikeRide: BikeRide) -> some View {
        SingleBikeRideView(bikeRide: bikeRide, navigationTitle: MetricsFormatting.formatDateAndTime(date: bikeRide.cyclingStartTime))
    }
}

private struct CategoryDetailRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .font(.headline)
        }
    }
}

struct CategorySpeedPoint: Identifiable {
    let date: Date
    let speed: CLLocationSpeed
    // Two rides can share a start time (for example duplicate imports), so the date isn't a unique identity
    let id = UUID()
}

// Average speed of each ride in a category over time
@available(iOS 16, *)
struct CategorySpeedTrendChart: View {
    let points: [CategorySpeedPoint]
    let themeColor: Color
    let usingMetric: Bool

    private func displaySpeed(_ speed: CLLocationSpeed) -> Double {
        usingMetric ? speed * 3.6 : speed * 2.23694
    }

    // Draw every dot only while there's room for them to read as separate points
    private var showPointMarks: Bool { points.count <= 30 }

    var body: some View {
        Chart(points) { point in
            LineMark(
                x: .value("Date", point.date),
                y: .value("Average Speed", displaySpeed(point.speed))
            )
            .interpolationMethod(.monotone)
            .foregroundStyle(themeColor)
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

            if showPointMarks {
                PointMark(
                    x: .value("Date", point.date),
                    y: .value("Average Speed", displaySpeed(point.speed))
                )
                .foregroundStyle(themeColor)
                .symbolSize(40)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
        .chartYAxisLabel(MetricsFormatting.getSpeedUnits(usingMetric: usingMetric), position: .topLeading)
        .frame(height: 200)
        .accessibilityLabel("Average speed of each ride over time")
    }
}
