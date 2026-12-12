import Foundation
import SwiftData
import Testing
@testable import No_Game_No_Gain

@MainActor
struct WatchSetLogTests {
    private func makeManager() -> WorkoutNotificationManager {
        WorkoutNotificationManager(
            settings: NotificationSettings(),
            scheduler: RecordingNotificationScheduler()
        )
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([Workout.self, Exercise.self, WorkoutSession.self])
        let configuration = ModelConfiguration(UUID().uuidString, schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func makeExercise(name: String, order: Int, sets: [(reps: Int, weight: Double)], unset: Bool = false) -> Exercise {
        let exercise = Exercise(name: name, order: order)
        exercise.sets = sets.map { planned in
            OneSet(reps: planned.reps, weight: planned.weight, progress: true, weightUnset: unset)
        }
        exercise.restTime = 90
        return exercise
    }

    private func makeSession(in context: ModelContext, unset: Bool = false) throws -> WorkoutSession {
        let squat = makeExercise(name: "Squat", order: 0, sets: [(reps: 5, weight: 100)], unset: unset)
        let bench = makeExercise(name: "Bench", order: 1, sets: [(reps: 8, weight: 60), (reps: 6, weight: 70)])
        let workout = Workout(name: "Push", exercise: [squat, bench])
        context.insert(workout)
        let session = WorkoutSession(workout: workout, startTime: Date(timeIntervalSince1970: 1_700_000_000))
        context.insert(session)
        try context.save()
        return session
    }

    private func preparedModel(_ session: WorkoutSession) -> WorkoutView.WorkoutViewModel {
        let viewModel = WorkoutView.WorkoutViewModel(workoutSession: session, notifications: makeManager())
        viewModel.begin()
        viewModel.setWeightRepsSet()
        return viewModel
    }

    @Test("A no-weight set is labeled for the Watch")
    func noWeightPlan() throws {
        let container = try makeContainer()
        let session = try makeSession(in: container.mainContext, unset: true)
        let plan = try #require(WatchSetLog.plan(for: session))
        #expect(plan.exerciseName == "Squat")
        #expect(plan.weightUnset)
        #expect(plan.weightLabel == "No weight yet")
        #expect(plan.setNumber == 1)
        #expect(plan.reps == 5)
    }

    @Test("Cancel and leaving the prompt do not make a log request")
    func cancelLogsNothing() throws {
        let container = try makeContainer()
        let session = try makeSession(in: container.mainContext)
        var prompt = WatchSetPrompt()
        prompt.replacePlan(WatchSetLog.plan(for: session))
        prompt.tapMarkSet()
        #expect(prompt.makeRequest(id: "once") != nil)
        prompt.cancel()
        #expect(prompt.makeRequest(id: "once") == nil)

        prompt.tapMarkSet()
        prompt.replacePlan(WatchPlannedSet(
            exerciseName: "Bench",
            weight: 60,
            reps: 8,
            setNumber: 1,
            weightUnset: false,
            restTime: 90
        ))
        #expect(prompt.asking == false)
        #expect(prompt.makeRequest(id: "left") == nil)
        #expect(session.doneSets.isEmpty)
    }

    @Test("Confirm logs one done set and the next confirm of that request does not")
    func confirmLogsOnceAndDuplicateDoesNot() throws {
        let container = try makeContainer()
        let session = try makeSession(in: container.mainContext)
        let viewModel = preparedModel(session)
        let request = WatchSetRequest(
            id: "req-1",
            exerciseName: "Squat",
            weight: 100,
            reps: 5,
            setNumber: 1,
            weightUnset: false
        )

        let next = viewModel.confirmPlannedSetFromWatch(request)
        #expect(session.doneSets.count == 1)
        #expect(session.doneSets[0].isDone)
        #expect(session.doneSets[0].exerciseName == "Squat")
        #expect(session.doneSets[0].weight == 100)
        #expect(session.doneSets[0].reps == 5)
        #expect(next?.exerciseName == "Bench")
        #expect(next?.setNumber == 1)
        #expect(viewModel.exerciseName == "Bench")

        let again = viewModel.confirmPlannedSetFromWatch(request)
        #expect(session.doneSets.count == 1)
        #expect(again?.exerciseName == "Bench")
    }

    @Test("A confirm message is ignored until the workout screen handles a new request")
    func requestParser() {
        let parsed = WatchSetLog.request(from: [
            "kind": "confirmSet",
            "req": "abc",
            "ex": "Bench",
            "wt": 60.0,
            "reps": 8,
            "set": 1,
            "unset": false
        ])
        #expect(parsed?.exerciseName == "Bench")
        #expect(parsed?.setNumber == 1)
        #expect(WatchSetLog.request(from: ["kind": "clock"]) == nil)
    }
}
