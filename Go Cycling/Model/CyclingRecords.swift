//
//  Records.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2022-04-15.
//

import Foundation
import CoreData
import Combine

// Class to represent the cycling records and activity awards of a user.
// Records are calculated from the saved rides whenever they change (rides already sync through CloudKit),
// only the unlocked awards are stored (see AwardStore)
class CyclingRecords: ObservableObject {

    // Singleton instance
    static let shared: CyclingRecords = CyclingRecords()

    @Published private(set) var rideRecords = RideRecords()
    @Published private(set) var unlockedAwards: [String: Date] = [:]

    let awardStore: AwardStore

    private let context: NSManagedObjectContext
    private var cancellables = Set<AnyCancellable>()

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext,
         awardStore: AwardStore = AwardStore(local: UserDefaults.standard, cloud: Preferences.iCloudAvailable() ? NSUbiquitousKeyValueStore.default : nil)) {
        self.context = context
        self.awardStore = awardStore
        self.unlockedAwards = awardStore.unlockedAwards

        recalculate()

        // Recalculate when rides change locally or arrive from another device, debounced so a batch of changes
        // (e.g. deleting several rides or a CloudKit import) only recalculates once
        let localChanges = NotificationCenter.default.publisher(for: .NSManagedObjectContextObjectsDidChange, object: context)
            .filter { CyclingRecords.containsBikeRideChanges($0) }
            .map { _ in () }
        let remoteChanges = NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange, object: context.persistentStoreCoordinator)
            .map { _ in () }
        localChanges.merge(with: remoteChanges)
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                self?.recalculate()
            }
            .store(in: &cancellables)

        // Used to watch for iCloud NSUbiquitousKeyValueStore change events to sync unlocked awards from other devices
        NotificationCenter.default.publisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.awardStore.mergeFromCloud()
                self.publishUnlockedAwards()
            }
            .store(in: &cancellables)
    }

    func isUnlocked(_ award: Award) -> Bool {
        return unlockedAwards[award.id] != nil
    }

    // Recalculates every record from the saved rides, then unlocks any awards they now meet
    func recalculate() {
        var rides: [BikeRide] = []
        context.performAndWait {
            let fetchRequest: NSFetchRequest<BikeRide> = BikeRide.fetchRequest()
            do {
                rides = try context.fetch(fetchRequest)
            }
            catch let error as NSError {
                print("Error getting BikeRides: \(error.localizedDescription), \(error.userInfo)")
            }
        }
        let newRecords = RecordsCalculator.calculate(from: rides)
        if newRecords != rideRecords {
            rideRecords = newRecords
        }
        awardStore.unlockAwards(metBy: newRecords)
        publishUnlockedAwards()
    }

    // Should only ever be called once - used to keep the icons unlocked in the legacy Core Data Records entity
    func migrateLegacyRecords(_ records: Records) {
        awardStore.mergeLegacyUnlockedIcons(records.unlockedIcons)
        publishUnlockedAwards()
    }

    private func publishUnlockedAwards() {
        if awardStore.unlockedAwards != unlockedAwards {
            unlockedAwards = awardStore.unlockedAwards
        }
    }

    private static func containsBikeRideChanges(_ notification: Notification) -> Bool {
        guard let userInfo = notification.userInfo else { return false }
        if userInfo[NSInvalidatedAllObjectsKey] != nil {
            return true
        }
        let keys = [NSInsertedObjectsKey, NSUpdatedObjectsKey, NSDeletedObjectsKey, NSRefreshedObjectsKey, NSInvalidatedObjectsKey]
        return keys.contains { key in
            guard let objects = userInfo[key] as? Set<NSManagedObject> else { return false }
            return objects.contains { $0 is BikeRide }
        }
    }
}
