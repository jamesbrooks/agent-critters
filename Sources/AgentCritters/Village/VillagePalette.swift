import Foundation

enum Season: String, CaseIterable, Sendable {
    case spring, summer, autumn, winter

    /// The season at `date` in the time zone's hemisphere, by meteorological months.
    static func current(date: Date = Date(), timeZone: TimeZone = .current) -> Season {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let month = calendar.component(.month, from: date)
        let north: Season = switch month {
        case 3...5: .spring
        case 6...8: .summer
        case 9...11: .autumn
        default: .winter
        }
        guard isSouthern(timeZone) else { return north }
        return switch north {
        case .spring: .autumn
        case .summer: .winter
        case .autumn: .spring
        case .winter: .summer
        }
    }

    /// By the zone's latitude in zone.tab, or the list below for zones it doesn't have.
    static func isSouthern(_ timeZone: TimeZone) -> Bool {
        if let at = Daylight.coordinates(timeZone) { return at.latitude < 0 }
        let id = timeZone.identifier
        if southernPrefixes.contains(where: { id.hasPrefix($0) }) { return true }
        return southernZones.contains(id)
    }

    private static let southernPrefixes = ["Australia/", "Antarctica/", "America/Argentina/", "Brazil/", "Chile/", "NZ"]
    private static let southernZones: Set<String> = [
        "Pacific/Auckland", "Pacific/Chatham", "Pacific/Fiji", "Pacific/Tongatapu", "Pacific/Apia", "Pacific/Noumea",
        "Pacific/Port_Moresby", "Pacific/Bougainville", "Pacific/Efate", "Pacific/Norfolk", "Pacific/Rarotonga",
        "Pacific/Tahiti", "Pacific/Marquesas", "Pacific/Gambier", "Pacific/Pitcairn", "Pacific/Pago_Pago", "Pacific/Niue",
        "Pacific/Easter", "Pacific/Guadalcanal", "Pacific/Funafuti", "Pacific/Wallis", "Pacific/Fakaofo", "Pacific/Nauru",
        "America/Santiago", "America/Punta_Arenas", "America/Sao_Paulo", "America/Montevideo", "America/Asuncion",
        "America/La_Paz", "America/Lima", "America/Bahia", "America/Fortaleza", "America/Recife", "America/Maceio",
        "America/Belem", "America/Cuiaba", "America/Campo_Grande", "America/Porto_Velho", "America/Rio_Branco",
        "America/Manaus", "America/Araguaina", "America/Noronha", "America/Santarem", "America/Eirunepe",
        "America/Guayaquil", "America/Buenos_Aires", "America/Cordoba", "America/Mendoza",
        "Africa/Johannesburg", "Africa/Maputo", "Africa/Harare", "Africa/Lusaka", "Africa/Windhoek", "Africa/Gaborone",
        "Africa/Maseru", "Africa/Mbabane", "Africa/Blantyre", "Africa/Lubumbashi", "Africa/Luanda", "Africa/Kinshasa",
        "Africa/Dar_es_Salaam", "Africa/Bujumbura", "Africa/Kigali", "Africa/Brazzaville",
        "Indian/Antananarivo", "Indian/Mauritius", "Indian/Reunion", "Indian/Mayotte", "Indian/Comoro", "Indian/Kerguelen",
        "Atlantic/St_Helena", "Atlantic/Stanley", "Atlantic/South_Georgia",
        "Asia/Jakarta", "Asia/Makassar", "Asia/Jayapura", "Asia/Dili",
    ]
}

/// The strip's four lighting palettes (form.md "Back-row strip").
enum TimeOfDay: String, CaseIterable, Sendable {
    case day, golden, dusk, night

    /// Day 08:00 to 17:00, golden 17:00 to 18:30 and 06:00 to 08:00, dusk 18:30 to 20:00, night 20:00 to 06:00.
    init(hour: Double) {
        let h = hour.truncatingRemainder(dividingBy: 24) + (hour < 0 ? 24 : 0)
        switch h {
        case 6..<8, 17..<18.5: self = .golden
        case 8..<17: self = .day
        case 18.5..<20: self = .dusk
        default: self = .night
        }
    }

    var tint: (colour: RGBA, amount: Double) {
        switch self {
        case .day: (RGBA(hex: 0x000000), 0)
        case .golden: (RGBA(hex: 0xff9a3d), 0.15)
        case .dusk: (RGBA(hex: 0x2a2350), 0.35)
        case .night: (RGBA(hex: 0x141a33), 0.55)
        }
    }

    /// How dark the sky is, 0 at day to 1 at night, for the sky gradient and stars.
    var darkness: Double {
        switch self {
        case .day: 0
        case .golden: 0.2
        case .dusk: 0.6
        case .night: 1
        }
    }

