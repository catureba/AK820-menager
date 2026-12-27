import SwiftUI
import Combine
import ImageIO
import UniformTypeIdentifiers

// MARK: - Imagem para a tela 128x128

struct ScreenImage {
    var frames: [[UInt8]] = []
    var delays: [Int] = []
    var images: [CGImage] = []
    var truncated = false

    /// Pixels RGBA -> RGB565 little-endian, o formato da tela.
    static func rgb565(_ rgba: [UInt8]) -> [UInt8] {
        var frame = [UInt8]()
        frame.reserveCapacity(32768)
        for p in stride(from: 0, to: rgba.count, by: 4) {
            let v = (UInt16(rgba[p] & 0xF8) << 8) | (UInt16(rgba[p + 1] & 0xFC) << 3) | UInt16(rgba[p + 2] >> 3)
            frame.append(UInt8(v & 0xFF)); frame.append(UInt8(v >> 8))
        }
        return frame
    }

    static func load(_ url: URL, whole: Bool = false) throws -> ScreenImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(src) > 0
        else { throw KeyboardError(message: "Não consegui ler essa imagem.") }
        var out = ScreenImage()
        let total = CGImageSourceGetCount(src)
        out.truncated = total > 140
        for i in 0..<min(total, 140) {
            // Miniatura grande o bastante para cortar sem perder definição e já na orientação certa.
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                           kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: 512] as CFDictionary
            guard let image = CGImageSourceCreateThumbnailAtIndex(src, i, options) else { continue }
            var rgba = [UInt8](repeating: 0, count: 128 * 128 * 4)
            let drawn: CGImage? = rgba.withUnsafeMutableBytes { raw in
                guard let ctx = CGContext(data: raw.baseAddress, width: 128, height: 128, bitsPerComponent: 8,
                                          bytesPerRow: 512, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
                let sx = 128 / CGFloat(image.width), sy = 128 / CGFloat(image.height)
                let scale = whole ? min(sx, sy) : max(sx, sy)
                let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
                ctx.interpolationQuality = .high
                ctx.draw(image, in: CGRect(x: (128 - w) / 2, y: (128 - h) / 2, width: w, height: h))
                return ctx.makeImage()
            }
            guard let drawn else { continue }
            out.frames.append(rgb565(rgba))
            out.images.append(drawn)
            let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let seconds = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
                ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
            out.delays.append(max(30, min(500, Int(seconds * 1000))))
        }
        return out
    }
}

// MARK: - Teclas

/// Índice de cada tecla física no teclado.
let physicalKeys: [(String, Int)] = {
    var k: [(String, Int)] = [("Esc", 1)]
    k += (1...12).map { ("F\($0)", $0 + 1) }
    k += [("Delete", 119), ("Home", 117), ("Page Up", 118), ("Page Down", 121), ("`", 19)]
    k += zip("1234567890", 20...29).map { (String($0), $1) }
    k += [("-", 30), ("=", 31), ("Backspace", 103), ("Tab", 37)]
    k += zip("QWERTYUIOP", 38...47).map { (String($0), $1) }
    k += [("[", 48), ("]", 49), ("\\", 67), ("Caps Lock", 55)]
    k += zip("ASDFGHJKL", 56...64).map { (String($0), $1) }
    k += [(";", 65), ("'", 66), ("Enter", 85), ("Shift esquerdo", 73)]
    k += zip("ZXCVBNM", 74...80).map { (String($0), $1) }
    k += [(",", 81), (".", 82), ("/", 83), ("Shift direito", 84), ("Ctrl esquerdo", 91), ("Win / Cmd", 92),
          ("Alt esquerdo", 93), ("Espaço", 94), ("Alt direito", 95), ("Ctrl direito", 98),
          ("↑", 101), ("←", 99), ("↓", 100), ("→", 102)]
    return k
}()

