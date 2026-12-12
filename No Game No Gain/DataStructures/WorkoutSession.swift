//
//  WorkoutSession.swift
//  No Game No Gain
//
//  Created by Hubert Wojtowicz on 9/18/24.W
//

import Foundation
import SwiftData

struct DoneSets: Codable, Comparable, Identifiable {
    var id = UUID()
    var exerciseName: String
    var numberOfSet: Int
    var weight: Double
    var reps: Int
    var restTime: Double
    var isDone: Bool
    var rpe: Int?
    var weightUnset: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, exerciseName, numberOfSet, weight, reps, restTime, isDone, rpe, weightUnset
    }

    init(
        id: UUID = UUID(),
        exerciseName: String,
        numberOfSet: Int,
        weight: Double,
        reps: Int,
        restTime: Double,
        isDone: Bool,
        rpe: Int?,
        weightUnset: Bool = false
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.numberOfSet = numberOfSet
        self.weight = weight
        self.reps = reps
        self.restTime = restTime
        self.isDone = isDone
        self.rpe = rpe
        self.weightUnset = weightUnset
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        exerciseName = try container.decode(String.self, forKey: .exerciseName)
        numberOfSet = try container.decode(Int.self, forKey: .numberOfSet)
        weight = try container.decode(Double.self, forKey: .weight)
        reps = try container.decode(Int.self, forKey: .reps)
        restTime = try container.decode(Double.self, forKey: .restTime)
        isDone = try container.decode(Bool.self, forKey: .isDone)
        rpe = try container.decodeIfPresent(Int.self, forKey: .rpe)
        weightUnset = try container.decodeIfPresent(Bool.self, forKey: .weightUnset) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(exerciseName, forKey: .exerciseName)
        try container.encode(numberOfSet, forKey: .numberOfSet)
        try container.encode(weight, forKey: .weight)
        try container.encode(reps, forKey: .reps)
        try container.encode(restTime, forKey: .restTime)
        try container.encode(isDone, forKey: .isDone)
        try container.encodeIfPresent(rpe, forKey: .rpe)
        try container.encode(weightUnset, forKey: .weightUnset)
    }

    static func < (lhs: DoneSets, rhs: DoneSets) -> Bool {
        return (lhs.exerciseName, lhs.numberOfSet) < (rhs.exerciseName, rhs.numberOfSet)
    }
}


@Model
class WorkoutSession {
    var id: UUID = UUID()
    var workout: Workout
    /// Name kept after the workout row is gone. While the row exists, `title` reads the live name.
    var workoutName: String = ""
    var startTime: Date
    var endTime: Date? = nil
    var doneSets: [DoneSets] = []
    /// Index into `workout.exercises` sorted by `order`. The set index stays derived from `doneSets`.
    var currentExerciseIndex: Int = 0
    var duration: TimeInterval = 0
    var personalRecords: Int = 0
    /// Effort from 1 to 10 chosen on the phone summary. Nil when the Watch ends the session.
    var effort: Int? = nil
    /// Session average and highest heart rate, in beats per minute. Nil when the Watch sent no samples.
    var averageHeartRateBPM: Double? = nil
    var maximumHeartRateBPM: Double? = nil
    
    init(workout: Workout, startTime: Date) {
        let name = workout.name
        self.workout = workout
        self.workoutName = name
        self.startTime = startTime
    }

    /// Live workout name, or the stored name when that row is gone.
    var title: String {
        if workout.isDeleted || workout.isPlaceholder {
            return workoutName.isEmpty ? WorkoutLink.removedTitle : workoutName
        }
        return workout.name
    }

    /// Planned exercise count when the workout row is still alive. Otherwise, exercises that were logged.
    var displayExerciseCount: Int {
        if workout.isDeleted || workout.isPlaceholder {
            return Set(doneSets.map(\.exerciseName).filter { !$0.isEmpty }).count
        }
        return workout.exercises.count
    }
}

extension WorkoutSession {
    func totalWeight() -> Double {
        return doneSets.reduce(0) { $0 + $1.weight }
    }
}

