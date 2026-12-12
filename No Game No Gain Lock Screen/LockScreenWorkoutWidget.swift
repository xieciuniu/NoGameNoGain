//
//  LockScreenWorkoutWidget.swift
//  No Game No Gain Lock Screen
//

import ActivityKit
import SwiftUI
import WidgetKit

struct LockScreenWorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenWorkoutCardView(state: context.state)
                .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    LockScreenWorkoutCardView(state: context.state)
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill")
            } compactTrailing: {
                Text(context.state.exerciseName)
                    .lineLimit(1)
            } minimal: {
                Image(systemName: "dumbbell.fill")
            }
        }
    }
}

struct LockScreenWorkoutCardView: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                elapsed
                Text(state.exerciseName)
                    .font(.headline)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(state.weightLabel)
                    .font(.headline)
                Text("\(state.reps) reps")
                    .font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private var elapsed: some View {
        if state.running {
            Text(timerInterval: state.timerInterval, countsDown: false)
                .font(.title2)
                .monospacedDigit()
        } else {
            Text(state.elapsedClock)
                .font(.title2)
                .monospacedDigit()
        }
    }
}

@main
struct LockScreenWorkoutWidgets: WidgetBundle {
    var body: some Widget {
        LockScreenWorkoutWidget()
    }
}
