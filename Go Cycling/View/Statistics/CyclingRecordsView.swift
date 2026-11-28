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
            VStack {
                HStack {
                    Text("Single Ride Records")
                        .font(.headline)
                        .foregroundColor(Color(UserPreferences.convertColourChoiceToUIColor(colour: preferences.colourChoiceConverted)))
                    Spacer()
                }
                CyclingSingleRecordView(recordValue: MetricsFormatting.formatDistance(distance: records.rideRecords.longestDistance?.value ?? 0.0, usingMetric: preferences.usingMetric), recordName: RecordsFormatting.recordsStrings[3], recordDate: RecordsFormatting.formatOptionalDate(date: records.rideRecords.longestDistance?.date), firstEntry: true)
                CyclingSingleRecordView(recordValue: MetricsFormatting.formatTime(time: records.rideRecords.longestTime?.value ?? 0.0), recordName: RecordsFormatting.recordsStrings[4], recordDate: RecordsFormatting.formatOptionalDate(date: records.rideRecords.longestTime?.date), firstEntry: false)
                CyclingSingleRecordView(recordValue: MetricsFormatting.formatSingleSpeed(speed: records.rideRecords.fastestAverageSpeed?.value ?? 0.0, usingMetric: preferences.usingMetric), recordName: RecordsFormatting.recordsStrings[5], recordDate: RecordsFormatting.formatOptionalDate(date: records.rideRecords.fastestAverageSpeed?.date), firstEntry: false)
            }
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
}

struct CyclingRecordsView_Previews: PreviewProvider {
    static var previews: some View {
        CyclingRecordsView()
    }
}
