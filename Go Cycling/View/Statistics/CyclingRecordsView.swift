//
//  CyclingRecordsView.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-08-30.
//

import SwiftUI

struct CyclingRecordsView: View {
    @EnvironmentObject var preferences: Preferences
    @EnvironmentObject var records: CyclingRecords
    
    var body: some View {
        Section(header: Text(RecordsFormatting.headerStrings[0]), footer: Text(RecordsFormatting.getCyclingRecordsFooterText(usingMetric: preferences.usingMetric))) {
            HStack {
                Text("Single Ride Records")
                    .font(.headline)
                    .foregroundColor(Color(UserPreferences.convertColourChoiceToUIColor(colour: preferences.colourChoiceConverted)))
                Spacer()
            }
            // Each single ride record is its own row so it can open the ride that set it
            singleRideRecordRow(entry: records.rideRecords.longestDistance, recordValue: MetricsFormatting.formatDistance(distance: records.rideRecords.longestDistance?.value ?? 0.0, usingMetric: preferences.usingMetric), recordName: RecordsFormatting.recordsStrings[3])
            singleRideRecordRow(entry: records.rideRecords.longestTime, recordValue: MetricsFormatting.formatTime(time: records.rideRecords.longestTime?.value ?? 0.0), recordName: RecordsFormatting.recordsStrings[4])
            singleRideRecordRow(entry: records.rideRecords.fastestAverageSpeed, recordValue: MetricsFormatting.formatSingleSpeed(speed: records.rideRecords.fastestAverageSpeed?.value ?? 0.0, usingMetric: preferences.usingMetric), recordName: RecordsFormatting.recordsStrings[5])
            VStack {
                HStack {
                    Text("Cumulative Records")
                        .font(.headline)
                        .foregroundColor(Color(UserPreferences.convertColourChoiceToUIColor(colour: preferences.colourChoiceConverted)))
                    Spacer()
                }
                CyclingSingleRecordView(recordValue: MetricsFormatting.formatDistance(distance: records.rideRecords.totalDistance, usingMetric: preferences.usingMetric), recordName: RecordsFormatting.recordsStrings[0], recordDate: nil, firstEntry: true)
                CyclingSingleRecordView(recordValue: MetricsFormatting.formatTime(time: records.rideRecords.totalTime), recordName: RecordsFormatting.recordsStrings[1], recordDate: nil, firstEntry: false)
                CyclingSingleRecordView(recordValue: "\(records.rideRecords.totalRides)", recordName: RecordsFormatting.recordsStrings[2], recordDate: nil, firstEntry: false)
            }
        }
    }

    @ViewBuilder
    private func singleRideRecordRow(entry: RecordEntry?, recordValue: String, recordName: String) -> some View {
        let recordView = CyclingSingleRecordView(recordValue: recordValue, recordName: recordName, recordDate: RecordsFormatting.formatOptionalDate(date: entry?.date), firstEntry: true)
            .padding(.bottom, 5)
        if let ride = CyclingRecordsView.ride(for: entry) {
            NavigationLink(destination: RecordRideDestination(bikeRide: ride)) {
                recordView
            }
        }
        else {
            recordView
        }
    }

    // The ride that holds a record, if it still exists. Records are recalculated whenever rides change,
    // so this is only nil when there's no record yet or a ride was deleted moments ago
    static func ride(for entry: RecordEntry?) -> BikeRide? {
        guard let rideID = entry?.rideID else {
            return nil
        }
        let context = PersistenceController.shared.container.viewContext
        guard let ride = try? context.existingObject(with: rideID) as? BikeRide, !ride.isDeleted else {
            return nil
        }
        return ride
    }
}

// The ride detail screen opened from a record, sending a telemetry signal the first time it appears
private struct RecordRideDestination: View {
    let bikeRide: BikeRide

    @State private var hasAppeared = false

    var body: some View {
        SingleBikeRideView(bikeRide: bikeRide, navigationTitle: MetricsFormatting.formatDateAndTime(date: bikeRide.cyclingStartTime))
            .onAppear {
                if (!hasAppeared) {
                    hasAppeared = true
                    TelemetryManager.sharedTelemetryManager.sendCyclingSignal(tab: .Statistics, action: .RecordRide)
                }
            }
    }
}

struct CyclingRecordsView_Previews: PreviewProvider {
    static var previews: some View {
        CyclingRecordsView()
    }
}
