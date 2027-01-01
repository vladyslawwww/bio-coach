/// Number words in English, Polish and Ukrainian.
extension SpokenText {
    static let points: Set = ["point", "przecinek", "кома", "крапка"]
    /// Zero as it is said after the point.
    static let zeros: Set = ["zero", "oh", "o", "нуль", "ноль"]
    /// Parts of a kilogram said after the whole number.
    static let parts: [(words: [String], value: Double)] = [
        (["and", "a", "half"], 0.5), (["and", "half"], 0.5), (["i", "pol"], 0.5), (["z", "polowa"], 0.5),
        (["і", "пів"], 0.5), (["з", "половиною"], 0.5),
        (["and", "a", "quarter"], 0.25), (["i", "cwierc"], 0.25), (["і", "чверть"], 0.25),
        (["з", "чвертю"], 0.25),
        (["and", "three", "quarters"], 0.75), (["i", "trzy", "czwarte"], 0.75),
        (["і", "три", "чверті"], 0.75),
    ]

    static let values: [String: Int] = {
        var values: [String: Int] = [:]
        for (value, names) in names {
            for name in names.split(separator: " ") {
                values[folded(String(name))] = value
            }
        }
        return values
    }()

    private static let names: [Int: String] = [
        0: "zero нуль",
        1: "one jeden jedno jedna один одна одне",
        2: "two dwa dwie dwóch два дві двох",
        3: "three trzy trzech три трьох",
        4: "four cztery czterech чотири чотирьох",
        5: "five pięć pięciu пять пяти",
        6: "six sześć sześciu шість шести",
        7: "seven siedem siedmiu сім семи",
        8: "eight osiem ośmiu вісім восьми",
        9: "nine dziewięć dziewięciu девять девяти",
        10: "ten dziesięć dziesięciu десять десяти",
        11: "eleven jedenaście jedenastu одинадцять",
        12: "twelve dwanaście dwunastu дванадцять",
        13: "thirteen trzynaście trzynastu тринадцять",
        14: "fourteen czternaście czternastu чотирнадцять",
        15: "fifteen piętnaście piętnastu пятнадцять",
        16: "sixteen szesnaście szesnastu шістнадцять",
        17: "seventeen siedemnaście siedemnastu сімнадцять",
        18: "eighteen osiemnaście osiemnastu вісімнадцять",
        19: "nineteen dziewiętnaście dziewiętnastu девятнадцять",
        20: "twenty dwadzieścia dwudziestu двадцять",
        30: "thirty trzydzieści trzydziestu тридцять",
        40: "forty czterdzieści czterdziestu сорок",
        50: "fifty pięćdziesiąt pięćdziesięciu пятдесят",
        60: "sixty sześćdziesiąt sześćdziesięciu шістдесят",
        70: "seventy siedemdziesiąt siedemdziesięciu сімдесят",
        80: "eighty osiemdziesiąt osiemdziesięciu вісімдесят",
        90: "ninety dziewięćdziesiąt dziewięćdziesięciu девяносто",
        100: "sto stu сто",
        200: "dwieście двісті",
        300: "trzysta триста",
        400: "czterysta чотириста",
    ]
}
