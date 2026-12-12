//
//  LockScreenWorkoutCard.swift
//  No Game No Gain
//

import ActivityKit
import Foundation

/// The Lock Screen card for the open workout. Off until the user turns the switch on.
@MainActor
enum LockScreenWorkoutCard {
    static let storageKey = "lockScreenWorkoutCard"

    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: storageKey)
    }

    static func makeState(
        plan: WatchPlannedSet,
        elapsed: TimeInterval,
        running: Bool,
        now: Date
    ) -> WorkoutActivityAttributes.ContentState {
        WorkoutActivityAttributes.ContentState(
            elapsed: max(0, elapsed),
            running: running,
            referenceDate: now,
            exerciseName: plan.exerciseName,
            weightLabel: plan.weightLabel,
            reps: plan.reps
        )
    }

    static func sync(
        enabled: Bool,
        plan: WatchPlannedSet?,
        elapsed: TimeInterval,
        running: Bool,
        now: Date
    ) {
        guard enabled, let plan else {
            endAll()
            return
        }
        let state = makeState(plan: plan, elapsed: elapsed, running: running, now: now)
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity = Activity<WorkoutActivityAttributes>.activities.first {
            Task { await activity.update(content) }
        } else {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            let attributes = WorkoutActivityAttributes()
            Task {
                _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
            }
        }
    }

    static func endAll() {
        for activity in Activity<WorkoutActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
