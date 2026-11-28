//
//  RouteNameModalView.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2021-05-15.
//

import SwiftUI

struct RouteNameModalView: View {
    let persistenceController = PersistenceController.shared

    @Environment(\.managedObjectContext) private var managedObjectContext
    @Environment(\.presentationMode) var presentationMode

    @Binding var showEditModal: Bool

    @State private var selectedNameIndex = 0
    @State private var namedRoutesViewSelection = NamedRoutesViewSelection.new
    
    @State private var typedRouteName: String = ""
    
    @ObservedObject var routeNamingViewModel = RouteNamingViewModel()
    
    private var bikeRideToEdit: BikeRide?
    
    let telemetryManager = TelemetryManager.sharedTelemetryManager
    let telemetryTab = TelemetryTab.Cycle
    
    init(showEditModal: Binding<Bool>, bikeRideToEdit: BikeRide?) {
        if (bikeRideToEdit != nil) {
            self.bikeRideToEdit = bikeRideToEdit
        }
        self._showEditModal = showEditModal
    }
    
    var body: some View {
        VStack {
            Text("Categorize Your Ride")
                .font(.headline)
                .padding()
            
            Picker("Selected Category", selection: $namedRoutesViewSelection) {
                Text("Create a New Category").tag(NamedRoutesViewSelection.new)
                Text("Use an Existing Category").tag(NamedRoutesViewSelection.existing)
            }
            .pickerStyle(.segmented)
            .padding(EdgeInsets.init(top: 0, leading: 10, bottom: 10, trailing: 10))
            
            switch namedRoutesViewSelection {
            case .new:
                Text("Enter your new category name")
                    
                TextField("Category Name", text: $typedRouteName)
                    .border(Color(UIColor.separator))
                    .padding(.horizontal)
                    .padding(.top)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                if let message = newNameMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundColor(newNameIsUsable ? .secondary : .red)
                        .padding(.horizontal)
                }
                Spacer()
                // Extra option for existing routes where the category can be removed
                if (self.bikeRideToEdit != nil) {
                    Divider()
                    Button (action: {self.removeCategoryPressed()}) {
                        Text("Remove From Category")
                            .foregroundColor(Color.red)
                    }
                    .padding()
                }
                Divider()
                Button (action: {self.savePressed()}) {
                    Text("Save")
                }
                .disabled(!newNameIsUsable)
                .padding()
                Divider()
                Button (action: {
                    presentationMode.wrappedValue.dismiss()

                    if (self.bikeRideToEdit == nil) {
                        telemetryManager.sendCyclingSignal(
                            tab: telemetryTab,
                            action: TelemetryCyclingAction.Save
                        )
                    }
                }) {
                    Text(self.bikeRideToEdit == nil ? "Save Without a Category" : "Cancel")
                        .bold()
                }
                .padding()
                Divider()
            case .existing:
                if (routeNamingViewModel.routeNames.count > 0) {
                    List {
                        ForEach(0 ..< routeNamingViewModel.routeNames.count, id: \.self) { index in
                        Button(action: {
                            self.selectedNameIndex = index
                        }) {
                            HStack {
                                Text(self.routeNamingViewModel.routeNames[index])
                                Spacer()
                                if self.selectedNameIndex == index {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(Color.blue)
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
                // Extra option for existing routes where the category can be removed
                if (self.bikeRideToEdit != nil) {
                    Divider()
                    Button (action: {self.removeCategoryPressed()}) {
                        Text("Remove From Category")
                            .foregroundColor(Color.red)
                    }
                    .padding()
                }
                Divider()
                Button (action: {self.savePressed()}) {
                    Text("Save")
                }
                .padding()
                .disabled(!(self.routeNamingViewModel.routeNames.count > 0))
                Divider()
                if (self.bikeRideToEdit != nil) {
                    Button (action: { presentationMode.wrappedValue.dismiss() }) {
                        Text("Cancel")
                            .bold()
                    }
                    .padding()
                    Divider()
                }
            }
        }
        .onAppear {
            // The ride's category can be missing from the list if it was renamed on another device since loading
            if let ride = bikeRideToEdit, ride.cyclingRouteName != CategoryName.uncategorized {
                self.selectedNameIndex = routeNamingViewModel.routeNames.firstIndex(of: ride.cyclingRouteName) ?? 0
            }
            else {
                self.selectedNameIndex = 0
            }
        }
    }

    private var newNameValidation: CategoryName.ValidationResult {
        CategoryName.validate(typedRouteName, existing: routeNamingViewModel.routeNames)
    }

    private var newNameIsUsable: Bool {
        switch newNameValidation {
        case .valid, .duplicate:
            return true
        case .empty, .reserved:
            return false
        }
    }

    private var newNameMessage: String? {
        switch newNameValidation {
        case .empty:
            // No message before the user has typed anything
            return typedRouteName.isEmpty ? nil : CategoryName.errorMessage(for: .empty)
        case .duplicate(let existingName):
            return "\"\(existingName)\" already exists. The ride will be added to it."
        case .reserved, .valid:
            return CategoryName.errorMessage(for: newNameValidation)
        }
    }
    
    func savePressed() {
        var routeName = ""
        switch namedRoutesViewSelection {
        case .new:
            switch newNameValidation {
            case .valid:
                routeName = CategoryName.normalized(typedRouteName)
            case .duplicate(let existingName):
                // Typing an existing name (with different capitalization or spacing) uses that category
                routeName = existingName
            case .empty, .reserved:
                return
            }

            telemetryManager.sendCyclingSignal(
                tab: telemetryTab,
                action: TelemetryCyclingAction.NewSave
            )
        case .existing:
            guard routeNamingViewModel.routeNames.indices.contains(selectedNameIndex) else { return }
            routeName = self.routeNamingViewModel.routeNames[self.selectedNameIndex]

            telemetryManager.sendCyclingSignal(
                tab: telemetryTab,
                action: TelemetryCyclingAction.ExistingSave
            )
        }

        if let ride = self.bikeRideToEdit {
            persistenceController.updateRouteName(ride, to: routeName)
        }
        // This means that we are in the Cycle tab, so categorize the ride that was just saved
        else if let ride = self.routeNamingViewModel.allBikeRides.last, ride.cyclingRouteName == CategoryName.uncategorized {
            persistenceController.updateRouteName(ride, to: routeName)
        }
        presentationMode.wrappedValue.dismiss()
        self.showEditModal = false
    }

    func removeCategoryPressed() {
        if let ride = self.bikeRideToEdit {
            persistenceController.updateRouteName(ride, to: CategoryName.uncategorized)
        }
        presentationMode.wrappedValue.dismiss()
        self.showEditModal = false
    }
}

// Used for the picker
enum NamedRoutesViewSelection: String, CaseIterable, Identifiable {
    case new
    case existing

    var id: String { self.rawValue }
}

//struct RouteNameModalView_Previews: PreviewProvider {
//    static var previews: some View {
//        RouteNameModalView()
//    }
//}
