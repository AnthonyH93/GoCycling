//
//  ActivityAwardsViewModel.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-08-31.
//

import Foundation
import SwiftUI
import Combine

// What the activity awards view shows for one award
struct ActivityAwardState: Identifiable {
    let award: Award
    let progress: CGFloat
    let progressString: String

    var id: String { award.id }
}

class ActivityAwardsViewModel: ObservableObject {

    @Published var awardStates: [ActivityAwardState] = []

    // Boolean to display alert for newly unlocked icon
    @Published var alertForNewIcon = false

    private let records: CyclingRecords
    private var cancellable: AnyCancellable?

    init(records: CyclingRecords = CyclingRecords.shared) {
        self.records = records

        // Update whenever the records or unlocked awards change
        cancellable = records.$rideRecords.combineLatest(records.$unlockedAwards)
            .sink { [weak self] rideRecords, unlockedAwards in
                self?.update(rideRecords: rideRecords, unlockedAwards: unlockedAwards)
            }

        // Launching statistics tab is a review worthy action
        ReviewManager.incrementReviewWorthyCount()

        // Request for review if appropriate
        ReviewManager.requestReviewIfAppropriate()
    }

    private func update(rideRecords: RideRecords, unlockedAwards: [String: Date]) {
        awardStates = ActivityAwardsViewModel.states(rideRecords: rideRecords, unlockedAwards: unlockedAwards)

        // Alert once for any award unlocked since the last alert
        let newAwards = records.awardStore.unalertedAwards()
        if (!newAwards.isEmpty) {
            records.awardStore.markAlerted(newAwards)
            if (newAwards.contains { $0.unlocksIcon != nil }) {
                alertForNewIcon = true
            }
        }
    }

    static func states(rideRecords: RideRecords, unlockedAwards: [String: Date]) -> [ActivityAwardState] {
        return Awards.all.map { award in
            // If the award is already unlocked then show 100%, even if rides have since been deleted
            let progress = unlockedAwards[award.id] != nil ? 1.0 : CGFloat(award.progress(rideRecords))
            return ActivityAwardState(award: award, progress: progress, progressString: progressString(progress: progress))
        }
    }

    static func progressString(progress: CGFloat) -> String {
        if (progress >= 1.0) {
            return "100% Complete"
        }
        let roundedProgress = round(progress * 10000) / 100.0
        return "\(roundedProgress)% Complete"
    }

    func resetAlert() {
        self.alertForNewIcon = false
    }
}
