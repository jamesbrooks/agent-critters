import Foundation

/// A hand-made village with every building, a part-built site, lamps, farms and three invented hamlets.
enum VillageDemo {
    static let mossbury = "k3f9a", pebblewick = "p7c21", fernholm = "f2e88"

    static var village: Village {
        var v = Village(width: 504, day: "2026-12-02")
        v.districts = [
            District(clan: mossbury, hamlet: "Mossbury", hue: 30, x: 36, fireX: 14, level: .house),
            District(clan: pebblewick, hamlet: "Pebblewick", hue: 174, x: 198, fireX: 178, level: .cottage),
            District(clan: fernholm, hamlet: "Fernholm", hue: 340, x: 306, fireX: 290, level: .tent),
        ]
        v.buildings = [
            Building(civic: .windmill, x: 66), Building(civic: .well, x: 160), Building(civic: .workshop, x: 232),
            Building(civic: .library, x: 272), Building(civic: .bell, x: 328), Building(civic: .bakery, x: 356),
            Building(civic: .bridge, x: 399), Building(civic: .dock, x: 452), Building(civic: .lighthouse, x: 480),
        ]
        v.sites = [Site(blueprint: .home(clan: fernholm, level: .hut), x: 306, progress: 0.45)]
        v.lamps = [4, 116, 170, 254, 340, 422, 440].enumerated().map { i, x in
            Lamp(x: x, clan: [mossbury, pebblewick, fernholm][i % 3])
        }
        v.farms = [Farm(x: 84, growth: 0.2), Farm(x: 94, growth: 0.7), Farm(x: 104, growth: 1), Farm(x: 372, growth: 0.5)]
        v.stock = Stock(timber: 14, stone: 9, grain: 12)
        v.totals.commits = 9
        v.totals.testsPass = 31
        v.stream = 386
        v.sea = 458
        v.store = 128
        return v
    }

    static let live = VillageLive(working: true, commandRunning: true, blocked: false, lastTest: true,
                                  litClans: [mossbury], fires: [pebblewick])
}

/// `AgentCritters --village ...`: offscreen renders that exit before the app starts.
enum VillageArtCLI {
    static let usage = """
    usage: AgentCritters --village demo <out.png> [--hour 18.5] [--season summer] [--scale 4] [--strip] [--backdrop 808080]
           AgentCritters --village postcard-demo <out.png> [--season summer] [--scale 4]
    """

    static func run(_ args: [String]) -> Int32 {
        guard args.count >= 2 else { return fail(usage) }
        let command = args[0], out = URL(fileURLWithPath: args[1])
        var hour = 12.0, season = Season.summer, scale = 4, strip = false
        var backdrop: RGBA?
        var rest = Array(args.dropFirst(2))
        while !rest.isEmpty {
            let flag = rest.removeFirst()
            if flag == "--strip" { strip = true; continue }
            guard let value = rest.first else { return fail("\(flag) needs a value\n\(usage)") }
            rest.removeFirst()
            switch flag {
            case "--hour":
                guard let h = Double(value), (0..<48).contains(h) else { return fail("--hour takes a number like 18.5") }
                hour = h
            case "--season":
                guard let s = Season(rawValue: value.lowercased()) else { return fail("--season takes spring, summer, autumn or winter") }
                season = s
            case "--scale":
                guard let s = Int(value), (1...16).contains(s) else { return fail("--scale takes 1 to 16") }
                scale = s
            case "--backdrop":
                guard let hex = UInt32(value.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else {
                    return fail("--backdrop takes a colour like 808080")
                }
                backdrop = RGBA(hex: hex)
            default: return fail("unknown option \(flag)\n\(usage)")
            }
        }

        var canvas: PixelCanvas
        switch command {
        case "demo":
            canvas = strip
                ? VillageArt.strip(village: VillageDemo.village, live: VillageDemo.live, hour: hour, season: season).flattened()
                : VillageArt.scene(village: VillageDemo.village, live: VillageDemo.live, hour: hour, season: season, clock: 1)
        case "postcard-demo":
            canvas = VillageArt.postcard(village: VillageDemo.village, season: season)
        default:
            return fail(usage)
        }
        if let backdrop {
            var under = PixelCanvas(width: canvas.width, height: canvas.height, originX: canvas.originX, originY: canvas.originY, fill: backdrop)
            under.draw(canvas)
            canvas = under
        }
        do {
            try canvas.png(scale: scale).write(to: out)
        } catch {
            return fail("couldn't write \(out.path): \(error.localizedDescription)")
        }
        print("wrote \(out.path) (\(canvas.width * scale)x\(canvas.height * scale))")
        return 0
    }

    private static func fail(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        return 2
    }
}
