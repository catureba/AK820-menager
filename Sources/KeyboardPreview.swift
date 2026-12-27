import SwiftUI

/// Posição de cada tecla em unidades (1 = uma tecla comum).
struct KeyCap {
    let label: String
    let x, y, w: Double
    var cx: Double { x + w / 2 }
    var cy: Double { y + 0.5 }
}

let keyLayout: [KeyCap] = {
    let rows: [[(String, Double)]] = [
        [("Esc", 1), ("F1", 1), ("F2", 1), ("F3", 1), ("F4", 1), ("F5", 1), ("F6", 1), ("F7", 1), ("F8", 1),
         ("F9", 1), ("F10", 1), ("F11", 1), ("F12", 1), ("Del", 1)],
        [("`", 1), ("1", 1), ("2", 1), ("3", 1), ("4", 1), ("5", 1), ("6", 1), ("7", 1), ("8", 1), ("9", 1),
         ("0", 1), ("-", 1), ("=", 1), ("⌫", 2), ("Home", 1)],
        [("Tab", 1.5), ("Q", 1), ("W", 1), ("E", 1), ("R", 1), ("T", 1), ("Y", 1), ("U", 1), ("I", 1), ("O", 1),
         ("P", 1), ("[", 1), ("]", 1), ("\\", 1.5), ("PgUp", 1)],
        [("Caps", 1.75), ("A", 1), ("S", 1), ("D", 1), ("F", 1), ("G", 1), ("H", 1), ("J", 1), ("K", 1),
         ("L", 1), (";", 1), ("'", 1), ("Enter", 2.25), ("PgDn", 1)],
        [("Shift", 2.25), ("Z", 1), ("X", 1), ("C", 1), ("V", 1), ("B", 1), ("N", 1), ("M", 1), (",", 1),
         (".", 1), ("/", 1), ("Shift", 1.75), ("↑", 1)],
        [("Ctrl", 1.25), ("Win", 1.25), ("Alt", 1.25), ("", 6.25), ("Alt", 1), ("Fn", 1), ("Ctrl", 1),
         ("←", 1), ("↓", 1), ("→", 1)],
    ]
    return rows.enumerated().flatMap { y, row -> [KeyCap] in
        var x = 0.0
        return row.map { label, w in
            defer { x += w }
            // A seta para cima fica alinhada sobre a seta para baixo.
            return KeyCap(label: label, x: label == "↑" ? 14 : x, y: Double(y), w: w)
        }
    }
}()

struct LightSettings {
    var mode: Int
    var brightness, speed: Double
    var direction: Int
    var rainbow: Bool
    var color: (r: Double, g: Double, b: Double)
}

/// Simulação aproximada: o teclado não informa as cores reais das teclas.
enum LightSimulation {
    static func noise(_ a: Int, _ b: Int = 0) -> Double {
        let v = sin(Double(a) * 12.9898 + Double(b) * 78.233) * 43758.5453
        return v - floor(v)
    }

    static func frac(_ v: Double) -> Double { v - floor(v) }

    /// Intensidade (0...1) e matiz (0...1) de uma tecla no instante t.
    static func sample(_ s: LightSettings, key: Int, t: Double, presses: [(key: Int, at: Double)]) -> (Double, Double) {
        let k = keyLayout[key]
        let width = 16.0, height = 6.0
        let dx = k.cx - width / 2, dy = (k.cy - height / 2) * 1.6
        let radius = (dx * dx + dy * dy).squareRoot()
        // Posição ao longo do sentido escolhido: 0 esquerda, 1 baixo, 2 cima, 3 direita.
        let axis: Double = [k.cx / width, -k.cy / height, k.cy / height, -k.cx / width][s.direction]
        var level = 1.0
        var hue = frac(axis + t * 0.2)

        func distance(_ p: Int) -> Double {
            let o = keyLayout[p]
            return ((o.cx - k.cx) * (o.cx - k.cx) + (o.cy - k.cy) * (o.cy - k.cy)).squareRoot()
        }
        func strongest(_ f: (_ key: Int, _ age: Double) -> Double) -> Double {
            presses.reduce(0) { best, p in
                let age = t - p.at
                return age < 0 || age > 2.5 ? best : max(best, f(p.key, age))
            }
        }

        switch s.mode {
        case 0: level = 0
        case 1: break
        case 2: level = strongest { p, age in p == key ? 1 - age / 1.2 : 0 }
        case 3: level = 1 - strongest { p, age in p == key ? 1 - age / 1.2 : 0 }
        case 4:
            let slot = Int(floor(t * 1.5 + noise(key) * 7))
            level = noise(key, slot) > 0.7 ? sin(frac(t * 1.5 + noise(key) * 7) * .pi) : 0
        case 5:
            let column = Int(k.cx)
            let head = frac(t * 0.6 + noise(column, 3)) * (height + 3)
            let behind = head - k.cy
            level = behind >= 0 && behind < 2.5 ? 1 - behind / 2.5 : 0
        case 6: hue = frac(noise(key) + floor(t * 1.2 + noise(key, 1)) * 0.37)
        case 7: level = 0.5 - 0.5 * cos(t * 2); hue = frac(floor(t / .pi) * 0.17)
        case 8: hue = frac(t * 0.15)
        case 9: level = 0.5 + 0.5 * sin(radius * 1.2 - t * 5); hue = frac(radius / 9 - t * 0.3)
        case 10: hue = frac(axis - t * 0.1); level = 0.25 + 0.75 * (0.5 + 0.5 * sin(axis * 6.28 + t * 3))
        case 11: level = 0.5 + 0.5 * sin(k.cx * 0.7 + sin(k.cy + t) * 2 - t * 3)
        case 12:
            let angle = atan2(dy, dx) / (2 * .pi)
            hue = frac(angle + t * 0.3); level = pow(0.5 + 0.5 * cos((angle - t * 0.3) * 2 * .pi), 2)
        case 13: level = strongest { p, age in abs(distance(p) - age * 5) < 0.9 && age < 0.8 ? 1 - age : 0 }
        case 14:
            level = strongest { p, age in
                let o = keyLayout[p]
                guard o.y == k.y else { return 0 }
                return abs(abs(o.cx - k.cx) - age * 12) < 1.2 ? 1 - age / 1.5 : 0
            }
        case 15: level = strongest { p, age in abs(distance(p) - age * 7) < 0.8 ? 1 - age / 2.5 : 0 }
        case 16:
            let n = Double(keyLayout.count)
            let behind = frac((t * 14 - Double(key)) / n) * n
            level = behind < 14 ? 1 - behind / 14 : 0; hue = frac(Double(key) / n + t * 0.1)
        case 17: level = max(0, 1 - abs(radius - frac(t * 0.7) * 11) / 3)
        case 18: level = 0.5 + 0.5 * sin((k.cx + k.cy * 2) * 0.6 - t * 3 * (s.direction == 0 ? 1 : -1))
        default:
            let center = (0.5 - 0.5 * cos(t * 1.8)) * width
            level = max(0, 1 - abs(k.cx - center) / 2.5)
        }
        return (max(0, min(1, level)), hue)
    }
}

