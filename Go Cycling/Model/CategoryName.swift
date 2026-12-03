//
//  CategoryName.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import Foundation

// Shared constants and validation for route category names, used when creating and renaming categories
enum CategoryName {
    // Special filter rows in the History list. Rides without a category store "Uncategorized" as their name
    static let all = "All"
    static let uncategorized = "Uncategorized"
    static let reserved = [all, uncategorized]

    enum ValidationResult: Equatable {
        case valid
        case empty
        case reserved
        // Carries the existing category's name, with its original capitalization
        case duplicate(String)
    }

    static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Names are compared case-insensitively, matching the case-insensitive sort used for the category lists.
    // `excluding` is the category being renamed, so keeping its own name (or changing only its capitalization) is allowed
    static func validate(_ raw: String, existing: [String], excluding: String? = nil) -> ValidationResult {
        let name = normalized(raw)
        if name.isEmpty {
            return .empty
        }
        if reserved.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            return .reserved
        }
        let match = existing.first { existingName in
            if let excluding = excluding, existingName.caseInsensitiveCompare(excluding) == .orderedSame {
                return false
            }
            return existingName.caseInsensitiveCompare(name) == .orderedSame
        }
        if let match = match {
            return .duplicate(match)
        }
        return .valid
    }

    // Short message shown under the text field for names that can't be used
    static func errorMessage(for result: ValidationResult) -> String? {
        switch result {
        case .empty:
            return "Enter a category name."
        case .reserved:
            return "\"All\" and \"Uncategorized\" can't be used as category names."
        case .valid, .duplicate:
            return nil
        }
    }
}
