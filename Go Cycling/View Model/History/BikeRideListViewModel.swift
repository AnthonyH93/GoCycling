//
//  BikeRideListViewModel.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-04-25.
//

import Foundation
import SwiftUI
import CoreData

class BikeRideListViewModel: ObservableObject {

    @Published var categories: [Category] = BikeRide.allCategories()
    @Published var currentSortChoice: SortChoice = Preferences.storedSortingChoice()
    @Published var currentName: String = Preferences.storedSelectedRoute()
    
    init() {
        let valid = validateCategory(name: currentName)
        if (valid == false) {
            currentName = ""
        }
        
        // Launching history tab is a review worthy action
        ReviewManager.incrementReviewWorthyCount()
        
        // Request for review if appropriate
        ReviewManager.requestReviewIfAppropriate()
    }
    
    // The sort functions only record the choice: the History list orders its rides with
    // getSortDescriptor() in its fetch request. Sorting a cached array of rides here kept
    // deleted rides around and crashed when they were sorted.

    // This is the default ordering
    func sortByDateDescending() {
        currentSortChoice = .dateDescending
    }
    
    func sortByDateAscending() {
        currentSortChoice = .dateAscending
    }
    
    func sortByDistanceDescending() {
        currentSortChoice = .distanceDescending
    }
    
    func sortByDistanceAscending() {
        currentSortChoice = .distanceAscending
    }
    
    func sortByTimeDescending() {
        currentSortChoice = .timeDescending
    }
    
    func sortByTimeAscending() {
        currentSortChoice = .timeAscending
    }

    func sortByAverageSpeedDescending() {
        currentSortChoice = .averageSpeedDescending
    }

    func sortByAverageSpeedAscending() {
        currentSortChoice = .averageSpeedAscending
    }

    func getSortActionSheetTitle() -> String {
        var title = ""
        switch currentSortChoice {
        case .distanceAscending:
            title = "Distance ↑"
        case .distanceDescending:
            title = "Distance ↓"
        case .dateAscending:
            title = "Date ↑"
        case .dateDescending:
            title = "Date ↓"
        case .timeAscending:
            title = "Time ↑"
        case .timeDescending:
            title = "Time ↓"
        case .averageSpeedAscending:
            title = "Avg Speed ↑"
        case .averageSpeedDescending:
            title = "Avg Speed ↓"
        }
        return title
    }
    
    func setCurrentName(name: String) {
        self.currentName = name
    }
    
    func getFilterActionSheetTitle() -> String {
        return "Filter"
    }
    
    func editEnabledCheck() -> Bool {
        if (self.categories.count > 2) {
            return true
        }
        else if (self.categories.count > 1) {
            if (self.categories[0].name == CategoryName.all && self.categories[1].name == CategoryName.uncategorized) {
                return false
            }
            return true
        }
        else {
            return false
        }
    }
    
    func filterEnabledCheck() -> Bool {
        if (self.categories.count > 0) {
            return true
        }
        return false
    }
    
    func validateCategory(name: String) -> Bool {
        var validName = false
        for category in categories {
            if (category.name == name) {
                validName = true
                break
            }
        }
        return validName
    }
    
    // Used to create the correctly ordered list of bike rides to display
    func getSortDescriptor() -> NSSortDescriptor {
        switch self.currentSortChoice {
            case .distanceAscending:
                return NSSortDescriptor(keyPath: \BikeRide.cyclingDistance, ascending: true)
            case .distanceDescending:
                return NSSortDescriptor(keyPath: \BikeRide.cyclingDistance, ascending: false)
            case .dateAscending:
                return NSSortDescriptor(keyPath: \BikeRide.cyclingStartTime, ascending: true)
            case .dateDescending:
                return NSSortDescriptor(keyPath: \BikeRide.cyclingStartTime, ascending: false)
            case .timeAscending:
                return NSSortDescriptor(keyPath: \BikeRide.cyclingTime, ascending: true)
            case .timeDescending:
                return NSSortDescriptor(keyPath: \BikeRide.cyclingTime, ascending: false)
            case .averageSpeedAscending:
                return NSSortDescriptor(key: #keyPath(BikeRide.cyclingAverageSpeed), ascending: true)
            case .averageSpeedDescending:
                return NSSortDescriptor(key: #keyPath(BikeRide.cyclingAverageSpeed), ascending: false)
        }
    }
    
    // Function to update categories
    func updateCategories() {
        categories = BikeRide.allCategories()
        let valid = validateCategory(name: currentName)
        if (valid == false) {
            currentName = ""
        }
    }
}
