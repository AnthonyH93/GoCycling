//
//  CategoriesViewModel.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import Foundation
import CoreData

class CategoriesViewModel: ObservableObject {
    let persistenceController = PersistenceController.shared

    @Published private(set) var summaries: [CategorySummary] = []

    let telemetryManager = TelemetryManager.sharedTelemetryManager
    let telemetryTab = TelemetryTab.History

    private var contextObserver: NSObjectProtocol?

    init() {
        refresh()
        // Covers edits made anywhere in the app as well as changes merged in from CloudKit sync
        contextObserver = NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextObjectsDidChange,
            object: persistenceController.container.viewContext,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        if let observer = contextObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var names: [String] {
        summaries.map { $0.name }
    }

    func refresh() {
        let updated = CategorySummary.summaries(from: BikeRide.allBikeRides().map { CategoryRide($0) })
        if updated != summaries {
            summaries = updated
        }
    }

    func validateRename(of name: String, to newName: String) -> CategoryName.ValidationResult {
        CategoryName.validate(newName, existing: names, excluding: name)
    }

    func rename(_ name: String, to newName: String) {
        let newName = CategoryName.normalized(newName)
        guard newName != name else { return }
        persistenceController.renameCategories([name: newName])
        telemetryManager.sendCyclingSignal(tab: telemetryTab, action: TelemetryCyclingAction.RenameCategory)
    }

    // Moves every ride in `source` to `target`. The rides are kept, only their category changes
    func merge(_ source: String, into target: String) {
        guard source != target else { return }
        persistenceController.renameCategories([source: target])
        telemetryManager.sendCyclingSignal(tab: telemetryTab, action: TelemetryCyclingAction.MergeCategory)
    }

    // Moves the category's rides to Uncategorized. No rides are deleted
    func remove(_ name: String) {
        persistenceController.removeCategory(categoryName: name)
        telemetryManager.sendCyclingSignal(tab: telemetryTab, action: TelemetryCyclingAction.DeleteCategory)
    }

    // MARK: Text shared by the Manage Categories alerts

    static func rideCountText(_ count: Int) -> String {
        "\(count) \(count == 1 ? "ride" : "rides")"
    }

    static func mergeConfirmationTitle(source: String, target: String) -> String {
        "Merge '\(source)' into '\(target)'?"
    }

    static func mergeConfirmationMessage(rideCount: Int, target: String) -> String {
        rideCount == 1
            ? "Its 1 ride will move to '\(target)'."
            : "All \(rideCount) rides will move to '\(target)'."
    }

    static func removeConfirmationTitle(name: String) -> String {
        "Remove '\(name)'?"
    }

    static func removeConfirmationMessage(rideCount: Int) -> String {
        rideCount == 1
            ? "Its 1 ride becomes Uncategorized. The ride isn't deleted."
            : "Its \(rideCount) rides become Uncategorized. The rides aren't deleted."
    }
}
