#if canImport(HealthKit) && os(iOS)
    import HealthKit

    /// Public sample types that can be requested with standard read authorization.
    enum HealthKitCoachCatalog {
        static let samples: [HKSampleType] = quantities.map { HKQuantityType($0) }
            + categories.map { HKCategoryType($0) } + specialSamples + newerSamples

        static var objectSamples: [HKSampleType] {
            var types: [HKSampleType] = [HKObjectType.visionPrescriptionType()]
            if #available(iOS 26.0, *) {
                types.append(HKObjectType.medicationDoseEventType())
            }
            return types
        }

        static let characteristics = [
            HKCharacteristicType(.activityMoveMode), HKCharacteristicType(.biologicalSex),
            HKCharacteristicType(.bloodType), HKCharacteristicType(.dateOfBirth),
            HKCharacteristicType(.fitzpatrickSkinType), HKCharacteristicType(.wheelchairUse),
        ]

        private static let specialSamples: [HKSampleType] = [
            HKObjectType.workoutType(), HKObjectType.audiogramSampleType(),
            HKObjectType.electrocardiogramType(), HKObjectType.stateOfMindType(),
            HKSeriesType.heartbeat(), HKSeriesType.workoutRoute(),
            HKScoredAssessmentType(.init(rawValue: "HKScoredAssessmentTypeIdentifierGAD7")),
            HKScoredAssessmentType(.init(rawValue: "HKScoredAssessmentTypeIdentifierPHQ9")),
        ]

        private static var newerSamples: [HKSampleType] {
            var samples: [HKSampleType] = []
            if #available(iOS 26.2, *) {
                let hypertensionEvent =
                    HKCategoryTypeIdentifier(rawValue: "HKCategoryTypeIdentifierHypertensionEvent")
                if let type = HKObjectType.categoryType(forIdentifier: hypertensionEvent) {
                    samples.append(type)
                }
            }
            if #available(iOS 27.0, *) {
                let heartRateVariabilityRMSSD =
                    HKQuantityTypeIdentifier(rawValue: "HKQuantityTypeIdentifierHeartRateVariabilityRMSSD")
                if let type = HKObjectType.quantityType(forIdentifier: heartRateVariabilityRMSSD) {
                    samples.append(type)
                }
                let bleedingAfterMenopause =
                    HKCategoryTypeIdentifier(rawValue: "HKCategoryTypeIdentifierBleedingAfterMenopause")
                if let type = HKObjectType.categoryType(forIdentifier: bleedingAfterMenopause) {
                    samples.append(type)
                }
                let menopausalState =
                    HKCategoryTypeIdentifier(rawValue: "HKCategoryTypeIdentifierMenopausalState")
                if let type = HKObjectType.categoryType(forIdentifier: menopausalState) {
                    samples.append(type)
                }
            }
            if #available(iOS 27.3, *) {
                let hipCircumference =
                    HKQuantityTypeIdentifier(rawValue: "HKQuantityTypeIdentifierHipCircumference")
                if let type = HKObjectType.quantityType(forIdentifier: hipCircumference) {
                    samples.append(type)
                }
            }
            return samples
        }

        private static let quantities: [HKQuantityTypeIdentifier] = [
            .appleSleepingWristTemperature,
            .bodyFatPercentage,
            .bodyMass,
            .bodyMassIndex,
            .electrodermalActivity,
            .height,
            .leanBodyMass,
            .waistCircumference,
            .activeEnergyBurned,
            .appleExerciseTime,
            .appleMoveTime,
            .appleStandTime,
            .basalEnergyBurned,
            .crossCountrySkiingSpeed,
            .cyclingCadence,
            .cyclingFunctionalThresholdPower,
            .cyclingPower,
            .cyclingSpeed,
            .distanceCrossCountrySkiing,
            .distanceCycling,
            .distanceDownhillSnowSports,
            .distancePaddleSports,
            .distanceRowing,
            .distanceSkatingSports,
            .distanceSwimming,
            .distanceWalkingRunning,
            .distanceWheelchair,
            .estimatedWorkoutEffortScore,
            .flightsClimbed,
            .nikeFuel,
            .paddleSportsSpeed,
            .physicalEffort,
            .pushCount,
            .rowingSpeed,
            .runningPower,
            .runningSpeed,
            .stepCount,
            .swimmingStrokeCount,
            .underwaterDepth,
            .workoutEffortScore,
            .environmentalAudioExposure,
            .environmentalSoundReduction,
            .headphoneAudioExposure,
            .atrialFibrillationBurden,
            .heartRate,
            .heartRateRecoveryOneMinute,
            .heartRateVariabilitySDNN,
            .peripheralPerfusionIndex,
            .restingHeartRate,
            .vo2Max,
            .walkingHeartRateAverage,
            .appleWalkingSteadiness,
            .runningGroundContactTime,
            .runningStrideLength,
            .runningVerticalOscillation,
            .sixMinuteWalkTestDistance,
            .stairAscentSpeed,
            .stairDescentSpeed,
            .walkingAsymmetryPercentage,
            .walkingDoubleSupportPercentage,
            .walkingSpeed,
            .walkingStepLength,
            .dietaryBiotin,
            .dietaryCaffeine,
            .dietaryCalcium,
            .dietaryCarbohydrates,
            .dietaryChloride,
            .dietaryCholesterol,
            .dietaryChromium,
            .dietaryCopper,
            .dietaryEnergyConsumed,
            .dietaryFatMonounsaturated,
            .dietaryFatPolyunsaturated,
            .dietaryFatSaturated,
            .dietaryFatTotal,
            .dietaryFiber,
            .dietaryFolate,
            .dietaryIodine,
            .dietaryIron,
            .dietaryMagnesium,
            .dietaryManganese,
            .dietaryMolybdenum,
            .dietaryNiacin,
            .dietaryPantothenicAcid,
            .dietaryPhosphorus,
            .dietaryPotassium,
            .dietaryProtein,
            .dietaryRiboflavin,
            .dietarySelenium,
            .dietarySodium,
            .dietarySugar,
            .dietaryThiamin,
            .dietaryVitaminA,
            .dietaryVitaminB12,
            .dietaryVitaminB6,
            .dietaryVitaminC,
            .dietaryVitaminD,
            .dietaryVitaminE,
            .dietaryVitaminK,
            .dietaryWater,
            .dietaryZinc,
            .bloodAlcoholContent,
            .bloodPressureDiastolic,
            .bloodPressureSystolic,
            .insulinDelivery,
            .numberOfAlcoholicBeverages,
            .numberOfTimesFallen,
            .timeInDaylight,
            .waterTemperature,
            .basalBodyTemperature,
            .appleSleepingBreathingDisturbances,
            .forcedExpiratoryVolume1,
            .forcedVitalCapacity,
            .inhalerUsage,
            .oxygenSaturation,
            .peakExpiratoryFlowRate,
            .respiratoryRate,
            .bloodGlucose,
            .bodyTemperature,
            .uvExposure,
        ]

        private static let categories: [HKCategoryTypeIdentifier] = [
            .appleStandHour,
            .environmentalAudioExposureEvent,
            .headphoneAudioExposureEvent,
            .highHeartRateEvent,
            .irregularHeartRhythmEvent,
            .lowCardioFitnessEvent,
            .lowHeartRateEvent,
            .mindfulSession,
            .appleWalkingSteadinessEvent,
            .handwashingEvent,
            .toothbrushingEvent,
            .bleedingAfterPregnancy,
            .bleedingDuringPregnancy,
            .cervicalMucusQuality,
            .contraceptive,
            .infrequentMenstrualCycles,
            .intermenstrualBleeding,
            .irregularMenstrualCycles,
            .lactation,
            .menstrualFlow,
            .ovulationTestResult,
            .persistentIntermenstrualBleeding,
            .pregnancy,
            .pregnancyTestResult,
            .progesteroneTestResult,
            .prolongedMenstrualPeriods,
            .sexualActivity,
            .sleepApneaEvent,
            .sleepAnalysis,
            .abdominalCramps,
            .acne,
            .appetiteChanges,
            .bladderIncontinence,
            .bloating,
            .breastPain,
            .chestTightnessOrPain,
            .chills,
            .constipation,
            .coughing,
            .diarrhea,
            .dizziness,
            .drySkin,
            .fainting,
            .fatigue,
            .fever,
            .generalizedBodyAche,
            .hairLoss,
            .headache,
            .heartburn,
            .hotFlashes,
            .lossOfSmell,
            .lossOfTaste,
            .lowerBackPain,
            .memoryLapse,
            .moodChanges,
            .nausea,
            .nightSweats,
            .pelvicPain,
            .rapidPoundingOrFlutteringHeartbeat,
            .runnyNose,
            .shortnessOfBreath,
            .sinusCongestion,
            .skippedHeartbeat,
            .sleepChanges,
            .soreThroat,
            .vaginalDryness,
            .vomiting,
            .wheezing,
        ]
    }
#endif
