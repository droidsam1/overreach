import Foundation

// swiftlint:disable file_length

extension PlanMessage {
    /// JSON Schema (draft 2020-12) of `overreach.plan` v2, the current version. The same text is published in
    /// the revision named by `schemaURL`. Tests check parity with the published file and the importer.
    public static let jsonSchema = """
        {
          "$schema": "https://json-schema.org/draft/2020-12/schema",
          "$id": "\(schemaURL)",
          "title": "overreach.plan v2",
          "description": "Routines, settings, blocks, a hybrid goal and runs. Exercise names come from the catalog.",
          "type": "object",
          "required": [
            "format",
            "version"
          ],
          "additionalProperties": false,
          "properties": {
            "format": {
              "const": "overreach.plan"
            },
            "version": {
              "const": 2
            },
            "mode": {
              "enum": [
                "replace",
                "extend"
              ],
              "default": "replace",
              "description": "replace: overwrite planned blocks and runs from the start. extend: add after them."
            },
            "routines": {
              "type": "array",
              "items": {
                "$ref": "#/$defs/routine"
              }
            },
            "exerciseSettings": {
              "type": "array",
              "items": {
                "$ref": "#/$defs/exerciseSettings"
              }
            },
            "blocks": {
              "type": "array",
              "description": "Training blocks in order. Each starts when the previous one ends.",
              "items": {
                "$ref": "#/$defs/block"
              }
            },
            "startDate": {
              "type": "string",
              "format": "date",
              "description": "First day of the first block (YYYY-MM-DD). Absent: the day of the import."
            },
            "goal": {
              "$ref": "#/$defs/goal"
            },
            "runs": {
              "type": "array",
              "description": "Planned runs, each on a day or on a week and weekday of the plan.",
              "items": {
                "$ref": "#/$defs/run"
              }
            }
          },
          "$defs": {
            "focus": {
              "enum": [
                "strength",
                "hypertrophy",
                "mixed",
                "endurance"
              ]
            },
            "reps": {
              "type": "integer",
              "minimum": 1,
              "maximum": 50
            },
            "routine": {
              "type": "object",
              "required": [
                "name",
                "exercises"
              ],
              "additionalProperties": false,
              "properties": {
                "id": {
                  "type": "string",
                  "minLength": 1,
                  "description": "Stable key: keep it when revising the routine."
                },
                "name": {
                  "type": "string",
                  "minLength": 1
                },
                "focus": {
                  "$ref": "#/$defs/focus"
                },
                "exercises": {
                  "type": "array",
                  "minItems": 1,
                  "items": {
                    "type": "string",
                    "minLength": 1
                  }
                },
                "maxDurationMinutes": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 1440,
                  "description": "Optional session time limit in minutes, checked in the import preview."
                },
                "prescriptions": {
                  "type": "array",
                  "description": "Sets and reps for exercises of this routine only, instead of exerciseSettings.",
                  "items": {
                    "$ref": "#/$defs/prescription"
                  }
                },
                "kind": {
                  "enum": [
                    "strength",
                    "skill",
                    "mobility"
                  ],
                  "default": "strength",
                  "description": "skill and mobility routines usually go in a block's optionalRoutines."
                },
                "skillGoal": {
                  "$ref": "#/$defs/skillGoal"
                }
              },
              "allOf": [{
                "if": { "required": ["skillGoal"] },
                "then": { "properties": { "kind": { "const": "skill" } } }
              }]
            },
            "skillGoal": {
              "type": "object",
              "additionalProperties": false,
              "required": ["measure", "target"],
              "properties": {
                "measure": { "enum": ["holdSeconds", "reps", "level"] },
                "exercise": { "type": "string", "minLength": 1 },
                "levels": {
                  "type": "array", "minItems": 2, "maxItems": 50,
                  "items": { "type": "string", "minLength": 1 }
                },
                "target": { "type": "integer", "minimum": 1, "maximum": 600 }
              },
              "oneOf": [
                {
                  "properties": { "measure": { "const": "holdSeconds" }, "target": { "maximum": 600 } },
                  "required": ["measure", "exercise"]
                },
                {
                  "properties": { "measure": { "const": "reps" }, "target": { "maximum": 50 } },
                  "required": ["measure", "exercise"]
                },
                {
                  "properties": { "measure": { "const": "level" }, "target": { "maximum": 50 } },
                  "required": ["measure", "levels"]
                }
              ],
              "description": "Optional measurable target for a skill routine. levels are ordered easiest first."
            },
            "prescription": {
              "type": "object",
              "required": [
                "exercise"
              ],
              "additionalProperties": false,
              "properties": {
                "exercise": {
                  "type": "string",
                  "minLength": 1,
                  "description": "One of the routine's exercises."
                },
                "restSeconds": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 900,
                  "description": "Rest between working sets in seconds. Omit to use the app's standard rest."
                },
                "scheme": {
                  "$ref": "#/$defs/scheme"
                },
                "hold": {
                  "$ref": "#/$defs/hold"
                }
              },
              "oneOf": [
                {
                  "required": [
                    "scheme"
                  ]
                },
                {
                  "required": [
                    "hold"
                  ]
                }
              ]
            },
            "block": {
              "type": "object",
              "required": [
                "focus",
                "weeks"
              ],
              "additionalProperties": false,
              "properties": {
                "id": {
                  "type": "string",
                  "minLength": 1,
                  "description": "Stable key: in extend mode it updates that block."
                },
                "name": {
                  "type": "string",
                  "minLength": 1
                },
                "focus": {
                  "$ref": "#/$defs/focus"
                },
                "weeks": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 52
                },
                "routines": {
                  "type": "array",
                  "description": "Routine ids (or names) trained in this block, in rotation order.",
                  "items": {
                    "type": "string",
                    "minLength": 1
                  }
                },
                "isDeload": {
                  "type": "boolean",
                  "description": "Mark a reduced-workload block for comparison with the preceding block."
                },
                "sessionsPerWeek": {
                  "type": "integer",
                  "minimum": 0,
                  "maximum": 14,
                  "description": "Target strength sessions a week; 0: no strength. Absent: one per routine."
                },
                "minSessionsPerWeek": {
                  "type": "integer",
                  "minimum": 0,
                  "maximum": 14,
                  "description": "Fewest strength sessions a week that count as done. Absent: sessionsPerWeek."
                },
                "maxSessionsPerWeek": {
                  "type": "integer",
                  "minimum": 0,
                  "maximum": 14,
                  "description": "Most strength sessions a week the app offers. Absent: no limit."
                },
                "optionalRoutines": {
                  "type": "array",
                  "description": "Routine ids (or names) offered as extras, e.g. mobility. Never counted as missed.",
                  "items": {
                    "type": "string",
                    "minLength": 1
                  }
                },
                "runSessions": {
                  "type": "array",
                  "description": "Weekly runs without a date; the app picks the days. Needs the block id.",
                  "items": {
                    "$ref": "#/$defs/runSession"
                  }
                },
                "weekAdjustments": {
                  "type": "array",
                  "description": "Weeks of the block with other sets, efforts or run doses.",
                  "items": {
                    "$ref": "#/$defs/weekAdjustment"
                  }
                },
                "strengthWindows": {
                  "type": "array",
                  "description": "Eligible strength ranges by routine occurrence. These do not book calendar days.",
                  "items": {
                    "$ref": "#/$defs/strengthWindow"
                  }
                }
              }
            },
            "exerciseSettings": {
              "type": "object",
              "required": [
                "exercise"
              ],
              "additionalProperties": false,
              "properties": {
                "exercise": {
                  "type": "string",
                  "minLength": 1
                },
                "focus": {
                  "$ref": "#/$defs/focus"
                },
                "scheme": {
                  "$ref": "#/$defs/scheme"
                },
                "incrementKg": {
                  "type": "number",
                  "minimum": 0,
                  "maximum": 20
                },
                "isMainLift": {
                  "type": "boolean"
                }
              }
            },
            "scheme": {
              "type": "object",
              "required": [
                "type",
                "sets"
              ],
              "additionalProperties": false,
              "properties": {
                "type": {
                  "enum": [
                    "doubleProgression",
                    "linearLoad",
                    "repCycle",
                    "rpeBased"
                  ]
                },
                "sets": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 10
                },
                "minReps": {
                  "$ref": "#/$defs/reps"
                },
                "maxReps": {
                  "$ref": "#/$defs/reps"
                },
                "reps": {
                  "$ref": "#/$defs/reps"
                },
                "repBlocks": {
                  "type": "array",
                  "minItems": 1,
                  "items": {
                    "$ref": "#/$defs/reps"
                  }
                },
                "targetRPE": {
                  "type": "number",
                  "minimum": 5,
                  "maximum": 10,
                  "default": 8,
                  "description": "Reps-in-reserve scale: 8 means about 2 reps left."
                }
              },
              "allOf": [
                {
                  "if": {
                    "properties": {
                      "type": {
                        "const": "doubleProgression"
                      }
                    }
                  },
                  "then": {
                    "required": [
                      "minReps",
                      "maxReps"
                    ]
                  }
                },
                {
                  "if": {
                    "properties": {
                      "type": {
                        "enum": [
                          "linearLoad",
                          "rpeBased"
                        ]
                      }
                    }
                  },
                  "then": {
                    "required": [
                      "reps"
                    ]
                  }
                },
                {
                  "if": {
                    "properties": {
                      "type": {
                        "const": "repCycle"
                      }
                    }
                  },
                  "then": {
                    "required": [
                      "repBlocks"
                    ]
                  }
                }
              ]
            },
            "goal": {
              "type": "object",
              "additionalProperties": false,
              "description": "Goal changes. Fields left out keep their value.",
              "properties": {
                "kind": {
                  "enum": [
                    "strength",
                    "hypertrophy",
                    "general",
                    "hybrid"
                  ]
                },
                "priority": {
                  "enum": [
                    "balanced",
                    "running",
                    "strength"
                  ],
                  "description": "Hybrid goal only."
                },
                "targetDate": {
                  "type": "string",
                  "format": "date"
                },
                "priorityLifts": {
                  "type": "array",
                  "description": "Exercise names from the catalog.",
                  "items": {
                    "type": "string",
                    "minLength": 1
                  }
                },
                "running": {
                  "$ref": "#/$defs/runningGoal"
                }
              }
            },
            "runningGoal": {
              "type": "object",
              "required": [
                "distanceMeters"
              ],
              "additionalProperties": false,
              "description": "Hybrid goal only: the run to achieve.",
              "properties": {
                "distanceMeters": {
                  "type": "integer",
                  "minimum": 100,
                  "maximum": 1000000
                },
                "targetSeconds": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 604800
                },
                "aimsForPainFree": {
                  "type": "boolean",
                  "description": "Met only by a run without pain."
                },
                "continuous": {
                  "type": "boolean",
                  "description": "Met only by a recording that shows the distance run without walk breaks."
                }
              }
            },
            "run": {
              "type": "object",
              "additionalProperties": false,
              "properties": {
                "id": {
                  "type": "string",
                  "minLength": 1,
                  "description": "Stable key, or a runningSchedule id."
                },
                "day": {
                  "type": "string",
                  "format": "date",
                  "description": "YYYY-MM-DD, or use week and weekday."
                },
                "week": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 104,
                  "description": "Week 1 is the 7 days from the plan's start."
                },
                "weekday": {
                  "$ref": "#/$defs/weekday"
                },
                "purpose": {
                  "enum": [
                    "easy",
                    "intervals",
                    "tempo",
                    "threshold",
                    "long",
                    "race",
                    "rest"
                  ]
                },
                "durationMinutes": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 1440,
                  "description": "Walk breaks included."
                },
                "distanceMeters": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 1000000,
                  "description": "Whole session, walk breaks included."
                },
                "prescription": {
                  "$ref": "#/$defs/runPrescription"
                },
                "racePriority": {
                  "enum": [
                    "primary",
                    "secondary"
                  ]
                },
                "remove": {
                  "type": "boolean",
                  "description": "Removes the run with this id."
                },
                "required": {
                  "type": "boolean",
                  "default": true,
                  "description": "false: optional, never missed or rescheduled."
                }
              },
              "if": {
                "required": [
                  "remove"
                ],
                "properties": {
                  "remove": {
                    "const": true
                  }
                }
              },
              "then": {
                "required": [
                  "id"
                ]
              },
              "else": {
                "required": [
                  "purpose"
                ],
                "oneOf": [
                  {
                    "required": [
                      "day"
                    ]
                  },
                  {
                    "required": [
                      "week",
                      "weekday"
                    ]
                  }
                ]
              }
            },
            "runPrescription": {
              "type": "object",
              "additionalProperties": false,
              "properties": {
                "repetitions": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 100
                },
                "recoverySeconds": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 3600
                },
                "intensityBasis": {
                  "enum": [
                    "pace",
                    "heartRateZone",
                    "perceivedEffort"
                  ]
                },
                "intensityTarget": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 86400,
                  "description": "s/km for pace, else 1-10."
                },
                "warmUpMinutes": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 120
                },
                "coolDownMinutes": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 120
                },
                "workSeconds": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 3600,
                  "description": "Each repetition, by time."
                },
                "workMeters": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 100000,
                  "description": "Each repetition, by distance."
                },
                "recoveryMeters": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 100000
                },
                "recovery": {
                  "enum": [
                    "walk",
                    "jog",
                    "stand"
                  ],
                  "description": "How recoveries are spent; run/walk uses walk."
                }
              },
              "dependentRequired": {
                "workSeconds": [
                  "repetitions"
                ],
                "workMeters": [
                  "repetitions"
                ],
                "recoveryMeters": [
                  "repetitions"
                ],
                "recovery": [
                  "repetitions"
                ]
              }
            },
            "weekday": {
              "enum": [
                "monday",
                "tuesday",
                "wednesday",
                "thursday",
                "friday",
                "saturday",
                "sunday"
              ]
            },
            "hold": {
              "type": "object",
              "required": [
                "sets",
                "seconds"
              ],
              "additionalProperties": false,
              "description": "Timed sets of a hold exercise. The app progresses the hold from the logged times.",
              "properties": {
                "sets": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 10
                },
                "seconds": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 600
                }
              }
            },
            "runSession": {
              "type": "object",
              "required": [
                "purpose"
              ],
              "additionalProperties": false,
              "properties": {
                "id": {
                  "type": "string",
                  "minLength": 1,
                  "description": "Stable key within the block."
                },
                "purpose": {
                  "enum": [
                    "easy",
                    "intervals",
                    "tempo",
                    "threshold",
                    "long"
                  ]
                },
                "durationMinutes": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 1440,
                  "description": "Walk breaks included."
                },
                "distanceMeters": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 1000000,
                  "description": "Whole session, walk breaks included."
                },
                "prescription": {
                  "$ref": "#/$defs/runPrescription"
                },
                "required": {
                  "type": "boolean",
                  "default": true,
                  "description": "false: optional, never missed."
                },
                "preferredDays": {
                  "type": "array",
                  "items": {
                    "$ref": "#/$defs/weekday"
                  },
                  "description": "Tried first, in order."
                },
                "avoidDayAfterLowerBody": {
                  "type": "boolean",
                  "description": "Never the day after a dated lower-body strength session."
                }
              }
            },
            "weekAdjustment": {
              "type": "object",
              "required": [
                "week"
              ],
              "additionalProperties": false,
              "properties": {
                "week": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 52,
                  "description": "Week of the block, from 1."
                },
                "setsMultiplier": {
                  "type": "number",
                  "minimum": 0.25,
                  "maximum": 2,
                  "description": "Working sets times this."
                },
                "rpeOffset": {
                  "type": "number",
                  "minimum": -3,
                  "maximum": 2,
                  "description": "Added to each target RPE."
                },
                "runDoseMultiplier": {
                  "type": "number",
                  "minimum": 0.25,
                  "maximum": 2,
                  "description": "Duration and distance of the block's runSessions times this."
                },
                "routineVariants": {
                  "type": "array",
                  "minItems": 1,
                  "items": {
                    "$ref": "#/$defs/routineVariant"
                  },
                  "description": "Temporary routine targets replace generic and reactive reductions; day caps apply."
                }
              }
            },
            "strengthWindow": {
              "type": "object",
              "required": [
                "routine",
                "occurrence",
                "startDay",
                "endDay"
              ],
              "properties": {
                "routine": {
                  "type": "string",
                  "minLength": 1,
                  "description": "Routine id or name in the block rotation."
                },
                "occurrence": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 14,
                  "description": "Occurrence of this routine within the block week, starting at 1."
                },
                "week": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 52,
                  "description": "One block week, starting at 1. Omit to repeat. A specific week overrides the repeat."
                },
                "startDay": {
                  "type": "integer",
                  "minimum": 0,
                  "maximum": 6,
                  "description": "First eligible day, offset from week start."
                },
                "endDay": {
                  "type": "integer",
                  "minimum": 0,
                  "maximum": 6,
                  "description": "Last eligible day, at least startDay."
                }
              }
            },
            "routineVariant": {
              "type": "object",
              "required": [
                "routine",
                "reason",
                "exercises"
              ],
              "additionalProperties": false,
              "properties": {
                "routine": {
                  "type": "string",
                  "minLength": 1
                },
                "reason": {
                  "enum": [
                    "deload",
                    "returnAfterDeload",
                    "returnAfterBreak"
                  ]
                },
                "exercises": {
                  "type": "array",
                  "minItems": 1,
                  "items": {
                    "$ref": "#/$defs/exerciseOverride"
                  }
                }
              }
            },
            "exerciseOverride": {
              "type": "object",
              "required": [
                "exercise"
              ],
              "additionalProperties": false,
              "properties": {
                "exercise": {
                  "type": "string",
                  "minLength": 1
                },
                "workingSets": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 20
                },
                "reps": {
                  "type": "integer",
                  "minimum": 1,
                  "maximum": 100
                },
                "targetRPE": {
                  "type": "number",
                  "minimum": 5,
                  "maximum": 10
                },
                "omitted": {
                  "type": "boolean"
                }
              },
              "anyOf": [
                {
                  "required": [
                    "workingSets"
                  ]
                },
                {
                  "required": [
                    "reps"
                  ]
                },
                {
                  "required": [
                    "targetRPE"
                  ]
                },
                {
                  "required": [
                    "omitted"
                  ],
                  "properties": {
                    "omitted": {
                      "const": true
                    }
                  }
                }
              ],
              "allOf": [
                {
                  "if": {
                    "required": [
                      "omitted"
                    ],
                    "properties": {
                      "omitted": {
                        "const": true
                      }
                    }
                  },
                  "then": {
                    "not": {
                      "anyOf": [
                        {
                          "required": [
                            "workingSets"
                          ]
                        },
                        {
                          "required": [
                            "reps"
                          ]
                        },
                        {
                          "required": [
                            "targetRPE"
                          ]
                        }
                      ]
                    }
                  }
                }
              ]
            }
          }
        }
        """
}