/// Keeps `WorkoutSession.workout` pointed at a row that still exists.
///
/// Deleting a workout used to leave the required relationship on a missing row.
/// The next read of `Workout.name` then trapped. Repair runs before any screen
/// reads a session, and delete copies the name across before the row goes away.
@MainActor
enum WorkoutLink {
    static let removedTitle = "Removed workout"

    static func listed(_ workouts: [Workout]) -> [Workout] {
        workouts.filter { !$0.isDeleted && !$0.isPlaceholder }
    }

    static func repair(in context: ModelContext) {
        let workouts = fetchWorkouts(in: context)
        let liveByID = Dictionary(uniqueKeysWithValues: workouts.map { ($0.persistentModelID, $0) })
        let sessions = fetchSessions(in: context)
        var placeholder: Workout?
        var discard: [WorkoutSession] = []
        var didChange = false

        for session in sessions {
            let linked = session.workout
            let linkedID = linked.persistentModelID
            if !linked.isDeleted, let live = liveByID[linkedID] {
                if live.isPlaceholder, !hasCompletedSet(session) {
                    discard.append(session)
                    didChange = true
                    continue
                }
                if !live.isPlaceholder, session.workoutName != live.name {
                    session.workoutName = live.name
                    didChange = true
                }
                if linked !== live {
                    session.workout = live
                    didChange = true
                }
                if live.isPlaceholder, session.endTime == nil {
                    session.endTime = Date()
                    didChange = true
                }
            } else if !hasCompletedSet(session) {
                discard.append(session)
                didChange = true
            } else {
                if session.workoutName.isEmpty {
                    session.workoutName = removedTitle
                    didChange = true
                }
                let standIn = placeholder ?? placeholderWorkout(among: workouts, in: context)
                placeholder = standIn
                if linked.isDeleted || linkedID != standIn.persistentModelID {
                    session.workout = standIn
                    didChange = true
                }
                if session.endTime == nil {
                    session.endTime = Date()
                    didChange = true
                }
            }
        }

        for session in discard {
            context.delete(session)
        }
        save(context, because: didChange)
    }

    static func delete(_ workout: Workout, in context: ModelContext) {
        guard !workout.isDeleted else { return }
        let removedID = workout.persistentModelID
        let name = workout.name
        let workouts = fetchWorkouts(in: context)
        let sessions = fetchSessions(in: context)
        var keepers: [WorkoutSession] = []
        var discard: [WorkoutSession] = []

        for session in sessions {
            let linked = session.workout
            let linkedID = linked.persistentModelID
            guard linkedID == removedID || linked.isDeleted else { continue }
            if hasCompletedSet(session) {
                keepers.append(session)
            } else {
                discard.append(session)
            }
        }

        if !keepers.isEmpty {
            let standIn = placeholderWorkout(among: workouts, in: context, excluding: removedID)
            for session in keepers {
                session.workoutName = name
                session.workout = standIn
                if session.endTime == nil {
                    session.endTime = Date()
                }
            }
        }
        for session in discard {
            context.delete(session)
        }

        context.delete(workout)
        save(context, because: true)
    }

    /// A failed set is logged, but it is not a completed set. Those sessions stay out of history.
    private static func hasCompletedSet(_ session: WorkoutSession) -> Bool {
        session.doneSets.contains { $0.isDone }
    }

    private static func placeholderWorkout(
        among workouts: [Workout],
        in context: ModelContext,
        excluding excluded: PersistentIdentifier? = nil
    ) -> Workout {
        if let existing = workouts.first(where: { workout in
            workout.isPlaceholder && !workout.isDeleted && workout.persistentModelID != excluded
        }) {
            return existing
        }
        let created = Workout(name: removedTitle, exercise: [])
        created.isPlaceholder = true
        context.insert(created)
        return created
    }

    private static func fetchWorkouts(in context: ModelContext) -> [Workout] {
        (try? context.fetch(FetchDescriptor<Workout>())) ?? []
    }

    private static func fetchSessions(in context: ModelContext) -> [WorkoutSession] {
        (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
    }

    private static func save(_ context: ModelContext, because didChange: Bool) {
        guard didChange else { return }
        do {
            try context.save()
        } catch {
            print("WorkoutLink save failed: \(error)")
        }
    }
}
