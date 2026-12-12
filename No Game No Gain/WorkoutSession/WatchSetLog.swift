//
//  WatchSetLog.swift
//  No Game No Gain
//

import Foundation

/// The set the Watch is showing. Confirm logs this set on the phone.
struct WatchPlannedSet: Equatable {
    var exerciseName: String
    var weight: Double
    var reps: Int
    var setNumber: Int
    var weightUnset: Bool
    var restTime: TimeInterval

    var weightLabel: String {
        if weightUnset { return "No weight yet" }
        if weight.rounded() == weight {
            return "\(Int(weight)) kg"
        }
        return "\(weight) kg"
    }
}

struct WatchSetRequest: Equatable {
    var id: String
    var exerciseName: String
    var weight: Double
    var reps: Int
    var setNumber: Int
    var weightUnset: Bool
}

/// One tap only opens this prompt. Confirm is a separate action, and leaving the prompt logs nothing.
struct WatchSetPrompt: Equatable {
    var asking = false
    private(set) var plan: WatchPlannedSet?

    mutating func replacePlan(_ plan: WatchPlannedSet?) {
        if plan?.exerciseName != self.plan?.exerciseName || plan?.setNumber != self.plan?.setNumber {
            asking = false
        }
        self.plan = plan
    }

    mutating func tapMarkSet() {
        guard plan != nil else { return }
        asking = true
    }

    mutating func cancel() {
        asking = false
    }

    func makeRequest(id: String) -> WatchSetRequest? {
        guard asking, let plan else { return nil }
        return WatchSetRequest(
            id: id,
            exerciseName: plan.exerciseName,
            weight: plan.weight,
            reps: plan.reps,
            setNumber: plan.setNumber,
            weightUnset: plan.weightUnset
        )
    }
}

enum WatchSetLog {
    /// The next unlogged planned set, starting at the session's current exercise.
    static func plan(for session: WorkoutSession) -> WatchPlannedSet? {
        let exercises = session.workout.exercises.sorted()
        guard !exercises.isEmpty else { return nil }
        let start = min(max(session.currentExerciseIndex, 0), exercises.count - 1)
        let ordered = Array(exercises[start...]) + Array(exercises[..<start])
        for exercise in ordered {
            let logged = session.doneSets.filter { $0.exerciseName == exercise.name }.count
            guard logged < exercise.sets.count else { continue }
            let planned = exercise.sets[logged]
            return WatchPlannedSet(
                exerciseName: exercise.name,
                weight: planned.weightUnset ? 0 : planned.weight,
                reps: planned.reps,
                setNumber: logged + 1,
                weightUnset: planned.weightUnset,
                restTime: exercise.restTime
            )
        }
        return nil
    }

    static func request(from message: [String: Any]) -> WatchSetRequest? {
        guard (message["kind"] as? String) == "confirmSet" else { return nil }
        guard let id = message["req"] as? String, !id.isEmpty else { return nil }
        guard let name = message["ex"] as? String, !name.isEmpty else { return nil }
        guard let reps = intValue(message["reps"]), let setNumber = intValue(message["set"]) else { return nil }
        let weight = doubleValue(message["wt"]) ?? 0
        return WatchSetRequest(
            id: id,
            exerciseName: name,
            weight: weight,
            reps: reps,
            setNumber: setNumber,
            weightUnset: boolValue(message["unset"])
        )
    }

    private static func boolValue(_ value: Any?) -> Bool {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        return false
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }
}
