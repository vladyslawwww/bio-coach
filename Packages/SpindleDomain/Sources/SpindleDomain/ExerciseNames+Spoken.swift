extension ExerciseNames {
    /// Gym shorthand, Polish and Ukrainian names by catalog ID.
    static let spoken: [String: [String]] = upperBody
        .merging(arms) { first, _ in first }
        .merging(lowerBody) { first, _ in first }

    private static let upperBody: [String: [String]] = [
        "flat_bb_bench": [
            "Bench Press", "Bench", "BB Bench", "Wyciskanie sztangi leżąc", "Wyciskanie na ławce płaskiej",
            "Жим штанги лежачи", "Жим лежачи", "Жим штанги на горизонтальній лаві",
        ],
        "incline_db_press": [
            "Incline DB Press", "Wyciskanie hantli na skosie dodatnim", "Wyciskanie hantli skos",
            "Wyciskanie hantli na ławce skośnej dodatniej",
            "Жим гантелей під кутом", "Жим гантелей на похилій лаві",
        ],
        "smith_incline_press": [
            "Smith Incline", "Wyciskanie na suwnicy Smitha skos", "Жим у Сміті під кутом",
            "Жим у машині Сміта",
        ],
        "machine_chest_press": [
            "Chest Press", "Wyciskanie na maszynie", "Maszyna na klatkę", "Жим у тренажері на груди",
            "Жим від грудей у тренажері", "Хаммер на груди",
        ],
        "cable_chest_fly": [
            "Cable Fly", "Cable Crossover", "Rozpiętki na wyciągu", "Brama rozpiętki",
            "Зведення рук у кросовері",
            "Кросовер",
        ],
        "pec_deck_fly": [
            "Pec Deck", "Butterfly", "Chest Fly Machine", "Butterfly rozpiętki na maszynie", "Метелик",
            "Зведення рук у тренажері",
        ],
        "weighted_dip": ["Dips", "Dip", "Pompki na poręczach", "Dipy", "Віджимання на брусах", "Бруси"],
        "close_grip_bench": [
            "Close Grip Bench", "CGBP", "Wyciskanie wąskim chwytem", "Жим вузьким хватом",
        ],
        "seated_db_ohp": [
            "OHP", "Overhead Press", "Shoulder Press", "DB Shoulder Press",
            "Wyciskanie hantli nad głowę", "Жим гантелей сидячи",
            "Жим гантелей над головою",
        ],
        "machine_shoulder_press": [
            "Shoulder Press Machine", "Wyciskanie na barki na maszynie", "Maszyna na barki",
            "Жим на плечі у тренажері",
        ],
        "arnold_press": ["Front Raise", "Unoszenie ramion przodem", "Підйом рук вперед", "Махи вперед"],
        "cable_lateral_raise": [
            "Cable Side Raise", "Unoszenie ramion bokiem na wyciągu", "Wznosy bokiem wyciąg",
            "Махи в сторони на блоці", "Розведення рук у кросовері",
        ],
        "db_lateral_raise": [
            "Lateral Raise", "Side Raise", "Laterals", "Wznosy bokiem", "Unoszenie hantli bokiem",
            "Махи гантелями в сторони", "Розведення гантелей у сторони",
        ],
        "machine_lateral_raise": [
            "Lateral Raise Machine",
            "Wznosy bokiem na maszynie",
            "Махи в сторони у тренажері",
        ],
        "reverse_pec_deck": [
            "Rear Delt Machine", "Reverse Fly Machine", "Odwrotny butterfly",
            "Odwrotne rozpiętki na maszynie",
            "Зворотний метелик", "Задня дельта у тренажері", "Розведення рук у тренажері",
        ],
        "rear_delt_cable_fly": ["Rear Delt Fly", "Odwrotne rozpiętki na wyciągu", "Задня дельта у кросовері"],
        "cable_face_pull": ["Face Pull", "Facepull", "Przyciąganie liny do twarzy", "Тяга до обличчя"],
        "lat_pulldown": [
            "Lat Pulldown", "Pulldown", "Lat Pull Down", "Ściąganie drążka do klatki", "Ściąganie drążka",
            "Wyciąg górny", "Тяга верхнього блока", "Тяга верхнього блоку до грудей", "Вертикальна тяга",
        ],
        "straight_arm_pulldown": [
            "Straight Arm Pulldown", "Cable Pullover", "Ściąganie drążka prostymi rękami", "Narciarz",
            "Пуловер на блоці", "Тяга прямими руками",
        ],
        "pull_up": [
            "Pull Up",
            "Pullup",
            "Chin Up",
            "Podciąganie na drążku",
            "Podciąganie",
            "Підтягування",
            "Підтягування на турніку",
        ],
        "single_arm_cable_lat_row": [
            "Single Arm Cable Row", "Wiosłowanie jednorącz na wyciągu", "Тяга блока однією рукою",
        ],
        "chest_supported_row": [
            "Machine Row", "Chest Supported Row", "Wiosłowanie na maszynie", "Тяга у тренажері з упором",
            "Горизонтальна тяга у тренажері",
        ],
        "tbar_chest_row": ["T Bar Row", "T-Bar", "Wiosłowanie półsztangą", "Тяга Т-грифа"],
        "barbell_bent_row": [
            "Barbell Row", "Bent Over Row", "Wiosłowanie sztangą", "Wiosłowanie w opadzie",
            "Тяга штанги в нахилі",
        ],
        "seated_cable_row": [
            "Cable Row", "Seated Row", "Low Row", "Przyciąganie linki wyciągu dolnego",
            "Wiosłowanie na wyciągu siedząc",
            "Wyciąg dolny", "Тяга нижнього блока", "Горизонтальна тяга",
        ],
        "meadows_row": [
            "DB Row", "One Arm Row", "Wiosłowanie hantlem", "Тяга гантелі в нахилі",
            "Тяга гантелі однією рукою",
        ],
    ]

    private static let arms: [String: [String]] = [
        "ez_bar_curl": [
            "Bicep Curl", "Biceps Curl", "Barbell Curl", "Uginanie ramion ze sztangą", "Uginanie ramion",
            "Підйом штанги на біцепс", "Згинання рук зі штангою",
        ],
        "incline_db_curl": [
            "DB Curl", "Uginanie ramion z hantlami na ławce skośnej",
            "Uginanie ramion z hantlami",
            "Підйом гантелей на біцепс",
        ],
        "bayesian_cable_curl": [
            "Cable Curl",
            "Uginanie ramion na wyciągu",
            "Біцепс на блоці",
            "Згинання рук на блоці",
        ],
        "preacher_curl": [
            "Preacher Curl", "Scott Curl", "Modlitewnik", "Uginanie na modlitewniku", "Лава Скотта",
            "Біцепс у тренажері",
        ],
        "hammer_curl": [
            "Hammer Curl",
            "Hammers",
            "Uginanie młotkowe",
            "Młotki",
            "Молотки",
            "Молоткові згинання",
        ],
        "overhead_cable_tricep": [
            "Overhead Extension", "Overhead Tricep Extension", "Prostowanie ramion nad głową",
            "Французький жим на блоці",
            "Розгинання рук над головою",
        ],
        "cable_tricep_pushdown": [
            "Tricep Pushdown", "Triceps Pushdown", "Pushdown", "Prostowanie ramion na wyciągu",
            "Triceps na wyciągu",
            "Розгинання рук на блоці", "Трицепс на блоці",
        ],
        "ez_skullcrusher": [
            "Skullcrusher", "Skull Crusher", "Lying Tricep Extension", "Wyciskanie francuskie", "Francuz",
            "Французький жим", "Розгинання рук зі штангою",
        ],
        "cable_wrist_curl": ["Wrist Curl", "Uginanie nadgarstków", "Згинання зап'ясть"],
    ]

    private static let lowerBody: [String: [String]] = [
        "back_squat": [
            "Squat", "Squats", "Barbell Squat", "Przysiad", "Przysiad ze sztangą na plecach",
            "Przysiad ze sztangą",
            "Przysiady",
            "Присідання зі штангою",
            "Присідання", "Присід",
        ],
        "hack_squat": ["Hack Squat", "Hack przysiad", "Hack maszyna", "Гак-присідання", "Гакк"],
        "pendulum_squat": [
            "Pendulum",
            "Przysiad pendulum",
            "Przysiady wahadłowe",
            "Маятник присідання",
            "Маятникові присідання",
        ],
        "leg_press": ["Leg Press", "Suwnica", "Wyciskanie na suwnicy", "Wypychanie nogami", "Жим ногами"],
        "leg_extension": [
            "Leg Extension", "Quad Extension", "Prostowanie nóg", "Prostowanie nóg na maszynie",
            "Wyprost nóg siedząc",
            "Розгинання ніг",
            "Розгинання ніг у тренажері",
        ],
        "bulgarian_split_squat": [
            "Bulgarians", "BSS", "Split Squat", "Przysiad bułgarski", "Bułgary", "Болгарські присідання",
            "Болгарські випади",
        ],
        "smith_lunge": [
            "Smith Lunge", "Lunge", "Lunges", "Wykroki na suwnicy Smitha", "Wykroki", "Випади у Сміті",
            "Випади",
        ],
        "romanian_deadlift": [
            "RDL", "Romanian", "Martwy ciąg rumuński", "Rumuński", "Румунська тяга", "Румунська станова тяга",
        ],
        "db_rdl": [
            "DB RDL",
            "RDL z hantlami",
            "Rumuński z hantlami",
            "Martwy ciąg rumuński z hantlami",
            "Румунська тяга з гантелями",
        ],
        "seated_leg_curl": [
            "Leg Curl", "Hamstring Curl", "Uginanie nóg siedząc", "Uginanie nóg na maszynie",
            "Згинання ніг сидячи",
            "Згинання ніг",
            "Згинання ніг у тренажері",
        ],
        "lying_leg_curl": ["Lying Hamstring Curl", "Uginanie nóg leżąc", "Згинання ніг лежачи"],
        "hip_thrust": [
            "Hip Thrust", "Wypychanie bioder", "Wypychanie bioder ze sztangą", "Хіп траст",
            "Підйом таза зі штангою з опорою на лаву",
        ],
        "cable_glute_kickback": [
            "Glute Kickback", "Kickback", "Odwodzenie nogi w tył na wyciągu", "Відведення ноги назад",
        ],
        "standing_calf_raise": [
            "Calf Raise", "Wspięcia na palce", "Łydki stojąc", "Підйом на носки", "Литки стоячи",
        ],
        "leg_press_calf_raise": ["Calf Press", "Łydki na suwnicy", "Литки у жимі ногами"],
        "cable_crunch": [
            "Cable Crunch", "Crunch", "Spięcia brzucha na wyciągu", "Allahy", "Скручування на блоці",
            "Молитва",
        ],
        "hanging_leg_raise": [
            "Leg Raise", "Unoszenie nóg w zwisie", "Підйом ніг у висі",
        ],
        "ab_wheel_rollout": ["Ab Wheel", "Ab Roller", "Kółko do brzucha", "Ролик для преса"],
    ]
}
