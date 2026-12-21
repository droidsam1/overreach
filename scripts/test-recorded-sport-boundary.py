#!/usr/bin/env python3
"""Fixtures for the shared recorded-sport feature boundary."""
import importlib.util
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location("check_repo", ROOT / "scripts/check-repo.py")
CHECK_REPO = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK_REPO)


def check(source, expected=(), relative="FeatureFixture.swift"):
    actual = CHECK_REPO.recorded_sport_boundary_source(source, relative)
    messages = [problem.split(": ", 1)[1] for problem in actual]
    assert messages == list(expected), f"expected {expected!r}, got {messages!r}"


def main():
    # Former TodayWeek assembly reconstructed a day's sports in the feature.
    check("private static func recordedSports(_ done: Done) -> [RecordedSport] { return [] }",
          ["use RecordedDayPresentation for recorded-day assembly."],
          "Packages/OverreachCore/Sources/Presentation/TodayPresentation/TodayWeek.swift")
    # Former History assembly kept a second set of recorded sports in the view layer.
    check("""public struct CalendarDayCell {
        public let cardioSports: [RecordedSport]
        public var recordedSports: [RecordedSport] {
            let strength: [RecordedSport] = hasStrength ? [.strength] : []
            let running: [RecordedSport] = hasRun ? [.running] : []
            return strength + running + cardioSports
        }
    }""", ["use RecordedDayPresentation for recorded-day assembly."],
          "Packages/OverreachCore/Sources/Presentation/HistoryPresentation/HistoryCalendarModel.swift")
    check("let cardioSports = Set((cardioByDay[day] ?? []).map(\\.kind.recordedSport))",
          ["use RecordedDayPresentation for recorded-day assembly."],
          "Packages/OverreachCore/Sources/Presentation/HistoryPresentation/HistoryCalendarModel.swift")
    check("let sports = RecordedSport.allCases.filter(cardioSports.contains)",
          ["use RecordedDayPresentation for recorded-day assembly."],
          "Packages/OverreachCore/Sources/Presentation/HistoryPresentation/HistoryCalendarModel.swift")
    check("let cardio = Set((cardioByDay[day.day] ?? []).map(\\.kind.recordedSport))",
          ["use RecordedDayPresentation for recorded-day assembly."],
          "Packages/OverreachCore/Sources/Presentation/TodayPresentation/TodayWeek.swift")
    check("let ids = Set((cardioByDay[day] ?? []).map(\\.id))",
          relative="Packages/OverreachCore/Sources/Presentation/HistoryPresentation/HistoryCalendarModel.swift")
    check("""var symbol: String {
        switch sport {
        case .strength: Symbols.strength
        case .running: Symbols.run
        case .cycling: Symbols.cycling
        case .swimming: Symbols.swimming
        }
    }""", ["use RecordedSport.symbolName for recorded sport markers."],
          "Packages/OverreachKit/Sources/FeatureToday/TodayWeekCard.swift")
    check("""cell.recordedSports.map { sport in
        switch sport {
        case .strength: Symbols.strength
        case .cycling: Symbols.cycling
        }
    }""", ["use RecordedSport.symbolName for recorded sport markers."],
          "Packages/OverreachKit/Sources/FeatureHistory/HistoryCalendarView.swift")

    # Rendering, filtering calendar facts, and deciding planned activity visuals remain valid.
    check("""ForEach(session.recordedSports, id: \\.self) { sport in
        Image(systemName: sport.symbolName)
    }
    let hasRide = cell.recordedSports.contains(.cycling)
    let selected = activities.filter { $0.kind.recordedSport == .cycling }
    let symbol = isRun ? Symbols.run : Symbols.strength""")
    check("""var symbol: String {
        switch self {
        case .strength: Symbols.strength
        case .run: Symbols.run
        }
        let hasRide = cell.recordedSports.contains(.cycling)
    }""", relative="Packages/OverreachKit/Sources/FeatureToday/TodayWeekCard.swift")
    check("""let selected = sports.filter { sport in
        switch sport {
        case .strength, .running: true
        case .cycling, .swimming: false
        }
    }""", relative="Packages/OverreachKit/Sources/FeatureHistory/HistoryCalendarView.swift")
    check("let ride = activity.kind.recordedSport == .cycling")
    print("Recorded sport boundary fixtures pass.")


if __name__ == "__main__":
    main()
