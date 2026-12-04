import Foundation

/// Three roof and trim colourings for each daily building and home level, picked by the day; landmarks keep one look.
extension VillageArt {
    struct Look {
        var roof: (UInt32, UInt32)?
        var walls: (UInt32, UInt32)?
        var wood: (UInt32, UInt32)?
        var thatch: (UInt32, UInt32)?
        var canvas: (UInt32, UInt32)?
        var iron: UInt32?
        var awning: UInt32?
    }

    static let red = (UInt32(0xb8483a), UInt32(0x83302a))
    static let slate = (UInt32(0x5f6f8e), UInt32(0x414c66))
    static let moss = (UInt32(0x6d8a45), UInt32(0x4b6330))
    static let terracotta = (UInt32(0xc8763e), UInt32(0x8f4f26))
    static let cream = (UInt32(0xe8e2d6), UInt32(0xc4baa8))
    static let ochre = (UInt32(0xead8c0), UInt32(0xc6b090))
    static let chalk = (UInt32(0xdcdfe6), UInt32(0xb4b9c6))

    static func looks(_ civic: Civic) -> [Look] {
        switch civic {
        case .well: [Look(roof: red), Look(roof: slate), Look(roof: terracotta)]
        case .windmill: [Look(roof: red, walls: cream), Look(roof: slate, walls: chalk), Look(roof: moss, walls: ochre)]
        case .workshop: [Look(wood: (0x9a6a3a, 0x6b4423), iron: 0x3d3d44), Look(wood: (0x8a5c34, 0x5e3c20), iron: 0x7a3f32),
                         Look(wood: (0xa07a4a, 0x73532e), iron: 0x3f5a4a)]
        case .bell: [Look(roof: red), Look(roof: slate), Look(roof: moss)]
        case .bakery: [Look(roof: red, awning: 0xe5533d), Look(roof: terracotta, awning: 0x3f7fbf), Look(roof: slate, awning: 0x5c9e48)]
        default: []
        }
    }

    static func looks(_ level: HomeLevel) -> [Look] {
        switch level {
        case .none: []
        case .tent: [Look(canvas: (0xeadfc4, 0xc4b089)), Look(canvas: (0xdfe3cf, 0xb3b894)), Look(canvas: (0xe8d6c0, 0xc0a488))]
        case .hut: [Look(thatch: (0xd9b45a, 0xa88432)), Look(wood: (0x8a6446, 0x5e4230), thatch: (0xe8d49a, 0xb89e62)),
                    Look(wood: (0xa87444, 0x74502a), thatch: (0xa8844a, 0x7a5c30))]
        case .cottage: [Look(roof: red), Look(roof: terracotta), Look(roof: moss)]
        case .house: [Look(roof: red, walls: cream), Look(roof: slate, walls: chalk), Look(roof: terracotta, walls: ochre)]
        }
    }

    /// The palette with today's look for one building; `key` names it, with the hamlet's id for homes.
    static func look(_ p: VillagePalette, _ looks: [Look], day: String, key: String) -> VillagePalette {
        guard !looks.isEmpty else { return p }
        var hash: UInt32 = 2_166_136_261
        for byte in "\(day)|\(key)".utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        let look = looks[Int(hash % UInt32(looks.count))]
        var q = p
        if let (a, b) = look.roof { q.roof = p.tint(a); q.roofD = p.tint(b) }
        if let (a, b) = look.thatch { q.thatch = p.tint(a); q.thatchD = p.tint(b) }
        if let (a, b) = look.canvas { q.canvas = p.tint(a); q.canvasD = p.tint(b) }
        if let iron = look.iron { q.iron = p.tint(iron) }
        if let awning = look.awning { q.awning = p.tint(awning) }
        if let (a, b) = look.walls { q.plaster = p.tint(a); q.plasterD = p.tint(b) }
        if let (a, b) = look.wood { q.wood = p.tint(a); q.woodD = p.tint(b) }
        return q
    }

    static func look(_ p: VillagePalette, _ civic: Civic, day: String) -> VillagePalette {
        look(p, looks(civic), day: day, key: civic.rawValue)
    }

    static func look(_ p: VillagePalette, _ level: HomeLevel, clan: String, day: String) -> VillagePalette {
        look(p, looks(level), day: day, key: "\(clan)|\(level)")
    }
}