/// Código de tecla do macOS -> (código HID, nome)
let macToHID: [UInt16: (UInt8, String)] = {
    var m: [UInt16: (UInt8, String)] = [:]
    let letters: [UInt16] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6]
    for (i, code) in letters.enumerated() { m[code] = (UInt8(4 + i), String(UnicodeScalar(UInt8(65 + i)))) }
    let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]
    for (i, code) in digits.enumerated() { m[code] = (UInt8(0x1E + i), String((i + 1) % 10)) }
    let fkeys: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    for (i, code) in fkeys.enumerated() { m[code] = (UInt8(0x3A + i), "F\(i + 1)") }
    let other: [(UInt16, UInt8, String)] = [
        (36, 0x28, "Enter"), (53, 0x29, "Esc"), (51, 0x2A, "⌫"), (48, 0x2B, "Tab"), (49, 0x2C, "Espaço"),
        (27, 0x2D, "-"), (24, 0x2E, "="), (33, 0x2F, "["), (30, 0x30, "]"), (42, 0x31, "\\"), (41, 0x33, ";"),
        (39, 0x34, "'"), (50, 0x35, "`"), (43, 0x36, ","), (47, 0x37, "."), (44, 0x38, "/"), (57, 0x39, "Caps"),
        (115, 0x4A, "Home"), (116, 0x4B, "PgUp"), (117, 0x4C, "Del"), (119, 0x4D, "End"), (121, 0x4E, "PgDn"),
        (124, 0x4F, "→"), (123, 0x50, "←"), (125, 0x51, "↓"), (126, 0x52, "↑"), (10, 0x64, "§"), (94, 0x87, "/ (ABNT)"),
        (59, 0xE0, "⌃"), (56, 0xE1, "⇧"), (58, 0xE2, "⌥"), (55, 0xE3, "⌘"),
        (62, 0xE4, "⌃ dir."), (60, 0xE5, "⇧ dir."), (61, 0xE6, "⌥ dir."), (54, 0xE7, "⌘ dir.")]
    for (code, hid, name) in other { m[code] = (hid, name) }
    return m
}()

func describe(_ events: [MacroEvent]) -> String {
    let names = Dictionary(macToHID.values.map { ($0.0, $0.1) }, uniquingKeysWith: { a, _ in a })
    return events.map { "\(names[$0.usage] ?? "?")\($0.down ? "↓" : "↑")" }.joined(separator: " ")
}

// MARK: - Estado

@MainActor
final class Model: ObservableObject {
    @Published var status = ""
    @Published var busy = false
    @Published var connected = false
    @Published var progress = 0.0
    @Published var macros: [Macro] = []
    @Published var recording = false
    @Published var events: [MacroEvent] = []
    @Published var slides: [Slide] = []

    func addSlide(_ url: URL) {
        do {
            let image = try ScreenImage.load(url)
            guard !image.frames.isEmpty else { throw KeyboardError(message: "Não consegui ler essa imagem.") }
            slides.append(Slide(url: url, image: image))
        } catch { status = error.localizedDescription }
    }

    func setWhole(_ id: UUID, _ whole: Bool) {
        guard let i = slides.firstIndex(where: { $0.id == id }) else { return }
        do {
            slides[i].image = try ScreenImage.load(slides[i].url, whole: whole)
            slides[i].whole = whole
        } catch { status = error.localizedDescription }
    }

    func move(_ index: Int, by step: Int) {
        guard slides.indices.contains(index + step) else { return }
        slides.swapAt(index, index + step)
    }

    private let keyboard = Keyboard()
    private let queue = DispatchQueue(label: "ak820.usb")
    private var monitor: Any?
    private var lastEvent = Date()
    private var held = Set<UInt16>()

    private let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AK820Control")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("macros.json")
    }()

    init() {
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Macro].self, from: data) {
            macros = saved
        }
        refresh()
    }

    func refresh() { connected = keyboard.isConnected }

    func run(_ done: String, _ work: @escaping (Keyboard) throws -> Void, onSuccess: (() -> Void)? = nil) {
        busy = true; status = "Enviando…"; progress = 0
        let keyboard = self.keyboard
        queue.async {
            var failure: String?
            do { try work(keyboard) } catch { failure = error.localizedDescription }
            DispatchQueue.main.async {
                self.busy = false
                self.status = failure ?? done
                if failure == nil { onSuccess?() }
                self.refresh()
            }
        }
    }

    /// Grava no teclado primeiro; só guarda no Mac se deu certo.
    func apply(_ new: [Macro]) {
        run("Macros gravadas no teclado.", { try $0.writeMacros(new) }) {
            self.macros = new
            try? JSONEncoder().encode(new).write(to: self.file)
        }
    }

    func toggleRecording() {
        if recording { stopRecording(); return }
        events = []; held = []; recording = true; lastEvent = Date()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] e in
            self?.capture(e)
            return nil
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        // Solta o que ficou pressionado, para a tecla não "travar".
        for code in held { if let k = macToHID[code] { add(k.0, down: false) } }
        held = []; recording = false
    }

    private func add(_ usage: UInt8, down: Bool) {
        let gap = Int(Date().timeIntervalSince(lastEvent) * 1000)
        if !events.isEmpty { events[events.count - 1].delayMs = max(10, min(2000, gap)) }
        events.append(MacroEvent(usage: usage, down: down, delayMs: 10))
        lastEvent = Date()
    }

    private func capture(_ e: NSEvent) {
        guard let (usage, _) = macToHID[e.keyCode] else { return }
        switch e.type {
        case .flagsChanged:
            if e.keyCode == 57 { add(usage, down: true); add(usage, down: false); return }
            let down = !held.contains(e.keyCode)
            if down { held.insert(e.keyCode) } else { held.remove(e.keyCode) }
            add(usage, down: down)
        case .keyDown:
            if e.isARepeat { return }
            add(usage, down: true)
            // Com ⌘ pressionado o macOS não avisa quando a tecla é solta.
            if e.modifierFlags.contains(.command) { add(usage, down: false) } else { held.insert(e.keyCode) }
        case .keyUp:
            if held.remove(e.keyCode) != nil { add(usage, down: false) }
        default: break
        }
    }
}