    var lampsLit: Bool { self == .dusk || self == .night }
}

/// The prototype's palette `C` (render.js, render2.js), shifted toward the time of day's tint.
struct VillagePalette: Sendable {
    let time: TimeOfDay
    let season: Season
    /// The pieces a building's daily look can change (see `VillageArt.look`).
    var wood, woodD, thatch, thatchD, roof, roofD, plaster, plasterD, canvas, canvasD, iron, awning: RGBA
    let woodL, stone, stoneD, glass, door: RGBA
    let dirt, dirtD, grass, grassD, leaf, crop: RGBA
    let smoke, rain: RGBA
    let water, waterD, waterL, brick, brickD, plank, snow, snowD, paper, book1, book2, book3, sand: RGBA
    /// Lit windows and lamps keep their own colours at every time of day.
    let lit = RGBA(hex: 0xffd36b)
    let lampOn = RGBA(hex: 0xfff0b0)
    let fireO = RGBA(hex: 0xff8a3d)
    let fireY = RGBA(hex: 0xffd34d)
    let fireR = RGBA(hex: 0xe5533d)

    var snowy: Bool { season == .winter }

    init(time: TimeOfDay, season: Season) {
        self.time = time
        self.season = season
        let (to, f) = time.tint
        func t(_ hex: UInt32) -> RGBA { RGBA(hex: hex).mix(to, f) }
        wood = t(0x9a6a3a); woodD = t(0x6b4423); woodL = t(0xc08a52); thatch = t(0xd9b45a); thatchD = t(0xa88432)
        roof = t(0xb8483a); roofD = t(0x83302a); stone = t(0xa9adb2); stoneD = t(0x72777e); plaster = t(0xe8e2d6)
        plasterD = t(0xc4baa8); glass = t(0x2b3350); door = t(0x4a2f1a); canvas = t(0xeadfc4); canvasD = t(0xc4b089)
        dirt = t(0x6e4c2e); dirtD = t(0x4f3520); crop = t(0xe8c547); iron = t(0x3d3d44); smoke = t(0xcfcfd6); rain = t(0x7fb7ff)
        water = t(0x3d7fd6); waterD = t(0x2c5fa8); waterL = t(0x8fc4ff); brick = t(0xb5573f); brickD = t(0x8a3e2c)
        plank = t(0xc9925a); snow = t(0xeef3ff); snowD = t(0xc6d0e6); paper = t(0xf3ead2); book1 = t(0xc2563a)
        book2 = t(0x3f7fbf); book3 = t(0x5c9e48); sand = t(0xd8c08a); awning = t(0xe5533d)
        switch season {
        case .spring: grass = t(0x62a84c); grassD = t(0x447f37); leaf = t(0x7cc95a)
        case .summer: grass = t(0x5c9e48); grassD = t(0x3f7a34); leaf = t(0x58b44c)
        case .autumn: grass = t(0xa3934a); grassD = t(0x7a6a34); leaf = t(0xe08a3a)
        case .winter: grass = t(0xe4ebf7); grassD = t(0xb9c4dc); leaf = t(0x9fb0c8)
        }
    }

    /// Any other prototype colour, shifted the same way.
    func tint(_ hex: UInt32) -> RGBA { tint(RGBA(hex: hex)) }

    func tint(_ c: RGBA) -> RGBA {
        let (to, f) = time.tint
        return f == 0 ? c : c.mix(to, f)
    }

    func clan(_ hue: Int) -> RGBA { tint(VillagePalette.clanColour(hue: hue)) }

    /// A clan's colour from its hue: fixed saturation, lightness picked so every hue is about as bright as the prototype's.
    static func clanColour(hue: Int) -> RGBA { clanColours[((hue % 360) + 360) % 360] }

    private static let clanColours: [RGBA] = (0..<360).map { hue in
        var lo = 0.35, hi = 0.8
        for _ in 0..<20 {
            let mid = (lo + hi) / 2
            if luminance(hsl(Double(hue), 0.78, mid)) < 0.3 { lo = mid } else { hi = mid }
        }
        let (r, g, b) = hsl(Double(hue), 0.78, (lo + hi) / 2)
        return RGBA(UInt8(jsRound(r * 255)), UInt8(jsRound(g * 255)), UInt8(jsRound(b * 255)))
    }

    private static func hsl(_ h: Double, _ s: Double, _ l: Double) -> (Double, Double, Double) {
        let c = (1 - abs(2 * l - 1)) * s, hp = h / 60, x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1)), m = l - c / 2
        let (r, g, b): (Double, Double, Double) = switch Int(hp) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        return (r + m, g + m, b + m)
    }

    private static func luminance(_ rgb: (Double, Double, Double)) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(rgb.0) + 0.7152 * lin(rgb.1) + 0.0722 * lin(rgb.2)
    }
}
