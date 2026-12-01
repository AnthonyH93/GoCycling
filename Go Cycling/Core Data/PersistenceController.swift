//
//  PersistenceController.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-04-18.
//

import Foundation
import CoreData
import CoreLocation

struct PersistenceController {
    // A singleton for entire app to use
    #if DEBUG
    // App Store screenshot UI tests get a fresh in-memory store (see ScreenshotMode)
    static let shared = PersistenceController(inMemory: ScreenshotMode.isActive)
    #else
    static let shared = PersistenceController()
    #endif

    let container: NSPersistentCloudKitContainer

    init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "GoCycling")
        
        guard let description = container.persistentStoreDescriptions.first else {
              fatalError("Failed to retrieve a persistent store description.")
        }
        
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)

        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)

        for description in container.persistentStoreDescriptions {
            description.setOption(true as NSNumber, forKey:  NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        }
        
        if inMemory {
            description.url = URL(fileURLWithPath: "/dev/null")
            #if DEBUG
            // Never sync the screenshot UI tests' in-memory store to the signed-in iCloud account
            description.cloudKitContainerOptions = nil
            #endif
        }
        
        if(!Preferences.iCloudAvailable()){
              description.cloudKitContainerOptions = nil
        }

        container.loadPersistentStores { description, error in
            if let error = error {
                fatalError("Error: \(error.localizedDescription)")
            }
        }
        
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.automaticallyMergesChangesFromParent = true
    }
    
    func save() {
        let context = container.viewContext

        if context.hasChanges {
            do {
                try context.save()
                print("Preferences saved")
            } catch {
                print(error.localizedDescription)
            }
        }
    }
    
    // MARK: Bike ride methods
    func storeBikeRide(locations: [CLLocation?], speeds: [CLLocationSpeed?], distance: Double, elevations: [CLLocationDistance?], startTime: Date, time: Double, elapsedTime: Double, completion: @escaping () -> Void) {
        // Copy value-type arrays before handing off to the background task
        let locationsCopy = locations
        let speedsCopy = speeds
        let elevationsCopy = elevations

        container.performBackgroundTask { context in
            var latitudes: [CLLocationDegrees] = []
            var longitudes: [CLLocationDegrees] = []
            var speedsValidated: [CLLocationSpeed] = []
            var elevationsValidated: [CLLocationDistance] = []
            var timestamps: [Date] = []
            var trackElevations: [CLLocationDistance] = []

            for (index, location) in locationsCopy.enumerated() {
                // Only include coordinates where the location is not nil
                if let location = location {
                    latitudes.append(location.coordinate.latitude)
                    longitudes.append(location.coordinate.longitude)
                    timestamps.append(location.timestamp)
                    // Elevations are recorded alongside each location; keep them aligned with the coordinates
                    let elevation = index < elevationsCopy.count ? elevationsCopy[index] : nil
                    trackElevations.append(elevation ?? .nan)
                }
            }

            for speed in speedsCopy {
                // Only store non nil speeds
                if let currentSpeed = speed {
                    speedsValidated.append(currentSpeed)
                }
            }

            for elevation in elevationsCopy {
                // Only store non nil altitudes
                if let currentElevation = elevation {
                    elevationsValidated.append(currentElevation)
                }
            }

            let newBikeRide = BikeRide(context: context)
            newBikeRide.cyclingLatitudes = latitudes
            newBikeRide.cyclingLongitudes = longitudes
            newBikeRide.cyclingSpeeds = speedsValidated
            newBikeRide.cyclingDistance = distance
            newBikeRide.cyclingElevations = elevationsValidated
            newBikeRide.cyclingStartTime = startTime
            newBikeRide.cyclingTime = time
            newBikeRide.cyclingElapsedTime = NSNumber(value: max(elapsedTime, time))
            newBikeRide.cyclingTimestamps = timestamps
            newBikeRide.cyclingTrackElevations = trackElevations
            newBikeRide.cyclingAverageSpeed = NSNumber(value: MetricsFormatting.calculateAverageSpeed(speeds: speedsValidated, distance: distance, time: time))
            // Default category
            newBikeRide.cyclingRouteName = "Uncategorized"

            do {
                try context.save()
                print("Bike ride saved")
            } catch {
                print(error.localizedDescription)
            }

            DispatchQueue.main.async {
                completion()
            }
        }
    }
    
    // Function to update the route name of a saved bike ride
    func updateBikeRideRouteName(existingBikeRide: BikeRide, latitudes: [CLLocationDegrees], longitudes: [CLLocationDegrees], speeds: [CLLocationSpeed], distance: Double, elevations: [CLLocationDistance], startTime: Date, time: Double, routeName: String) {
        let context = container.viewContext
        
        context.performAndWait {
            existingBikeRide.cyclingLatitudes = latitudes
            existingBikeRide.cyclingLongitudes = longitudes
            existingBikeRide.cyclingSpeeds = speeds
            existingBikeRide.cyclingDistance = distance
            existingBikeRide.cyclingElevations = elevations
            existingBikeRide.cyclingStartTime = startTime
            existingBikeRide.cyclingTime = time
            existingBikeRide.cyclingAverageSpeed = NSNumber(value: MetricsFormatting.calculateAverageSpeed(speeds: speeds, distance: distance, time: time))
            existingBikeRide.cyclingRouteName = routeName
            
            do {
                try context.save()
                print("Bike ride updated")
            } catch {
                print(error.localizedDescription)
            }
        }
    }
    
    // One-time backfill of cyclingAverageSpeed for rides saved before that attribute existed.
    // Runs off the main thread in small batches, saving/resetting the context between each one
    // so it never holds thousands of changes in memory or in a single CloudKit sync push.
    static let hasBackfilledAverageSpeedKey = "hasBackfilledAverageSpeedV1"

    func backfillAverageSpeedIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: PersistenceController.hasBackfilledAverageSpeedKey) else {
            return
        }

        container.performBackgroundTask { context in
            let batchSize = 200
            var updatedCount = 0

            while true {
                let fetchRequest: NSFetchRequest<BikeRide> = BikeRide.fetchRequest()
                fetchRequest.predicate = NSPredicate(format: "cyclingAverageSpeed == nil")
                fetchRequest.fetchLimit = batchSize
                fetchRequest.sortDescriptors = [NSSortDescriptor(key: #keyPath(BikeRide.cyclingStartTime), ascending: true)]

                do {
                    let batch = try context.fetch(fetchRequest)
                    if batch.isEmpty {
                        break
                    }

                    for ride in batch {
                        ride.cyclingAverageSpeed = NSNumber(value: MetricsFormatting.calculateAverageSpeed(speeds: ride.cyclingSpeeds, distance: ride.cyclingDistance, time: ride.cyclingTime))
                    }

                    if context.hasChanges {
                        try context.save()
                    }
                    context.reset()

                    updatedCount += batch.count
                } catch {
                    print("Error backfilling average speed: \(error.localizedDescription)")
                    return
                }
            }

            UserDefaults.standard.set(true, forKey: PersistenceController.hasBackfilledAverageSpeedKey)
            print("Average speed backfill complete (\(updatedCount) rides updated)")
        }
    }

    func deleteAllBikeRides() {
        let context = container.viewContext
        let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: "BikeRide")
        fetchRequest.returnsObjectsAsFaults = false
        do {
            let results = try context.fetch(fetchRequest)
            for managedObject in results {
                if let managedObjectData: NSManagedObject = managedObject as? NSManagedObject {
                    context.delete(managedObjectData)
                }
            }
            try context.save()
        } catch {
            print(error.localizedDescription)
        }
    }
    
    func updateBikeRideCategories(oldCategoriesToUpdate: [String], newCategoryNames: [String]) {
        let context = container.viewContext
        if (newCategoryNames.count > 0 && (newCategoryNames.count == oldCategoriesToUpdate.count)) {
            for (index, name) in newCategoryNames.enumerated() {
                let fetchRequest: NSFetchRequest<BikeRide> = BikeRide.fetchRequest()
                fetchRequest.predicate = NSPredicate(format: "cyclingRouteName == %@", oldCategoriesToUpdate[index])
                do {
                    let results = try context.fetch(fetchRequest)
                    for ride in results {
                        updateBikeRideRouteName(
                            existingBikeRide: ride,
                            latitudes: ride.cyclingLatitudes,
                            longitudes: ride.cyclingLongitudes,
                            speeds: ride.cyclingSpeeds,
                            distance: ride.cyclingDistance,
                            elevations: ride.cyclingElevations,
                            startTime: ride.cyclingStartTime,
                            time: ride.cyclingTime,
                            routeName: name)
                    }
                } catch {
                    print(error.localizedDescription)
                }
            }
        }
    }
    
    // Function to rename all routes of a given category to Uncategorized
    func removeCategory(categoryName: String) {
        let context = container.viewContext
        let fetchRequest: NSFetchRequest<BikeRide> = BikeRide.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "cyclingRouteName == %@", categoryName)
        do {
            let results = try context.fetch(fetchRequest)
            for ride in results {
                updateBikeRideRouteName(
                    existingBikeRide: ride,
                    latitudes: ride.cyclingLatitudes,
                    longitudes: ride.cyclingLongitudes,
                    speeds: ride.cyclingSpeeds,
                    distance: ride.cyclingDistance,
                    elevations: ride.cyclingElevations,
                    startTime: ride.cyclingStartTime,
                    time: ride.cyclingTime,
                    routeName: "Uncategorized")
            }
            try context.save()
        } catch {
            print(error.localizedDescription)
        }
    }
    
    // MARK: Records methods
    func storeRecords(totalDistance: Double, totalTime: Double, totalRoutes: Int64, unlockedIcons: [Bool], longestDistance: Double, longestTime: Double, fastestAvgSpeed: Double, longestDistanceDate: Date?, longestTimeDate: Date?, fastestAvgSpeedDate: Date?) {
        let context = container.viewContext
        
        let newRecords = Records(context: context)
        newRecords.totalCyclingDistance = totalDistance
        newRecords.totalCyclingTime = totalTime
        newRecords.totalCyclingRoutes = totalRoutes
        newRecords.unlockedIcons = unlockedIcons
        newRecords.longestCyclingDistance = longestDistance
        newRecords.longestCyclingTime = longestTime
        newRecords.fastestAverageSpeed = fastestAvgSpeed
        newRecords.longestCyclingDistanceDate = longestDistanceDate
        newRecords.longestCyclingTimeDate = longestTimeDate
        newRecords.fastestAverageSpeedDate = fastestAvgSpeedDate
        
        // Update unlocked icons array
        newRecords.setUnlockedIcons()
        
        do {
            try context.save()
            print("Records saved")
        } catch {
            print(error.localizedDescription)
        }
    }
    
    // Only need to store one records object, use this method to update the existing object
    func updateRecords(existingRecords: Records, totalDistance: Double, totalTime: Double, totalRoutes: Int64, longestDistance: Double, longestTime: Double, fastestAvgSpeed: Double, longestDistanceDate: Date?, longestTimeDate: Date?, fastestAvgSpeedDate: Date?) {
        let context = container.viewContext
        
        context.performAndWait {
            existingRecords.totalCyclingDistance = totalDistance
            existingRecords.totalCyclingTime = totalTime
            existingRecords.totalCyclingRoutes = totalRoutes
            existingRecords.longestCyclingDistance = longestDistance
            existingRecords.longestCyclingTime = longestTime
            existingRecords.fastestAverageSpeed = fastestAvgSpeed
            existingRecords.longestCyclingDistanceDate = longestDistanceDate
            existingRecords.longestCyclingTimeDate = longestTimeDate
            existingRecords.fastestAverageSpeedDate = fastestAvgSpeedDate
            
            // Update unlocked icons array
            existingRecords.setUnlockedIcons()
            
            do {
                try context.save()
                print("Records updated")
            } catch {
                print(error.localizedDescription)
            }
        }
    }
}
