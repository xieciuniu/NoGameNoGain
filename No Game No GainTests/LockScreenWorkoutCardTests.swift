import Foundation
import Testing
@testable import No_Game_No_Gain

@MainActor
struct LockScreenWorkoutCardTests {
    @Test("The card is off until the stored switch is on, and a missing plan does not describe a workout")
    func switchDefaultsOff() {
        let defaults = UserDefaults(suiteName: "LockScreenWorkoutCardTests")!
        defaults.removePersistentDomain(forName: "LockScreenWorkoutCardTests")
        #expect(LockScreenWorkoutCard.isEnabled(defaults: defaults) == false)
        defaults.set(true, forKey: LockScreenWorkoutCard.storageKey)
        #expect(LockScreenWorkoutCard.isEnabled(defaults: defaults))
    }

    @Test("A running card counts from now and a paused card keeps the elapsed clock")
    func stateFollowsTheWorkoutClock() {
        let plan = WatchPlannedSet(
            exerciseName: "Bench",
            weight: 60,
            reps: 8,
            setNumber: 2,
            weightUnset: false,
            restTime: 90
        )
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let running = LockScreenWorkoutCard.makeState(plan: plan, elapsed: 65, running: true, now: now)
        #expect(running.running)
        #expect(running.exerciseName == "Bench")
        #expect(running.weightLabel == "60 kg")
        #expect(running.reps == 8)
        #expect(running.elapsedClock == "1:05")
        #expect(running.timerInterval.lowerBound == now.addingTimeInterval(-65))

        let unset = WatchPlannedSet(
            exerciseName: "Squat",
            weight: 0,
            reps: 5,
            setNumber: 1,
            weightUnset: true,
            restTime: 90
        )
        let paused = LockScreenWorkoutCard.makeState(plan: unset, elapsed: 3600, running: false, now: now)
        #expect(paused.running == false)
        #expect(paused.weightLabel == "No weight yet")
        #expect(paused.elapsedClock == "1:00:00")
    }
}