struct KeyboardPreview: View {
    let settings: LightSettings
    @State private var clicks: [(key: Int, at: Double)] = []
    @State private var start = Date()

    private let unit = 36.0

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { canvas, _ in
                draw(canvas, t: context.date.timeIntervalSince(start))
            }
        }
        .frame(width: unit * 16 + 16, height: unit * 6 + 16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.08)))
        .gesture(SpatialTapGesture().onEnded { tap in
            let x = (tap.location.x - 8) / unit, y = (tap.location.y - 8) / unit
            guard let key = keyLayout.firstIndex(where: {
                x >= $0.x && x < $0.x + $0.w && y >= $0.y && y < $0.y + 1
            }) else { return }
            let now = Date().timeIntervalSince(start)
            clicks = clicks.filter { now - $0.at < 2.5 } + [(key, now)]
        })
    }

    private func draw(_ canvas: GraphicsContext, t raw: Double) {
        let rate = 0.35 + settings.speed * 0.3
        // Toques simulados, para os efeitos que reagem à digitação (some o efeito de um clique real junto).
        let slot = Int(raw / 0.45)
        var presses = (max(0, slot - 6)...slot).map {
            (key: Int(LightSimulation.noise($0, 9) * Double(keyLayout.count)), at: Double($0) * 0.45)
        }
        presses += clicks
        // A velocidade acelera a animação, inclusive a resposta aos toques.
        let scaled = presses.map { (key: $0.key, at: $0.at * rate) }
        let dim = settings.brightness / 5

        for (i, key) in keyLayout.enumerated() {
            let (level, hue) = LightSimulation.sample(settings, key: i, t: raw * rate, presses: scaled)
            let c = settings.color
            let light: Color = settings.rainbow
                ? Color(hue: hue, saturation: 0.9, brightness: 1)
                : Color(red: c.r, green: c.g, blue: c.b)
            let rect = CGRect(x: 8 + key.x * unit + 2, y: 8 + key.y * unit + 2,
                              width: key.w * unit - 4, height: unit - 4)
            let shape = Path(roundedRect: rect, cornerRadius: 5)
            canvas.fill(shape, with: .color(Color(white: 0.17)))
            canvas.fill(shape, with: .color(light.opacity(level * dim * 0.85)))
            canvas.stroke(shape, with: .color(light.opacity(level * dim)), lineWidth: 1.2)
            canvas.draw(Text(key.label).font(.system(size: 10, weight: .semibold)).foregroundColor(.white),
                        at: CGPoint(x: rect.midX, y: rect.midY))
        }
        // Área da telinha e do botão giratório (posição ilustrativa).
        let screen = CGRect(x: 8 + 14.15 * unit, y: 10, width: 1.7 * unit, height: unit - 4)
        canvas.fill(Path(roundedRect: screen, cornerRadius: 4), with: .color(.black))
        canvas.draw(Text("tela").font(.system(size: 9)).foregroundColor(.gray),
                    at: CGPoint(x: screen.midX, y: screen.midY))
    }
}
