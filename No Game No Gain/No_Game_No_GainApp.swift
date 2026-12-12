//
//  No_Game_No_GainApp.swift
//  No Game No Gain
//
//  Created by Hubert Wojtowicz on 31/07/2024.
//

import SwiftUI
import SwiftData

@main
struct No_Game_No_GainApp: App {
    
    var body: some Scene {
        WindowGroup {
            StoreRepairGate()
                .preferredColorScheme(.dark)
        }
        .modelContainer(for: [Workout.self, WorkoutSession.self])
    }
}

/// Runs the store repair before `ContentView` is built. `onAppear` is too late:
/// the home screen reads every session's workout while its body is evaluated.
private struct StoreRepairGate: View {
    @Environment(\.modelContext) private var modelContext
    @State private var ready = false

    var body: some View {
        Group {
            if ready {
                ContentView()
            } else {
                Color.black.ignoresSafeArea()
            }
        }
        .task {
            WorkoutLink.repair(in: modelContext)
            ready = true
        }
    }
}
