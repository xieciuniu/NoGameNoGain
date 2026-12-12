import Foundation
import SwiftData
import Testing
@testable import No_Game_No_Gain

@MainActor
struct WorkoutLinkTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([Workout.self, Exercise.self, WorkoutSession.self])
        let configuration = ModelConfiguration(UUID().uuidString, schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func makeSession(in context: ModelContext, name: String, open: Bool) throws -> WorkoutSession {
        let workout = Workout(name: name, exercise: [Exercise(name: "Bench", order: 0)])
        context.insert(workout)
        let session = WorkoutSession(workout: workout, startTime: Date(timeIntervalSince1970: 1_700_000_000))
        session.doneSets = [
            DoneSets(
                exerciseName: "Bench",
                numberOfSet: 1,
                weight: 60,
                reps: 5,
                restTime: 90,
                isDone: true,
                rpe: nil
            )
        ]
        if !open {
            session.endTime = Date(timeIntervalSince1970: 1_700_003_600)
            session.duration = 3600
        }
        context.insert(session)
        try context.save()
        return session
    }

    @Test("Repair copies the live workout name and leaves an open session open")
    func repairKeepsALiveWorkout() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let session = try makeSession(in: context, name: "Push", open: true)
        session.workoutName = ""
        try context.save()

        WorkoutLink.repair(in: context)

        let fresh = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(fresh.title == "Push")
        #expect(fresh.workoutName == "Push")
        #expect(fresh.endTime == nil)
        #expect(fresh.workout.isPlaceholder == false)
        #expect(fresh.displayExerciseCount == 1)
        #expect(TrainingStatsMath.SessionInput(fresh).workoutName == "Push")
    }

    @Test("Repair rebinds a session after its workout row was deleted")
    func repairRebindsADeletedWorkout() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let session = try makeSession(in: context, name: "Push", open: true)
        let workout = session.workout
        session.workoutName = ""
        try context.save()

        context.delete(workout)
        try context.save()

        WorkoutLink.repair(in: context)

        let fresh = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(fresh.title == WorkoutLink.removedTitle)
        #expect(fresh.endTime != nil)
        #expect(fresh.workout.isPlaceholder)
        #expect(fresh.workout.name == WorkoutLink.removedTitle)
        #expect(fresh.workout.exercises.isEmpty)
        #expect(fresh.displayExerciseCount == 1)
        #expect(TrainingStatsMath.SessionInput(fresh).workoutName == WorkoutLink.removedTitle)
        let listed = WorkoutLink.listed(try context.fetch(FetchDescriptor<Workout>()))
        #expect(listed.isEmpty)
    }

    @Test("Deleting a workout keeps its name on the session")
    func deleteKeepsTheName() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let session = try makeSession(in: context, name: "Push", open: false)
        session.workout.name = "Push A"
        let workout = session.workout

        WorkoutLink.delete(workout, in: context)

        let fresh = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(fresh.title == "Push A")
        #expect(fresh.workoutName == "Push A")
        #expect(fresh.endTime != nil)
        #expect(fresh.duration == 3600)
        #expect(fresh.workout.isPlaceholder)
        #expect(fresh.workout.name == WorkoutLink.removedTitle)
        #expect(TrainingStatsMath.SessionInput(fresh).workoutName == "Push A")
        let names = try context.fetch(FetchDescriptor<Workout>()).map(\.name)
        #expect(names == [WorkoutLink.removedTitle])
    }

    @Test("A session with no completed set is left out of history")
    func repairDropsASessionWithNoCompletedSet() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let workout = Workout(name: "Push", exercise: [Exercise(name: "Bench", order: 0)])
        context.insert(workout)
        let session = WorkoutSession(workout: workout, startTime: Date(timeIntervalSince1970: 1_700_000_000))
        session.doneSets = [
            DoneSets(
                exerciseName: "Bench",
                numberOfSet: 1,
                weight: 60,
                reps: 5,
                restTime: 90,
                isDone: false,
                rpe: nil
            )
        ]
        session.endTime = Date(timeIntervalSince1970: 1_700_003_600)
        context.insert(session)
        try context.save()

        context.delete(workout)
        try context.save()
        WorkoutLink.repair(in: context)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        #expect(sessions.isEmpty)
    }

    @Test("Deleting a workout drops a session that never completed a set")
    func deleteDropsASessionWithNoCompletedSet() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let workout = Workout(name: "Pull", exercise: [Exercise(name: "Row", order: 0)])
        context.insert(workout)
        let session = WorkoutSession(workout: workout, startTime: Date(timeIntervalSince1970: 1_700_000_000))
        context.insert(session)
        try context.save()

        WorkoutLink.delete(workout, in: context)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        #expect(sessions.isEmpty)
        let listed = WorkoutLink.listed(try context.fetch(FetchDescriptor<Workout>()))
        #expect(listed.isEmpty)
    }

    @Test("An open session is closed when its workout is deleted")
    func deleteClosesAnOpenSession() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let session = try makeSession(in: context, name: "Pull", open: true)

        WorkoutLink.delete(session.workout, in: context)

        let fresh = try #require(try context.fetch(FetchDescriptor<WorkoutSession>()).first)
        #expect(fresh.endTime != nil)
        #expect(fresh.title == "Pull")
        #expect(fresh.workout.isPlaceholder)
    }
}
