//
//  AwardStore.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import Foundation

// The parts of UserDefaults and NSUbiquitousKeyValueStore that the award store uses, so tests can swap them out
protocol AwardKeyValueStore: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: AwardKeyValueStore {}
extension NSUbiquitousKeyValueStore: AwardKeyValueStore {}

// Stores which awards are unlocked and when. This is the only award state that is stored, everything else is
// calculated from the rides. Awards are never removed once unlocked, even if the rides that earned them are deleted
class AwardStore {

    static let unlockedAwardsKey = "unlockedAwards"
    static let alertedAwardsKey = "alertedAwardIDs"
    // Legacy [Bool] of the original six awards. Still written so an older version of the app keeps its icons after a downgrade
    static let legacyUnlockedIconsKey = "unlockedIcons"

    private let local: AwardKeyValueStore
    private let cloud: AwardKeyValueStore?

    // Award ID to the date it was unlocked
    private(set) var unlockedAwards: [String: Date] = [:]
    // Award IDs the user has already been told about
    private(set) var alertedAwardIDs: Set<String> = []

    // Pass nil for cloud when iCloud is off
    init(local: AwardKeyValueStore, cloud: AwardKeyValueStore?, now: Date = Date()) {
        self.local = local
        self.cloud = cloud

        let stored = AwardStore.storedUnlockedAwards(in: local)
        unlockedAwards = stored
        mergeStores(now: now)
        if unlockedAwards != stored {
            save()
        }

        alertedAwardIDs = AwardStore.storedAlertedAwardIDs(in: local)
    }

    func isUnlocked(_ award: Award) -> Bool {
        return unlockedAwards[award.id] != nil
    }

    // Unlocks every award the records meet that isn't unlocked yet, returning the newly unlocked awards
    @discardableResult
    func unlockAwards(metBy records: RideRecords, date: Date = Date()) -> [Award] {
        let newAwards = Awards.all.filter { unlockedAwards[$0.id] == nil && $0.isMet(by: records) }
        guard !newAwards.isEmpty else { return [] }

        for award in newAwards {
            unlockedAwards[award.id] = date
        }
        save()
        return newAwards
    }

    // Adds unlocks from a legacy unlockedIcons [Bool], e.g. from the legacy Core Data Records entity
    func mergeLegacyUnlockedIcons(_ unlockedIcons: [Bool], date: Date = Date()) {
        let merged = AwardStore.merge(unlockedAwards, AwardStore.awards(fromLegacy: unlockedIcons, date: date))
        if merged != unlockedAwards {
            unlockedAwards = merged
            save()
        }
    }

    // Picks up awards unlocked on another device
    func mergeFromCloud(now: Date = Date()) {
        let before = unlockedAwards
        mergeStores(now: now)
        if unlockedAwards != before {
            save()
        }
    }

    // Unlocked awards the user hasn't been told about yet
    func unalertedAwards() -> [Award] {
        return Awards.all.filter { unlockedAwards[$0.id] != nil && !alertedAwardIDs.contains($0.id) }
    }

    func markAlerted(_ awards: [Award]) {
        let ids = Set(awards.map { $0.id })
        guard !ids.isSubset(of: alertedAwardIDs) else { return }
        alertedAwardIDs.formUnion(ids)
        local.set(Array(alertedAwardIDs).sorted(), forKey: AwardStore.alertedAwardsKey)
    }

    // MARK: Storage

    // Unions this device, iCloud and the legacy [Bool] in both. Nothing is ever removed
    private func mergeStores(now: Date) {
        var merged = unlockedAwards
        merged = AwardStore.merge(merged, AwardStore.awards(fromLegacy: local.object(forKey: AwardStore.legacyUnlockedIconsKey) as? [Bool] ?? [], date: now))
        if let cloud = cloud {
            merged = AwardStore.merge(merged, AwardStore.storedUnlockedAwards(in: cloud))
            merged = AwardStore.merge(merged, AwardStore.awards(fromLegacy: cloud.object(forKey: AwardStore.legacyUnlockedIconsKey) as? [Bool] ?? [], date: now))
        }
        unlockedAwards = merged
    }

    private func save() {
        let legacy = AwardStore.legacyUnlockedIcons(from: unlockedAwards)
        local.set(unlockedAwards, forKey: AwardStore.unlockedAwardsKey)
        local.set(legacy, forKey: AwardStore.legacyUnlockedIconsKey)
        if let cloud = cloud {
            cloud.set(unlockedAwards, forKey: AwardStore.unlockedAwardsKey)
            cloud.set(legacy, forKey: AwardStore.legacyUnlockedIconsKey)
            (cloud as? NSUbiquitousKeyValueStore)?.synchronize()
        }
    }

    private static func storedUnlockedAwards(in store: AwardKeyValueStore) -> [String: Date] {
        return store.object(forKey: unlockedAwardsKey) as? [String: Date] ?? [:]
    }

    // The first time this runs, the alerted IDs come from the legacy per-award flags so nobody is alerted twice
    private static func storedAlertedAwardIDs(in store: AwardKeyValueStore) -> Set<String> {
        if let ids = store.object(forKey: alertedAwardsKey) as? [String] {
            return Set(ids)
        }
        var ids = Set<String>()
        for (key, id) in Awards.legacyAlertKeys where store.object(forKey: key) as? Bool == true {
            ids.insert(id)
        }
        store.set(Array(ids).sorted(), forKey: alertedAwardsKey)
        return ids
    }

    // Combines two sets of unlocked awards, keeping the earliest unlock date
    static func merge(_ a: [String: Date], _ b: [String: Date]) -> [String: Date] {
        return a.merging(b) { min($0, $1) }
    }

    static func awards(fromLegacy unlockedIcons: [Bool], date: Date) -> [String: Date] {
        var awards: [String: Date] = [:]
        for (index, unlocked) in unlockedIcons.enumerated() where unlocked && index < Awards.legacyOrder.count {
            awards[Awards.legacyOrder[index]] = date
        }
        return awards
    }

    static func legacyUnlockedIcons(from unlockedAwards: [String: Date]) -> [Bool] {
        return Awards.legacyOrder.map { unlockedAwards[$0] != nil }
    }
}
