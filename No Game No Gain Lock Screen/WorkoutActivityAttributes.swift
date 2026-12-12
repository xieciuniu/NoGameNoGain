//
//  WorkoutActivityAttributes.swift
//  No Game No Gain
//

import ActivityKit
import Foundation

struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var elapsed: TimeInterval
        var running: Bool
        var referenceDate: Date
        var exerciseName: String
        var weightLabel: String
        var reps: Int

        var timerInterval: ClosedRange<Date> {
            let start = referenceDate.addingTimeInterval(-elapsed)
            return start...Date.distantFuture
        }

        var elapsedClock: String {
            let total = max(0, Int(elapsed.rounded(.down)))
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            let seconds = total % 60
            if hours > 0 {
                return String(format: "%d:%02d:%02d", hours, minutes, seconds)
            }
            return String(format: "%d:%02d", minutes, seconds)
        }
    }
}
