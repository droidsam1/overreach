import Domain
import Foundation
import Testing

@Suite("Localized pain in the check-in")
struct LocalizedPainTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 2)

    private var full: LocalizedPain {
        LocalizedPain(
            zone: .knee, side: .left, extent: .focal, quality: .sharp, onset: .gradual, severityDuringActivity: 4,
            settledOvernight: false, morningStiffness: true, limitsMovement: false, worseThanYesterday: true,
            redFlags: [.pointOnBone, .cannotBearWeight, .pointOnBone]
        )
    }

    @Test func aFullReportRoundTripsInsideABackup() throws {
        let checkIn = CheckIn(day: day, soreness: 2, localizedPain: full)
        let backup = BackupDocument(createdAt: Date(timeIntervalSince1970: 0), checkIns: [checkIn])
        let decoded = try BackupCodec.decode(BackupCodec.encode(backup))
        #expect(decoded.checkIns == [checkIn])
        #expect(decoded.checkIns.first?.localizedPain?.redFlagSet == [.cannotBearWeight, .pointOnBone])
    }

    @Test func redFlagsAreStoredSortedWithoutRepeats() throws {
        #expect(full.redFlags == [.cannotBearWeight, .pointOnBone])
        #expect(LocalizedPain(zone: .knee).redFlags == nil)
        var pain = full
        pain.redFlagSet = []
        #expect(pain.redFlags == nil)
    }

    @Test func aCheckInWrittenBeforeThePainBlockDecodesWithoutIt() throws {
        let old = Data(#"{"day": {"year": 2026, "month": 9, "day": 21}, "isSick": false, "energy": 3}"#.utf8)
        let decoded = try JSONDecoder().decode(CheckIn.self, from: old)
        #expect(decoded.localizedPain == nil)
        #expect(decoded.energy == 3)
    }

    @Test func unknownValuesFromANewerVersionDecodeAsNil() throws {
        let json = Data(#"""
            {"day": {"year": 2026, "month": 12, "day": 2}, "isSick": false, "localizedPain": {
              "zone": "jaw", "side": "left", "extent": "everywhere", "quality": "burning", "onset": "sudden",
              "severityDuringActivity": 7, "settledOvernight": true,
              "redFlags": ["pointOnBone", "newFlag", "cannotBearWeight"]}}
            """#.utf8)
        let pain = try #require(JSONDecoder().decode(CheckIn.self, from: json).localizedPain)
        #expect(pain.zone == nil)
        #expect(pain.side == .left)
        #expect(pain.extent == nil)
        #expect(pain.quality == nil)
        #expect(pain.onset == nil)
        #expect(pain.severityDuringActivity == 7)
        #expect(pain.settledOvernight == true)
        #expect(pain.redFlagSet == [.pointOnBone, .cannotBearWeight])
    }

    @Test func wronglyTypedFieldsDoNotFailTheCheckIn() throws {
        let json = Data(#"""
            {"day": {"year": 2026, "month": 12, "day": 2}, "isSick": false, "energy": 2,
             "localizedPain": {"zone": 5, "severityDuringActivity": "high", "redFlags": "pointOnBone"}}
            """#.utf8)
        let checkIn = try JSONDecoder().decode(CheckIn.self, from: json)
        #expect(checkIn.energy == 2)
        #expect(checkIn.localizedPain == LocalizedPain())
    }

    @Test func severityIsClampedToTheScale() throws {
        #expect(LocalizedPain(severityDuringActivity: 14).severityDuringActivity == 10)
        #expect(LocalizedPain(severityDuringActivity: -2).severityDuringActivity == 0)
        let json = Data(#"{"severityDuringActivity": 99}"#.utf8)
        #expect(try JSONDecoder().decode(LocalizedPain.self, from: json).severityDuringActivity == 10)
    }

    @Test func followUpIsNeededForAFocalSpotOrAnythingButADullAche() {
        #expect(!LocalizedPain().needsFollowUp)
        #expect(!LocalizedPain(extent: .diffuse, quality: .dullAche).needsFollowUp)
        #expect(!LocalizedPain(extent: .diffuse).needsFollowUp)
        #expect(LocalizedPain(extent: .focal, quality: .dullAche).needsFollowUp)
        #expect(LocalizedPain(extent: .diffuse, quality: .sharp).needsFollowUp)
        #expect(LocalizedPain(quality: .tinglingOrNumb).needsFollowUp)
        #expect(LocalizedPain(quality: .swollen).needsFollowUp)
    }
}