// MARK: - Telas

struct LightTab: View {
    @ObservedObject var model: Model
    @AppStorage("mode") private var mode = 0x0B
    @AppStorage("brightness") private var brightness = 5.0
    @AppStorage("speed") private var speed = 3.0
    @AppStorage("direction") private var direction = 0
    @AppStorage("rainbow") private var rainbow = true
    @AppStorage("color") private var hex = "FF0000"

    /// Escolher uma cor desliga o arco-íris, senão o teclado a ignora.
    private var color: Binding<Color> {
        Binding(get: {
            let v = Int(hex, radix: 16) ?? 0xFF0000
            return Color(.sRGB, red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255,
                         blue: Double(v & 0xFF) / 255)
        }, set: { new in
            guard let c = NSColor(new).usingColorSpace(.sRGB) else { return }
            let next = String(format: "%02X%02X%02X", Int(c.redComponent * 255 + 0.5),
                              Int(c.greenComponent * 255 + 0.5), Int(c.blueComponent * 255 + 0.5))
            if next != hex { hex = next; rainbow = false }
        })
    }

    static let modes = ["Desligado", "Cor fixa", "Acende ao tocar", "Apaga ao tocar", "Cintilante", "Chuva",
                        "Colorido", "Respiração", "Espectro", "Para fora", "Rolagem", "Ondulação", "Rotação",
                        "Explosão", "Lançamento", "Ondas na água", "Fluxo", "Pulsação", "Inclinação", "Vaivém"]

    private var settings: LightSettings {
        let c = NSColor(color.wrappedValue).usingColorSpace(.sRGB) ?? .red
        return LightSettings(mode: mode, brightness: brightness, speed: speed, direction: direction,
                             rainbow: rainbow, color: (c.redComponent, c.greenComponent, c.blueComponent))
    }

