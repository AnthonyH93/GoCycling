//
//  Records+CoreDataClass.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-08-29.
//
//

import Foundation
import CoreData

@objc(Records)
public class Records: NSManagedObject {
    // Distance are stored in m, must multiply by 1000 for km
    static let awardValues: [Double] = [10.0 * 1000, 25.0 * 1000, 50.0 * 1000, 100.0 * 1000, 250.0 * 1000, 500.0 * 1000]
    
    // Determines unlocked icons bool array based on class members
    func setUnlockedIcons() {
        for index in 0..<self.unlockedIcons.count {
            // Leave as true if already set
            if self.unlockedIcons[index] == true {
                continue
            }
            else {
                // Indexes 0-2 are for individual ride distance records
                if (index < 3) {
                    if (self.longestCyclingDistance >= Records.awardValues[index]) {
                        self.unlockedIcons[index] = true
                    }
                }
                // Indexes 3-5 are for total distance records
                else {
                    if (self.totalCyclingDistance >= Records.awardValues[index]) {
                        self.unlockedIcons[index] = true
                    }
                }
            }
        }
    }
}

extension Records {
    static func getStoredRecords() -> Records? {
        let context = PersistenceController.shared.container.viewContext
        let fetchRequest: NSFetchRequest<Records> = Records.fetchRequest()
        do {
            let items = try context.fetch(fetchRequest)
            if items.count > 0 {
                // There are 2 Record items
                return items[items.count - 1]
            }
        }
        catch let error as NSError {
            print("Error getting Records: \(error.localizedDescription), \(error.userInfo)")
        }
        return nil
    }
}
