import Domain
import Foundation

extension ReadinessRules {
    // swiftlint:disable cyclomatic_complexity
    /// A representative source from the evidence register for the reason, shared by Today and reports.
    public static func evidenceURL(for reason: ReadinessReason) -> URL? {
        let address: String
        switch reason {
        case .markedSick, .symptomsLimitTraining, .exerciseWarningSigns:
            address = "https://doi.org/10.1136/bjsports-2022-105759"
        case .runningPainLimitsTraining:
            address = "https://www.brighamandwomens.org/assets/bwh/patients-and-families/rehabilitation-services/pdfs/"
                + "le-running-injury-prevention-tips-and-return-to-running-program-bwh.pdf"
        case .unusualStress: address = "https://pubmed.ncbi.nlm.nih.gov/39032150/"
        case .deviationMayReflect: address = "https://pubmed.ncbi.nlm.nih.gov/40362779/"
        case .hrvBelowBaseline: address = "https://doi.org/10.3390/ijerph181910299"
        case .hrvMayReflectCycle: address = "https://doi.org/10.3390/jcm8111946"
        case .phaseBaseline: address = "https://doi.org/10.1007/s40279-025-02388-y"
        case .possibleLutealShift: address = "https://doi.org/10.2147/IJWH.S341917"
        case .restingHeartRateElevated: address = "https://pubmed.ncbi.nlm.nih.gov/18308872/"
        case .shortSleep: address = "https://doi.org/10.1007/s40279-022-01706-y"
        case .lowEnergy, .highSoreness, .unusualFatigue: address = "https://pubmed.ncbi.nlm.nih.gov/26423706/"
        case .cycleCramps, .cycleHeadache: address = "https://doi.org/10.1007/s40279-023-01871-8"
        case .missingData: return nil
        }
        return URL(string: address)
    }
    // swiftlint:enable cyclomatic_complexity
}
