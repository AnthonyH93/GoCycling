//
//  TelemetryManager.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2025-04-01.
//

import Foundation
import TelemetryDeck

// Utility class for sending signals to TelemetryDeck
class TelemetryManager {
    
    // Singleton instance of this class
    static let sharedTelemetryManager = TelemetryManager()
    
    // Toggle for collecting telemetry data
    private static var telemetryOn: Bool?

    // Set by setup() before singleton init — gates SDK initialization
    private static var launchEnabled: Bool = true

    // Set after launch to gate signals mid-session without re-initializing
    var userTelemetryEnabled: Bool = true
    
    // Structure for initializing the TelemetryManager
    struct TelemetryManagerConfig {
        let appID: String
    }
    
    private static var config: TelemetryManagerConfig?
    
    class func setup(_ config: TelemetryManagerConfig, enabled: Bool = true) {
        TelemetryManager.config = config
        TelemetryManager.launchEnabled = enabled
    }
    
    private init(){
        // Choose mode based on whether configuration is complete and user has not opted out
        if let config = TelemetryManager.config, TelemetryManager.launchEnabled {
            let telemetryDeckConfig = TelemetryDeck.Config(appID: config.appID)
            telemetryDeckConfig.defaultSignalPrefix = "GoCycling"
            TelemetryDeck.initialize(config: telemetryDeckConfig)
            TelemetryManager.telemetryOn = true
        }
        else {
            TelemetryManager.telemetryOn = false
        }
    }
    
    func sendCyclingSignal(tab: TelemetryTab, action: TelemetryCyclingAction) {
        if (TelemetryManager.telemetryOn ?? false) && userTelemetryEnabled {
            TelemetryDeck.signal(".\(tab).\(action)")
        }
    }

    func sendSettingsSignal(section: TelemetrySettingsSection, action: TelemetrySettingsAction, parameters: [String : String]? = nil) {
        if (TelemetryManager.telemetryOn ?? false) && userTelemetryEnabled {
            if let params = parameters {
                TelemetryDeck.signal(
                    ".\(TelemetryTab.Settings).\(section).\(action)",
                    parameters: params
                )
            }
            else {
                TelemetryDeck.signal(".\(TelemetryTab.Settings).\(section).\(action)")
            }
        }
    }
}

// Enums to control types of signals
enum TelemetryTab: String {
    case Cycle = "Cycle"
    case History = "History"
    case Statistics = "Statistics"
    case Settings = "Settings"
}

enum TelemetryCyclingAction: String {
    // Cycling actions
    case Start = "startPressed"
    case Stop = "stopPressed"
    case ConfirmStop = "confirmStopPressed"
    case Pause = "pausePressed"
    case Resume = "resumePressed"
    // Route actions
    case Save = "savedRouteWithoutCategory"
    case NewSave = "savedRouteWithNewCategory"
    case ExistingSave = "savedRouteWithExistingCategory"
    // History actions
    case FilterClick = "historyFilterClicked"
    case SortClick = "sortOrderClicked"
    case FilterApply = "historyFilterApplied"
    case SortApply = "sortOrderApplied"
    case Click = "clickedOnRoute"
    case EditRoute = "editedRouteName"
    case Delete = "deletedRoute"
    case ExportGPX = "exportedRouteGPX"
    case OpenGPX = "openedGPXFileInApp"
    case EmptyHistoryImportGPX = "importGPXFromEmptyHistoryPressed"
    case OpenShareImage = "openedShareRouteImage"
    case ShareImage = "sharedRouteImage"
    case SharePrivacy = "changedShareImagePrivacyDistance"
    // Category actions
    case OpenManageCategories = "openedManageCategories"
    case RenameCategory = "renamedCategory"
    case MergeCategory = "mergedCategories"
    case DeleteCategory = "removedCategory"
    case OpenCategoryDetail = "openedCategoryDetail"
    case SortCategories = "sortedCategories"
    // Statistics actions
    case OneWeek = "clickedOn1Week"
    case OneMonth = "clickedOn1Month"
    case ThreeMonths = "clickedOn3Months"
    case SixMonths = "clickedOn6Months"
    case YearToDate = "clickedOnYTD"
    case OneYear = "clickedOn1Year"
    case HeatmapView = "clickedOnHeatmap"
    case AwardUnlocked = "unlockedActivityAward"
    case RecordRide = "clickedOnRecordRide"
}

enum TelemetrySettingsSection: String {
    case Customization = "Customization"
    case Metrics = "CyclingMetrics"
    case History = "CyclingHistory"
    case Cycling = "Cycling"
    case Sync = "Sync"
    case Privacy = "Privacy"
    case Reset = "Reset"
}

enum TelemetrySettingsAction: String {
    // Customization actions
    case Colour = "colourChanged"
    case AppIcon = "appIconChanged"
    // Metrics actions
    case Units = "preferredUnitsChanged"
    case MetricsOnMap = "metricsOnMapSwitchPressed"
    // History actions
    case RoutesEnabled = "routeCategorizationEnabledSwitchPressed"
    case DeletionEnabled = "deletionEnabledSwitchPressed"
    case DeletionConfirmtion = "deletionConfirmationSwitchPressed"
    case ExportAllGPX = "exportAllRoutesGPXPressed"
    case ImportGPX = "importRoutesGPXPressed"
    // Cycling actions
    case AutoLock = "disableAutoLockSwitchPressed"
    case AutoPause = "autoPauseSwitchPressed"
    case ClearHistory = "clearLocalHistory"
    // Sync actions
    case iCloud = "iCloudSwitchPressed"
    case Health = "healthSwitchPressed"
    // Reset actions
    case Defaults = "resetToDefaultSettingsPressed"
    case DeleteRoutes = "deleteAllRoutesPressed"
    case DeleteStats = "deleteAllStatisticsPressed"
    // Privacy actions
    case TelemetryOptOut = "telemetryOptOutSwitchPressed"
}
