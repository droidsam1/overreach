#!/usr/bin/env python3
"""Fixtures for the shared recorded-sport feature boundary."""
import importlib.util
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location("check_repo", ROOT / "scripts/check-repo.py")
CHECK_REPO = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK_REPO)


def check(source, expected=()):
    actual = CHECK_REPO.recorded_sport_boundary_source(source, "FeatureFixture.swift")
    messages = [problem.split(": ", 1)[1] for problem in actual]
    assert messages == list(expected), f"expected {expected!r}, got {messages!r}"


def main():
    # Former TodayWeek assembly reconstructed a day's sports in the feature.
    check("let sports = RecordedSport.orderedUnique(recorded.map(\\.recordedSport))",
          ["use RecordedDayPresentation for recorded-day assembly."] * 2)
    # Former History assembly kept a second set of recorded sports in the view layer.
    check("let sports = Set<RecordedSport>(facts.map(\\.recordedSport))",
          ["use RecordedDayPresentation for recorded-day assembly."] * 2)
    check("let sport = activity.kind.recordedSport",
          ["use RecordedDayPresentation for recorded-day assembly."])
    check("""var symbol: String {
        switch sport {
        case .strength: Symbols.strength
        case .running: Symbols.run
        case .cycling: Symbols.cycling
        case .swimming: Symbols.swimming
        }
    }""", ["use RecordedSport.symbolName for recorded sport markers."])

    # Rendering, filtering calendar facts, and deciding planned activity visuals remain valid.
    check("""ForEach(session.recordedSports, id: \\.self) { sport in
        Image(systemName: sport.symbolName)
    }
    let hasRide = cell.recordedSports.contains(.cycling)
    let symbol = isRun ? Symbols.run : Symbols.strength""")
    print("Recorded sport boundary fixtures pass.")


if __name__ == "__main__":
    main()