    var body: some View {
        VStack(spacing: 6) {
        KeyboardPreview(settings: settings)
        Text("Simulação aproximada. Clique nas teclas para testar os efeitos de toque.")
            .font(.caption).foregroundStyle(.secondary)
        Form {
            Picker("Efeito", selection: $mode) {
                ForEach(Array(Self.modes.enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
            }
            Slider(value: $brightness, in: 0...5, step: 1) { Text("Brilho: \(Int(brightness))") }
            Slider(value: $speed, in: 0...5, step: 1) { Text("Velocidade: \(Int(speed))") }
            Picker("Direção", selection: $direction) {
                Text("Esquerda").tag(0); Text("Baixo").tag(1); Text("Cima").tag(2); Text("Direita").tag(3)
            }
            Toggle("Arco-íris", isOn: $rainbow)
            ColorPicker("Cor", selection: color, supportsOpacity: false)
            Button("Aplicar") {
                let c = NSColor(color.wrappedValue).usingColorSpace(.sRGB) ?? .red
                let packet = Packets.light(mode: UInt8(mode), r: UInt8(c.redComponent * 255),
                                           g: UInt8(c.greenComponent * 255), b: UInt8(c.blueComponent * 255),
                                           rainbow: rainbow, brightness: Int(brightness),
                                           speed: Int(speed), direction: direction)
                model.run("Iluminação aplicada.", { try $0.setLight(packet) })
            }.disabled(model.busy)
        }.formStyle(.grouped)
        }.padding(.top, 8)
    }
}

struct MacroTab: View {
    @ObservedObject var model: Model
    @State private var name = ""
    @State private var key = 119
    @State private var mode = 0
    @State private var count = 1
    @State private var confirming = false
    @State private var pending: [Macro] = []

    func ask(_ new: [Macro]) { pending = new; confirming = true }

    var body: some View {
        Form {
            Section("Nova macro") {
                TextField("Nome", text: $name)
                Picker("Tecla que dispara", selection: $key) {
                    ForEach(physicalKeys, id: \.1) { Text($0.0).tag($0.1) }
                }
                Picker("Execução", selection: $mode) {
                    Text("Uma vez").tag(0); Text("Várias vezes").tag(1)
                    Text("Liga / desliga").tag(2); Text("Enquanto segura").tag(3)
                }
                if mode == 1 { Stepper("Repetições: \(count)", value: $count, in: 1...255) }
                Button(model.recording ? "Parar gravação" : "Gravar teclas") { model.toggleRecording() }
                if !model.events.isEmpty { Text(describe(model.events)).font(.system(.caption, design: .monospaced)) }
                Button("Salvar no teclado") {
                    var new = model.macros.filter { $0.keyIndex != key }
                    new.append(Macro(name: name.isEmpty ? "Macro" : name, keyIndex: key, mode: UInt8(mode),
                                     count: UInt8(count), events: model.events))
                    ask(new)
                }.disabled(model.busy || model.recording || model.events.isEmpty)
            }
            Section("No teclado (gravadas por este app)") {
                if model.macros.isEmpty { Text("Nenhuma").foregroundStyle(.secondary) }
                ForEach(model.macros) { m in
                    HStack {
                        Text("\(physicalKeys.first { $0.1 == m.keyIndex }?.0 ?? "?") — \(m.name)")
                        Spacer()
                        Button("Remover") { ask(model.macros.filter { $0.id != m.id }) }.disabled(model.busy)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear { if model.recording { model.stopRecording() } }
        .confirmationDialog("Regravar as teclas do teclado?", isPresented: $confirming) {
            Button("Gravar") { model.apply(pending) }
        } message: {
            Text("A camada principal e as macros são substituídas pelas deste app. Remapeamentos feitos em outro programa voltam ao padrão.")
        }
    }
}

struct ContentView: View {
    @StateObject private var model = Model()
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack {
            Label(model.connected ? "AK820 conectado" : "Teclado não encontrado",
                  systemImage: model.connected ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(model.connected ? .green : .secondary)
            TabView {
                DisplayTab(model: model).tabItem { Text("Tela") }
                LightTab(model: model).tabItem { Text("Iluminação") }
                MacroTab(model: model).tabItem { Text("Macros") }
            }
            Text(model.status).font(.callout).frame(height: 20)
        }
        .padding()
        .frame(width: 640, height: 720)
        .onReceive(timer) { _ in if !model.busy { model.refresh() } }
    }
}

@main
struct AK820App: App {
    init() {
        // Modo terminal, usado nos testes: AK820 --clock
        if CommandLine.arguments.contains("--clock") {
            do { try Keyboard().syncClock(); print("OK: relógio acertado, teclado confirmou."); exit(0) }
            catch { print("ERRO: \(error.localizedDescription)"); exit(1) }
        }
        // AK820 --cor RRGGBB [efeito]: aplica uma cor sem arco-íris.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--cor"), args.count > i + 1, let v = Int(args[i + 1], radix: 16) {
            let mode = args.count > i + 2 ? UInt8(args[i + 2]) ?? 1 : 1
            let packet = Packets.light(mode: mode, r: UInt8(v >> 16 & 0xFF), g: UInt8(v >> 8 & 0xFF),
                                       b: UInt8(v & 0xFF), rainbow: false, brightness: 5,
                                       speed: mode == 7 ? 0 : 3, direction: 0)
            do { try Keyboard().setLight(packet); print("OK: teclado confirmou."); exit(0) }
            catch { print("ERRO: \(error.localizedDescription)"); exit(1) }
        }
        // AK820 --fundo imagem: grava o fundo do relógio e acerta a hora.
        if let i = args.firstIndex(of: "--fundo"), args.count > i + 1 {
            do {
                let image = try ScreenImage.load(URL(fileURLWithPath: args[i + 1]))
                guard let frame = image.frames.first else { throw KeyboardError(message: "Imagem inválida.") }
                let keyboard = Keyboard()
                try keyboard.uploadClockBackground(frame) { print(String(format: "%.0f%%", $0 * 100)) }
                try keyboard.syncClock()
                print("OK: fundo gravado e relógio acertado."); exit(0)
            } catch { print("ERRO: \(error.localizedDescription)"); exit(1) }
        }
        NSApplication.shared.setActivationPolicy(.regular)
    }
    var body: some Scene {
        Window("AK820 Control", id: "main") { ContentView() }.windowResizability(.contentSize)
    }
}
