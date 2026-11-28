//
//  ManageCategoriesView.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import SwiftUI

struct ManageCategoriesView: View {
    @EnvironmentObject var preferences: Preferences

    @StateObject private var viewModel = CategoriesViewModel()

    // Where the screen was opened from, for telemetry
    let telemetrySource: TelemetryTab

    @State private var hasAppeared = false
    // The alert content is kept after dismissal so the title doesn't change while the alert animates away
    @State private var activeAlert: ManageCategoriesAlert? = nil
    @State private var showingAlert = false
    @State private var renameText = ""
    // Rename sheet, used on iOS 15 where alerts can't hold a text field
    @State private var renameSheetCategory: CategorySummary? = nil
    @State private var mergeSourceCategory: CategorySummary? = nil

    let telemetryManager = TelemetryManager.sharedTelemetryManager

    var body: some View {
        Group {
            if (viewModel.summaries.isEmpty) {
                emptyStateView
            }
            else {
                categoryList
            }
        }
        .navigationBarTitle("Manage Categories", displayMode: .inline)
        .onAppear {
            viewModel.refresh()
            // onAppear also fires when returning from a category, so only count the first appearance
            if (!hasAppeared) {
                hasAppeared = true
                telemetryManager.sendCyclingSignal(tab: telemetrySource, action: TelemetryCyclingAction.OpenManageCategories)
            }
        }
        .alert(Text(activeAlert?.title ?? ""), isPresented: $showingAlert, presenting: activeAlert) { alert in
            alertActions(for: alert)
        } message: { alert in
            alertMessage(for: alert)
        }
        .sheet(item: $renameSheetCategory) { summary in
            RenameCategorySheet(
                summary: summary,
                existingNames: viewModel.names,
                onRename: { newName in viewModel.rename(summary.name, to: newName) },
                onMerge: { target in viewModel.merge(summary.name, into: target) }
            )
        }
        // Attached separately so the two sheets don't conflict
        .background(
            EmptyView()
                .sheet(item: $mergeSourceCategory) { source in
                    MergeCategorySheet(
                        source: source,
                        targets: viewModel.summaries.filter { $0.name != source.name },
                        usingMetric: preferences.usingMetric,
                        onMerge: { target in viewModel.merge(source.name, into: target) }
                    )
                }
        )
    }

