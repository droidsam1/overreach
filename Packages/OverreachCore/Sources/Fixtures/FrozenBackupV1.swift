/// What a format-1 backup looks like, with every type and field the app stored when v1 shipped (ADR-0018).
///
/// **Never edit this fixture.** It stands for backups and stores that already exist on users' devices. If a test
/// here fails, a change broke them: make the new field optional or decode it with a default (`decodeIfPresent`),
/// or raise the format version and add a migration step in `BackupCodec.migrate`.
public enum FrozenBackupV1 {
    public static let fixture = #"""
        {
          "appVersion" : "0.1.0",
          "checkIns" : [
            {
              "day" : {
                "day" : 21,
                "month" : 9,
                "year" : 2026
              },
              "energy" : 3,
              "isSick" : false,
              "note" : "Tired",
              "soreness" : 2
            }
          ],
          "createdAt" : 811700000,
          "exercises" : [
            {
              "aliases" : [
                "Hip thrust"
              ],
              "equipment" : "machine",
              "id" : "00000000-0000-4000-8000-000000000001",
              "isCustom" : true,
              "name" : "Hip Thrust (Machine)",
              "primaryMuscles" : [
                "glutes"
              ],
              "secondaryMuscles" : [
                "hamstrings"
              ]
            }
          ],
          "formatVersion" : 1,
          "profile" : {
            "birthYear" : 1990,
            "bodyMassKg" : 80.5,
            "cycleTracking" : "off",
            "declaredBlocks" : [
              {
                "focus" : "strength",
                "isDeclared" : true,
                "plannedWeeks" : 6,
                "start" : {
                  "day" : 1,
                  "month" : 11,
                  "year" : 2026
                }
              }
            ],
            "effortScale" : "repsInReserve",
            "goal" : {
              "kind" : "strength",
              "priorityLifts" : [
                "00000000-0000-4000-8000-000000000001"
              ],
              "targetDate" : {
                "day" : 1,
                "month" : 3,
                "year" : 2027
              }
            },
            "maxHeartRate" : 190,
            "restingHeartRate" : 52,
            "sex" : "male",
            "walkingRoutine" : {
              "canRunDuringWalks" : false,
              "flexibleSplit" : true,
              "hasDog" : true,
              "usualWalksPerDay" : 2,
              "walksAreFixed" : false
            }
          },
          "progressionSettings" : [
            {
              "exerciseID" : "00000000-0000-4000-8000-000000000001",
              "settings" : {
                "focus" : "hypertrophy",
                "incrementKg" : 2.5,
                "isMainLift" : true,
                "scheme" : {
                  "doubleProgression" : {
                    "maxReps" : 12,
                    "minReps" : 8,
                    "sets" : 3,
                    "targetRPE" : 8.5
                  }
                }
              }
            },
            {
              "exerciseID" : "00000000-0000-4000-8000-000000000002",
              "settings" : {
                "incrementKg" : 1.25,
                "isMainLift" : false,
                "scheme" : {
                  "repCycle" : {
                    "repBlocks" : [
                      12,
                      8,
                      5
                    ],
                    "sets" : 4,
                    "targetRPE" : 8
                  }
                }
              }
            },
            {
              "exerciseID" : "00000000-0000-4000-8000-000000000003",
              "settings" : {
                "incrementKg" : 2.5,
                "isMainLift" : false,
                "scheme" : {
                  "linearLoad" : {
                    "reps" : 5,
                    "sets" : 5,
                    "targetRPE" : 8
                  }
                }
              }
            },
            {
              "exerciseID" : "00000000-0000-4000-8000-000000000004",
              "settings" : {
                "focus" : "strength",
                "incrementKg" : 0,
                "isMainLift" : false,
                "scheme" : {
                  "rpeBased" : {
                    "reps" : 4,
                    "sets" : 4,
                    "targetRPE" : 8
                  }
                }
              }
            }
          ],
          "routines" : [
            {
              "exerciseIDs" : [
                "00000000-0000-4000-8000-000000000001"
              ],
              "focus" : "strength",
              "id" : "00000000-0000-4000-8000-000000000030",
              "name" : "Push A"
            }
          ],
          "sessions" : [
            {
              "entries" : [
                {
                  "countsForProgression" : true,
                  "exerciseID" : "00000000-0000-4000-8000-000000000001",
                  "id" : "00000000-0000-4000-8000-000000000021",
                  "sets" : [
                    {
                      "distanceMeters" : 0,
                      "durationSeconds" : 30,
                      "id" : "00000000-0000-4000-8000-000000000022",
                      "kind" : "working",
                      "reps" : 5,
                      "weightKg" : 100
                    }
                  ]
                }
              ],
              "id" : "00000000-0000-4000-8000-000000000020",
              "name" : "Legs",
              "source" : "strongImport",
              "startedAt" : 811606400
            },
            {
              "endedAt" : 811696400,
              "entries" : [
                {
                  "countsForProgression" : true,
                  "exerciseID" : "00000000-0000-4000-8000-000000000001",
                  "id" : "00000000-0000-4000-8000-000000000011",
                  "notes" : "Felt strong",
                  "sets" : [
                    {
                      "completedAt" : 811693100,
                      "id" : "00000000-0000-4000-8000-000000000012",
                      "kind" : "warmup",
                      "reps" : 5,
                      "weightKg" : 40
                    },
                    {
                      "completedAt" : 811693400,
                      "id" : "00000000-0000-4000-8000-000000000013",
                      "kind" : "working",
                      "reps" : 8,
                      "rpe" : 8.5,
                      "weightKg" : 80
                    }
                  ]
                },
                {
                  "countsForProgression" : false,
                  "exerciseID" : "00000000-0000-4000-8000-000000000001",
                  "id" : "00000000-0000-4000-8000-000000000014",
                  "sets" : [
                    {
                      "id" : "00000000-0000-4000-8000-000000000015",
                      "kind" : "dropSet",
                      "reps" : 6,
                      "rpe" : 9,
                      "weightKg" : 60
                    }
                  ]
                }
              ],
              "focus" : "strength",
              "id" : "00000000-0000-4000-8000-000000000010",
              "name" : "Push A",
              "notes" : "Slept badly",
              "sessionRPE" : 8,
              "source" : "app",
              "startedAt" : 811692800
            }
          ]
        }
        """#
}
