extension BodyMetricPercentileReference {
    /// Weighted inverse-CDF quantiles from NHANES BMX_J/DEMO_J using WTMEC2YR.
    /// Adults 20+, complete waist/weight data, known pregnancy excluded. Sample sizes are unweighted.
    static let nhanesWaistReferences: [WaistReference] = [
        .init(
            ageBand: .age20To29,
            sexCohort: .male,
            sampleSize: 363,
            p10: 75.2,
            p25: 81.0,
            p50: 90.9,
            p75: 106.2,
            p90: 120.6
        ),
        .init(
            ageBand: .age30To39,
            sexCohort: .male,
            sampleSize: 346,
            p10: 84.6,
            p25: 91.4,
            p50: 99.7,
            p75: 110.7,
            p90: 125.8
        ),
        .init(
            ageBand: .age40To49,
            sexCohort: .male,
            sampleSize: 356,
            p10: 86.2,
            p25: 95.1,
            p50: 104.6,
            p75: 114.1,
            p90: 128.1
        ),
        .init(
            ageBand: .age50To59,
            sexCohort: .male,
            sampleSize: 391,
            p10: 88.0,
            p25: 94.8,
            p50: 103.5,
            p75: 113.9,
            p90: 127.8
        ),
        .init(
            ageBand: .age60To69,
            sexCohort: .male,
            sampleSize: 513,
            p10: 90.0,
            p25: 97.2,
            p50: 107.0,
            p75: 115.3,
            p90: 128.8
        ),
        .init(
            ageBand: .age70Plus,
            sexCohort: .male,
            sampleSize: 440,
            p10: 88.2,
            p25: 97.5,
            p50: 106.7,
            p75: 115.8,
            p90: 123.4
        ),
        .init(
            ageBand: .age20To29,
            sexCohort: .female,
            sampleSize: 356,
            p10: 72.0,
            p25: 76.7,
            p50: 90.2,
            p75: 105.2,
            p90: 119.6
        ),
        .init(
            ageBand: .age30To39,
            sexCohort: .female,
            sampleSize: 400,
            p10: 74.3,
            p25: 82.5,
            p50: 93.6,
            p75: 107.2,
            p90: 122.2
        ),
        .init(
            ageBand: .age40To49,
            sexCohort: .female,
            sampleSize: 383,
            p10: 80.2,
            p25: 86.1,
            p50: 96.1,
            p75: 110.0,
            p90: 128.2
        ),
        .init(
            ageBand: .age50To59,
            sexCohort: .female,
            sampleSize: 449,
            p10: 75.5,
            p25: 84.6,
            p50: 96.6,
            p75: 110.5,
            p90: 123.8
        ),
        .init(
            ageBand: .age60To69,
            sexCohort: .female,
            sampleSize: 484,
            p10: 80.4,
            p25: 88.9,
            p50: 99.0,
            p75: 111.0,
            p90: 120.8
        ),
        .init(
            ageBand: .age70Plus,
            sexCohort: .female,
            sampleSize: 412,
            p10: 83.2,
            p25: 92.0,
            p50: 101.4,
            p75: 110.9,
            p90: 117.4
        ),
    ]
}
