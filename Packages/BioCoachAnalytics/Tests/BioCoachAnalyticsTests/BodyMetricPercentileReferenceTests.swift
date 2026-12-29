import BioCoachAnalytics
import BioCoachDomain
import Testing

@Suite("AC-7 NHANES waist reference bands")
struct BodyMetricPercentileReferenceTests {
    @Test("AC-7 Waist comparison matches the selected age and sex cohort")
    func waistReferenceRequiresMatchingCohort() {
        let matched = BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )
        #expect(matched?.band == .twentyFifthToFiftieth)
        #expect(matched?.sampleSize == 363)
        #expect(matched?.source == "NHANES 2017-2018")
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: nil,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        ) == nil)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: .age20To29,
            sexCohort: nil,
            measurementProtocol: .nhanes2017To2018
        ) == nil)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: .infinity,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        ) == nil)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: nil
        ) == nil)
    }

    @Test("AC-7 Waist percentile bands respect the published cutoffs")
    func waistReferenceUsesPublishedPercentileBoundaries() {
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 75.1,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .belowTenth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 75.2,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .tenthToTwentyFifth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 90.9,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .fiftiethToSeventyFifth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 106.2,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .seventyFifthToNinetieth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 120.5,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .seventyFifthToNinetieth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 120.6,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .aboveNinetieth)
    }

    @Test("AC-7 Waist comparison rejects non-positive readings and covers all published cohorts")
    func waistReferenceRejectsInvalidValuesAndCoversAllCohorts() {
        for invalid in [0.0, -1.0, .nan] {
            #expect(BodyMetricPercentileReference.waistBand(
                valueCentimetres: invalid,
                ageBand: .age20To29,
                sexCohort: .male,
                measurementProtocol: .nhanes2017To2018
            ) == nil)
        }
        let femaleMid = BodyMetricPercentileReference.waistBand(
            valueCentimetres: 93.6,
            ageBand: .age30To39,
            sexCohort: .female,
            measurementProtocol: .nhanes2017To2018
        )
        #expect(femaleMid?.band == .fiftiethToSeventyFifth)
        #expect(femaleMid?.sampleSize == 400)
        for ageBand in ReferenceAgeBand.allCases {
            for sex in ReferenceSexCohort.allCases {
                let low = BodyMetricPercentileReference.waistBand(
                    valueCentimetres: 50,
                    ageBand: ageBand,
                    sexCohort: sex,
                    measurementProtocol: .nhanes2017To2018
                )
                let high = BodyMetricPercentileReference.waistBand(
                    valueCentimetres: 160,
                    ageBand: ageBand,
                    sexCohort: sex,
                    measurementProtocol: .nhanes2017To2018
                )
                #expect(low?.band == .belowTenth)
                #expect(high?.band == .aboveNinetieth)
                #expect((low?.sampleSize ?? 0) >= 100)
            }
        }
    }
}
