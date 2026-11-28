//
//  RouteRenameModalView.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-05-17.
//

import SwiftUI
import CoreData

struct RouteRenameModalView: View {
    let persistenceController = PersistenceController.shared

    @Environment(\.presentationMode) var presentationMode

    @Binding var showEditModal: Bool

    @State private var selectedNameIndex = -1

    // Current (possibly renamed) name for each category, index-aligned with originalNames
    // Kept as state so pending renames survive the parent view re-rendering while the sheet is open
    @StateObject private var routeNamingViewModel: RouteNamingViewModel
    @State private var originalNames: [String]
    private let rideCounts: [String: Int]

    @State private var text = ""
    @State private var isEditing = false
    @State private var errorMessage: String? = nil
    @State private var pendingMerge: PendingMerge? = nil
    @State private var saveAfterMerge = false

    private struct PendingMerge {
        let index: Int
        let source: String
        let target: String
        let rideCount: Int
    }

    init(showEditModal: Binding<Bool>, names: [Category]) {
        let viewModel = RouteNamingViewModel()
        self._routeNamingViewModel = StateObject(wrappedValue: viewModel)
        self._originalNames = State(initialValue: viewModel.routeNames)
        var counts: [String: Int] = [:]
        for category in names {
            counts[category.name] = category.number
        }
        self.rideCounts = counts
        self._showEditModal = showEditModal
    }

    var body: some View {
        VStack {
            Text("Rename Your Categories")
                .font(.headline)
                .padding(.top)
            Text("Tap on any category to enter a new name.")
                .padding()
            if (routeNamingViewModel.routeNames.count > 0) {
                List {
                    ForEach(0 ..< self.routeNamingViewModel.routeNames.count, id: \.self) { index in
                    Button(action: {
                        self.startEditing(index: index)
                    }) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if (self.selectedNameIndex == index) {
                                    TextField(self.routeNamingViewModel.routeNames[index], text: $text)
                                    { isEditing in
                                            self.isEditing = isEditing
                                        } onCommit: {
                                            _ = self.commitEdit()
                                        }
                                    .border(Color(UIColor.separator))
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                }
                                else {
                                    Text(self.rowTitle(index: index))
                                }
                                Spacer()
                            }
                            if (self.selectedNameIndex == index), let message = errorMessage {
                                Text(message)
                                    .font(.footnote)
                                    .foregroundColor(.red)
                            }
                        }
                        .contentShape(Rectangle())
                        .foregroundColor(.primary)
                    }
                    }
                }
                .listStyle(.plain)
            }
            else {
                Text("There are no saved categories.")
            }
            Spacer()
            Divider()
            Button (action: {self.savePressed()}) {
                Text("Save")
            }
            .padding()
            Divider()
            Button (action: { presentationMode.wrappedValue.dismiss() }) {
                Text("Cancel")
                    .bold()
            }
            .padding()
            Divider()
        }
        .alert(isPresented: Binding(
            get: { pendingMerge != nil },
            set: { if !$0 { pendingMerge = nil } }
        )) {
            let merge = pendingMerge
            return Alert(
                title: Text("Merge \"\(merge?.source ?? "")\" into \"\(merge?.target ?? "")\"?"),
                message: Text("All \(merge?.rideCount ?? 0) \(merge?.rideCount == 1 ? "ride" : "rides") will move to \"\(merge?.target ?? "")\"."),
                primaryButton: .default(Text("Merge")) {
                    if let merge = merge {
                        self.applyRename(index: merge.index, to: merge.target)
                    }
                    if self.saveAfterMerge {
                        self.finishSave()
                    }
                },
                secondaryButton: .cancel {
                    self.saveAfterMerge = false
                }
            )
        }
    }

    // Shows pending renames as "Old → New" so merged categories are clear
    private func rowTitle(index: Int) -> String {
        let current = routeNamingViewModel.routeNames[index]
        let original = originalNames[index]
        return current == original ? current : "\(original) → \(current)"
    }

    private func startEditing(index: Int) {
        guard index != selectedNameIndex else { return }
        // Keep the current edit open if it can't be applied yet
        if selectedNameIndex != -1 && !commitEdit() {
            return
        }
        selectedNameIndex = index
        text = ""
        errorMessage = nil
    }

    private func stopEditing() {
        selectedNameIndex = -1
        text = ""
        errorMessage = nil
    }

    // Applies the typed name to the selected category. Returns false if the edit still needs attention
    // (an invalid name, or a merge waiting for confirmation)
    private func commitEdit() -> Bool {
        guard routeNamingViewModel.routeNames.indices.contains(selectedNameIndex) else {
            stopEditing()
            return true
        }
        // Leaving the field empty keeps the current name
        if text.isEmpty {
            stopEditing()
            return true
        }
        let currentName = routeNamingViewModel.routeNames[selectedNameIndex]
        let result = CategoryName.validate(text, existing: routeNamingViewModel.routeNames, excluding: currentName)
        switch result {
        case .valid:
            applyRename(index: selectedNameIndex, to: CategoryName.normalized(text))
            return true
        case .duplicate(let target):
            errorMessage = nil
            pendingMerge = PendingMerge(index: selectedNameIndex, source: currentName, target: target, rideCount: rideCount(forCurrentName: currentName))
            return false
        case .empty, .reserved:
            errorMessage = CategoryName.errorMessage(for: result)
            return false
        }
    }

    // Renames the category, along with any categories already being merged into it
    private func applyRename(index: Int, to newName: String) {
        let oldName = routeNamingViewModel.routeNames[index]
        for i in routeNamingViewModel.routeNames.indices where routeNamingViewModel.routeNames[i] == oldName {
            routeNamingViewModel.routeNames[i] = newName
        }
        stopEditing()
    }

    private func rideCount(forCurrentName name: String) -> Int {
        var count = 0
        for (i, current) in routeNamingViewModel.routeNames.enumerated() where current == name {
            count += rideCounts[originalNames[i]] ?? 0
        }
        return count
    }

    func savePressed() {
        if selectedNameIndex != -1 && !commitEdit() {
            // Save once the merge is confirmed; invalid names stay on screen to be fixed
            saveAfterMerge = pendingMerge != nil
            return
        }
        finishSave()
    }

    private func finishSave() {
        saveAfterMerge = false
        var renames: [String: String] = [:]
        for (index, newName) in routeNamingViewModel.routeNames.enumerated() where newName != originalNames[index] {
            renames[originalNames[index]] = newName
        }
        persistenceController.renameCategories(renames)

        self.showEditModal = false
    }
}

//struct RouteRenameModalView_Previews: PreviewProvider {
//    static var previews: some View {
//        RouteRenameModalView()
//    }
//}
