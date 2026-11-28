//
//  Category.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-05-15.
//

import Foundation

struct Category: Identifiable {
    var name: String
    var number: Int

    // Category names are unique, so the name is a stable identity across reloads
    var id: String { name }
}