    var categoryList: some View {
        List {
            Section(footer: Text("Swipe a category to rename or delete it. Touch and hold to merge it into another category.")) {
                ForEach(viewModel.summaries) { summary in
                    NavigationLink(destination: CategoryDetailView(categoryName: summary.name)) {
                        CategorySummaryRow(summary: summary, usingMetric: preferences.usingMetric)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        // Not using the destructive role, since the row should stay until the removal is confirmed
                        Button {
                            present(.confirmRemove(summary))
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)
                        Button {
                            startRename(summary)
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                    .contextMenu {
                        Button {
                            startRename(summary)
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        if (viewModel.summaries.count > 1) {
                            Button {
                                mergeSourceCategory = summary
                            } label: {
                                Label("Merge into…", systemImage: "arrow.triangle.merge")
                            }
                        }
                        Button {
                            present(.confirmRemove(summary))
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "folder")
                .font(.system(size: 52))
                .foregroundColor(.secondary)
            Text("No Categories Yet")
                .font(.title2.bold())
            Text("Categories group rides on the same route, like a commute or a favourite loop, so you can see how you're doing on it over time. Categorize a ride after you finish it, or from the ride's details in the History tab.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
    }

    // MARK: Alerts

    @ViewBuilder
    private func alertActions(for alert: ManageCategoriesAlert) -> some View {
        switch alert {
        case .rename(let summary):
            TextField("Category Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                submitRename(of: summary, to: renameText)
            }
        case .invalidName:
            Button("OK", role: .cancel) {}
        case .confirmMerge(let source, let target):
            Button("Cancel", role: .cancel) {}
            Button("Merge") {
                viewModel.merge(source.name, into: target)
            }
        case .confirmRemove(let summary):
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                viewModel.remove(summary.name)
            }
        }
    }

    private func alertMessage(for alert: ManageCategoriesAlert) -> Text {
        switch alert {
        case .rename:
            return Text("Enter a new name. Using the name of another category merges the two.")
        case .invalidName(let message):
            return Text(message)
        case .confirmMerge(let source, let target):
            return Text(CategoriesViewModel.mergeConfirmationMessage(rideCount: source.rideCount, target: target))
        case .confirmRemove(let summary):
            return Text(CategoriesViewModel.removeConfirmationMessage(rideCount: summary.rideCount))
        }
    }

    // Presenting straight after another alert's button would be dropped while the first alert is still
    // animating away, so chained alerts wait for it to finish
    private func present(_ alert: ManageCategoriesAlert, afterDismissal: Bool = false) {
        let show = {
            activeAlert = alert
            showingAlert = true
        }
        if (afterDismissal) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: show)
        }
        else {
            show()
        }
    }

    private func startRename(_ summary: CategorySummary) {
        if #available(iOS 16, *) {
            renameText = summary.name
            present(.rename(summary))
        }
        else {
            renameSheetCategory = summary
        }
    }

    private func submitRename(of summary: CategorySummary, to text: String) {
        let result = viewModel.validateRename(of: summary.name, to: text)
        switch result {
        case .valid:
            viewModel.rename(summary.name, to: text)
        case .duplicate(let target):
            present(.confirmMerge(source: summary, target: target), afterDismissal: true)
        case .empty:
            // Leaving the field empty keeps the current name
            break
        case .reserved:
            present(.invalidName(CategoryName.errorMessage(for: result) ?? ""), afterDismissal: true)
        }
    }
}

private enum ManageCategoriesAlert {
    case rename(CategorySummary)
    case invalidName(String)
    case confirmMerge(source: CategorySummary, target: String)
    case confirmRemove(CategorySummary)

    var title: String {
        switch self {
        case .rename(let summary):
            return "Rename '\(summary.name)'"
        case .invalidName:
            return "Can't Use This Name"
        case .confirmMerge(let source, let target):
            return CategoriesViewModel.mergeConfirmationTitle(source: source.name, target: target)
        case .confirmRemove(let summary):
            return CategoriesViewModel.removeConfirmationTitle(name: summary.name)
        }
    }
}

struct CategorySummaryRow: View {
    let summary: CategorySummary
    let usingMetric: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(summary.name)
                .font(.headline)
            Text("\(CategoriesViewModel.rideCountText(summary.rideCount)) · \(MetricsFormatting.formatDistance(distance: summary.totalDistance, usingMetric: usingMetric))")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// Rename form with live validation. Used on iOS 15, where alerts can't hold a text field
private struct RenameCategorySheet: View {
    let summary: CategorySummary
    let existingNames: [String]
    let onRename: (String) -> Void
    let onMerge: (String) -> Void

    @Environment(\.presentationMode) var presentationMode

    @State private var text: String
    @State private var mergeTarget: String? = nil

    init(summary: CategorySummary, existingNames: [String], onRename: @escaping (String) -> Void, onMerge: @escaping (String) -> Void) {
        self.summary = summary
        self.existingNames = existingNames
        self.onRename = onRename
        self.onMerge = onMerge
        self._text = State(initialValue: summary.name)
    }

    private var validation: CategoryName.ValidationResult {
        CategoryName.validate(text, existing: existingNames, excluding: summary.name)
    }

    private var canSave: Bool {
        switch validation {
        case .valid, .duplicate:
            return true
        case .empty, .reserved:
            return false
        }
    }

    var body: some View {
        NavigationView {
            Form {
                Section(footer: footer) {
                    TextField("Category Name", text: $text, onCommit: save)
                }
            }
            .navigationBarTitle("Rename Category", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!canSave)
                }
            }
            .alert(isPresented: Binding(
                get: { mergeTarget != nil },
                set: { if !$0 { mergeTarget = nil } }
            )) {
                let target = mergeTarget ?? ""
                return Alert(
                    title: Text(CategoriesViewModel.mergeConfirmationTitle(source: summary.name, target: target)),
                    message: Text(CategoriesViewModel.mergeConfirmationMessage(rideCount: summary.rideCount, target: target)),
                    primaryButton: .default(Text("Merge")) {
                        onMerge(target)
                        presentationMode.wrappedValue.dismiss()
                    },
                    secondaryButton: .cancel()
                )
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    @ViewBuilder
    private var footer: some View {
        switch validation {
        case .duplicate(let existingName):
            Text("'\(existingName)' already exists. Saving merges the two categories.")
        case .empty, .reserved:
            if let message = CategoryName.errorMessage(for: validation) {
                Text(message)
                    .foregroundColor(.red)
            }
        case .valid:
            EmptyView()
        }
    }

    private func save() {
        switch validation {
        case .valid:
            onRename(text)
            presentationMode.wrappedValue.dismiss()
        case .duplicate(let target):
            mergeTarget = target
        case .empty, .reserved:
            break
        }
    }
}

// Picks the category that another category's rides move to
private struct MergeCategorySheet: View {
    let source: CategorySummary
    let targets: [CategorySummary]
    let usingMetric: Bool
    let onMerge: (String) -> Void

    @Environment(\.presentationMode) var presentationMode

    @State private var pendingTarget: CategorySummary? = nil

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Move every ride in '\(source.name)' to")) {
                    ForEach(targets) { target in
                        Button {
                            pendingTarget = target
                        } label: {
                            CategorySummaryRow(summary: target, usingMetric: usingMetric)
                                .foregroundColor(.primary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationBarTitle("Merge into…", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
            .alert(item: $pendingTarget) { target in
                Alert(
                    title: Text(CategoriesViewModel.mergeConfirmationTitle(source: source.name, target: target.name)),
                    message: Text(CategoriesViewModel.mergeConfirmationMessage(rideCount: source.rideCount, target: target.name)),
                    primaryButton: .default(Text("Merge")) {
                        onMerge(target.name)
                        presentationMode.wrappedValue.dismiss()
                    },
                    secondaryButton: .cancel()
                )
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct ManageCategoriesView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            ManageCategoriesView(telemetrySource: .History)
        }
    }
}
