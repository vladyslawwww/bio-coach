extension GymMachineKind {
    static let all: [GymMachineKind] = pressing + pulling + legs

    private static let pressing = [
        GymMachineKind(
            "Chest Press",
            .push,
            exercises: ["Machine Chest Press"],
            alsoCalled: [
                "Seated Chest Press",
                "Bench Press Machine",
                "Bench Press",
                "Wyciskanie na klatkę",
                "Жим від грудей",
            ]
        ),
        GymMachineKind(
            "Incline Press",
            .push,
            exercises: ["Machine Incline Press"],
            alsoCalled: ["Incline Chest Press", "Wyciskanie skos", "Жим під кутом"]
        ),
        GymMachineKind(
            "Shoulder Press",
            .push,
            exercises: ["Machine Shoulder Press"],
            alsoCalled: ["Overhead Press", "Wyciskanie na barki", "Жим на плечі", "Жим від плечей"]
        ),
        GymMachineKind(
            "Pec Deck",
            .push,
            exercises: ["Pec Deck Fly"],
            alsoCalled: [
                "Pec Fly", "Pectoral Fly", "Pectoral", "Chest Fly", "Butterfly", "Rozpiętki", "Метелик",
                "Зведення рук",
            ]
        ),
        GymMachineKind(
            "Rear Delt Fly",
            .pull,
            exercises: ["Reverse Pec Deck"],
            alsoCalled: [
                "Rear Delt",
                "Rear Deltoid",
                "Reverse Fly",
                "Odwrotny butterfly",
                "Зворотний метелик",
            ]
        ),
        GymMachineKind(
            "Pec Fly and Rear Delt",
            .push,
            exercises: ["Pec Deck Fly", "Reverse Pec Deck"],
            alsoCalled: [
                "Pec Fly Rear Delt", "Rear Delt Pec Fly", "Pectoral Fly Rear Deltoid",
                "Rear Deltoid Pectoral Fly", "Rear Delt Fly Pec Fly", "Pec Deck Rear Delt",
            ]
        ),
        GymMachineKind(
            "Lateral Raise",
            .push,
            exercises: ["Machine Lateral Raise"],
            alsoCalled: ["Deltoid Raise", "Unoszenie ramion bokiem", "Махи в сторони"]
        ),
        GymMachineKind(
            "Smith Machine",
            .push,
            exercises: [
                "Smith Machine Incline Press", "Smith Machine Bench Press", "Smith Machine Squat",
                "Smith Machine Deficit Lunge", "Smith Machine Shoulder Press", "Smith Machine Row",
                "Smith Machine Calf Raise",
            ],
            alsoCalled: ["Smith", "Suwnica Smitha", "Maszyna Smitha", "Машина Сміта", "Тренажер Сміта"]
        ),
        GymMachineKind(
            "Cable Station",
            .pull,
            exercises: [
                "Cable Face Pull", "Cable Tricep Pushdown", "Cable Lateral Raise", "Seated Cable Fly",
                "Straight-Arm Cable Pulldown", "Single-Arm Cable Lat Row", "Bayesian Cable Curl",
                "Overhead Cable Tricep Extension", "Cross-Body Cable Rear Delt Fly", "Cable Front Raise",
                "Cable Wrist Curl", "Kneeling Cable Crunch", "Cable Glute Kickback",
            ],
            alsoCalled: [
                "Cable Crossover", "Crossover", "Functional Trainer", "Dual Adjustable Pulley",
                "Cable Column",
                "Brama", "Wyciąg bramowy", "Кросовер", "Блочна рама",
            ]
        ),
        GymMachineKind(
            "Assisted Dip and Chin",
            .pull,
            exercises: ["Assisted Pull-Up", "Assisted Dip"],
            alsoCalled: [
                "Assisted Pull Up", "Assisted Chin", "Dip Chin Assist", "Podciąganie ze wspomaganiem",
                "Гравітрон",
                "Gravitron",
            ]
        ),
    ]

    private static let pulling = [
        GymMachineKind(
            "Lat Pulldown",
            .pull,
            exercises: ["Neutral-Grip Lat Pulldown", "Straight-Arm Cable Pulldown"],
            alsoCalled: [
                "Pulldown", "Lat Pull Down", "Pull Down", "Lat Machine", "Vertical Traction", "Wyciąg górny",
                "Ściąganie drążka",
                "Тяга верхнього блоку", "Верхня тяга",
            ]
        ),
        GymMachineKind(
            "Seated Row",
            .pull,
            exercises: ["Chest-Supported Machine Row"],
            alsoCalled: ["Row Machine", "Chest Supported Row", "Wiosłowanie siedząc", "Горизонтальна тяга"]
        ),
        GymMachineKind("Iso-Lateral Low Row", .pull, exercises: ["Chest-Supported Machine Row"]),
        GymMachineKind(
            "Low Row",
            .pull,
            exercises: ["Wide-Grip Seated Cable Row", "Single-Arm Cable Lat Row"],
            alsoCalled: ["Seated Cable Row", "Cable Row", "Wyciąg dolny", "Тяга нижнього блоку"]
        ),
        GymMachineKind(
            "T-Bar Row",
            .pull,
            exercises: ["Chest-Supported T-Bar Row"],
            alsoCalled: ["T Bar", "Wiosłowanie półsztangą", "Тяга Т-грифа"]
        ),
        GymMachineKind(
            "Preacher Curl",
            .pull,
            exercises: ["Machine Preacher Curl"],
            alsoCalled: ["Arm Curl", "Biceps Curl", "Bicep Curl", "Modlitewnik", "Лава Скотта"]
        ),
        GymMachineKind(
            "Triceps Extension",
            .push,
            exercises: ["Machine Tricep Extension"],
            alsoCalled: ["Tricep Extension", "Triceps Press", "Prostowanie ramion", "Розгинання рук"]
        ),
    ]

    private static let legs = [
        GymMachineKind(
            "Leg Press",
            .lowerBody,
            exercises: ["45-Degree Leg Press", "Leg Press Calf Raise"],
            alsoCalled: ["Wypychanie nogami", "Suwnica do nóg", "Жим ногами"]
        ),
        GymMachineKind(
            "Hack Squat",
            .lowerBody,
            exercises: ["Hack Squat"],
            alsoCalled: ["Hack przysiad", "Гак-присідання"]
        ),
        GymMachineKind("Pendulum Squat", .lowerBody, exercises: ["Pendulum Squat"]),
        GymMachineKind("Belt Squat", .lowerBody, exercises: ["Belt Squat"]),
        GymMachineKind(
            "Leg Extension",
            .lowerBody,
            exercises: ["Seated Leg Extension"],
            alsoCalled: ["Prostowanie nóg", "Розгинання ніг"]
        ),
        GymMachineKind(
            "Leg Curl",
            .hipHinge,
            exercises: ["Seated Leg Curl", "Lying Leg Curl"],
            alsoCalled: ["Hamstring Curl", "Uginanie nóg", "Згинання ніг"],
            isOneOfSeveral: true
        ),
        GymMachineKind(
            "Seated Leg Curl",
            .hipHinge,
            exercises: ["Seated Leg Curl"],
            alsoCalled: ["Uginanie nóg siedząc", "Згинання ніг сидячи"]
        ),
        GymMachineKind(
            "Lying Leg Curl",
            .hipHinge,
            exercises: ["Lying Leg Curl"],
            alsoCalled: ["Prone Leg Curl", "Uginanie nóg leżąc", "Згинання ніг лежачи"]
        ),
        GymMachineKind(
            "Hip Thrust",
            .hipHinge,
            exercises: ["Machine Hip Thrust"],
            alsoCalled: ["Glute Drive", "Glute Bridge", "Wypychanie bioder", "Сідничний міст"]
        ),
        GymMachineKind(
            "Glute Kickback",
            .hipHinge,
            exercises: ["Machine Glute Kickback"],
            alsoCalled: ["Glute Machine", "Rear Kick", "Відведення ноги назад"]
        ),
        GymMachineKind(
            "Hip Abduction and Adduction",
            .lowerBody,
            exercises: ["Hip Abduction", "Hip Adduction"],
            alsoCalled: [
                "Hip Abduction Adduction", "Hip Adduction Abduction", "Hip Abduction Hip Adduction",
                "Hip Adduction Hip Abduction", "Abductor Adductor", "Adductor Abductor",
                "Hip Abductor Adductor", "Hip Adductor Abductor", "Inner Outer Thigh", "Outer Inner Thigh",
                "Odwodziciele przywodziciele", "Przywodziciele odwodziciele", "Зведення розведення ніг",
                "Розведення зведення ніг",
            ]
        ),
        GymMachineKind(
            "Hip Abduction",
            .lowerBody,
            exercises: ["Hip Abduction"],
            alsoCalled: ["Abductor", "Hip Abductor", "Outer Thigh", "Odwodziciele", "Розведення ніг"]
        ),
        GymMachineKind(
            "Hip Adduction",
            .lowerBody,
            exercises: ["Hip Adduction"],
            alsoCalled: ["Adductor", "Hip Adductor", "Inner Thigh", "Przywodziciele", "Зведення ніг"]
        ),
        GymMachineKind(
            "Calf Raise",
            .lowerBody,
            exercises: ["Standing Calf Raise", "Seated Calf Raise"],
            alsoCalled: ["Calf", "Wspięcia na palce", "Підйом на носки"],
            isOneOfSeveral: true
        ),
        GymMachineKind(
            "Standing Calf Raise",
            .lowerBody,
            exercises: ["Standing Calf Raise"],
            alsoCalled: ["Standing Calf", "Wspięcia na palce stojąc", "Підйом на носки стоячи"]
        ),
        GymMachineKind(
            "Seated Calf Raise",
            .lowerBody,
            exercises: ["Seated Calf Raise"],
            alsoCalled: ["Seated Calf", "Wspięcia na palce siedząc", "Підйом на носки сидячи"]
        ),
        GymMachineKind(
            "Abdominal Crunch",
            .trunk,
            exercises: ["Machine Crunch"],
            alsoCalled: ["Ab Crunch", "Abdominal", "Brzuch", "Прес"]
        ),
        GymMachineKind(
            "Back Extension",
            .hipHinge,
            exercises: ["Back Extension"],
            alsoCalled: ["Lower Back", "Hyperextension", "Prostowanie grzbietu", "Гіперекстензія"]
        ),
    ]
}
