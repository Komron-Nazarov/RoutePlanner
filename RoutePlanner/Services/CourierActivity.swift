//
//  CourierActivity.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import ActivityKit
import Foundation

/// "Stop 4 of 12" on the lock screen.
@MainActor
enum CourierActivity {
    static func show(_ state: DeliveryAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: state.arrival.addingTimeInterval(3_600))
        if Activity<DeliveryAttributes>.activities.isEmpty {
            _ = try? Activity.request(attributes: DeliveryAttributes(appName: AppInfo.displayName), content: content)
        } else {
            Task {
                for activity in Activity<DeliveryAttributes>.activities { await activity.update(content) }
            }
        }
    }

    static func end() {
        Task {
            for activity in Activity<DeliveryAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
