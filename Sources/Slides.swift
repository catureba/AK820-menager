import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// Um item da apresentação: imagem parada ou GIF.
struct Slide: Identifiable {
    let id = UUID()
    let url: URL
    var image: ScreenImage
    var seconds = 2.0      // só para imagem parada
    var whole = false      // imagem inteira (com bordas) em vez de cortar

    var isAnimated: Bool { image.frames.count > 1 }
}

struct TimedFrame {
    let data: [UInt8]      // RGB565 para o teclado
    let image: CGImage
    let ms: Int
}

enum Slideshow {
    /// Quadros com a duração real de cada um (prévia e arquivo GIF).
    static func timeline(_ slides: [Slide]) -> [TimedFrame] {
        slides.flatMap { s -> [TimedFrame] in
            s.image.frames.indices.map { i in
                TimedFrame(data: s.image.frames[i], image: s.image.images[i],
                           ms: s.isAnimated ? s.image.delays[i] : Int(s.seconds * 1000))
            }
        }
    }

    /// O teclado aceita no máximo 500 ms por quadro: pausas longas viram quadros repetidos.
    static func deviceFrames(_ slides: [Slide]) -> (frames: [[UInt8]], delays: [Int]) {
        var frames: [[UInt8]] = [], delays: [Int] = []
        for f in timeline(slides) {
            let parts = max(1, Int((Double(f.ms) / 500).rounded(.up)))
            for _ in 0..<parts { frames.append(f.data); delays.append(f.ms / parts) }
        }
        return (frames, delays)
    }

    static func writeGIF(_ slides: [Slide], to url: URL) throws {
        let frames = timeline(slides)
        guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString,
                                                       frames.count, nil)
        else { throw KeyboardError(message: "Não consegui criar o GIF.") }
        CGImageDestinationSetProperties(out, [kCGImagePropertyGIFDictionary:
                                                [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for f in frames {
            CGImageDestinationAddImage(out, f.image, [kCGImagePropertyGIFDictionary:
                [kCGImagePropertyGIFDelayTime: Double(f.ms) / 1000]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(out) else { throw KeyboardError(message: "Não consegui salvar o GIF.") }
    }
}

struct SlidePreview: View {
    let frames: [TimedFrame]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.03)) { context in
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(.black)
                if let image = current(context.date) {
                    Image(decorative: image, scale: 1).interpolation(.none).resizable()
                } else {
                    Text("128 × 128").foregroundStyle(.gray)
                }
            }
        }
        .frame(width: 192, height: 192)
    }

    private func current(_ date: Date) -> CGImage? {
        let total = frames.reduce(0) { $0 + $1.ms }
        guard total > 0 else { return nil }
        var t = Int(date.timeIntervalSinceReferenceDate * 1000) % total
        for f in frames {
            if t < f.ms { return f.image }
            t -= f.ms
        }
        return frames.last?.image
    }
}

struct DisplayTab: View {
    @ObservedObject var model: Model
    @State private var picking = false
    @State private var confirming = false
    @AppStorage("menuBackground") private var menuBackground = false

    var body: some View {
        let timeline = Slideshow.timeline(model.slides)
        let device = Slideshow.deviceFrames(model.slides)
        let tooBig = !menuBackground && device.frames.count > 140
        let cut = model.slides.contains { $0.image.truncated }

        VStack(spacing: 10) {
            SlidePreview(frames: menuBackground ? Array(timeline.prefix(1)) : timeline)
            Toggle("Adicionar na tela do menu (relógio)", isOn: $menuBackground)
            if menuBackground {
                Text("Envia o primeiro quadro como fundo. O teclado desenha a data e a hora por cima.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(String(format: "%d de 140 quadros · %.1f s por volta", device.frames.count,
                        Double(timeline.reduce(0) { $0 + $1.ms }) / 1000))
                .font(.caption).foregroundStyle(tooBig ? .red : .secondary)
                .opacity(menuBackground ? 0 : 1)
            if tooBig { Text("Passou do limite: reduza durações ou remova slides.").font(.caption).foregroundStyle(.red) }
            if cut { Text("Um GIF tinha mais de 140 quadros e foi cortado.").font(.caption).foregroundStyle(.orange) }

            List {
                ForEach($model.slides) { $slide in row($slide) }
                    .onMove { model.slides.move(fromOffsets: $0, toOffset: $1) }
                if model.slides.isEmpty {
                    Text("Adicione imagens ou GIFs. Arraste para mudar a ordem.").foregroundStyle(.secondary)
                }
            }

            HStack {
                Button("Adicionar imagens…") { picking = true }
                Button("Salvar GIF…") { saveGIF() }.disabled(model.slides.isEmpty)
                Button("Enviar para a tela") { confirming = true }
                    .disabled(model.slides.isEmpty || tooBig || model.busy)
            }
            if model.busy { ProgressView(value: model.progress).frame(width: 240) }
            Button("Acertar o relógio do teclado") {
                model.run("Relógio acertado.", { try $0.syncClock() })
            }.disabled(model.busy)
        }
        .padding(.top, 8)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            for url in urls { model.addSlide(url) }
        }
        .confirmationDialog(menuBackground ? "Trocar o fundo da tela do menu?" : "Substituir a imagem atual da tela?",
                            isPresented: $confirming) {
            Button(menuBackground ? "Trocar" : "Substituir") { send(device) }
        } message: {
            Text(menuBackground
                 ? "Usa o primeiro quadro da lista. O fundo atual não pode ser recuperado. Testado apenas no AK820 Pro."
                 : "A imagem que está no teclado não pode ser recuperada depois.")
        }
    }

    private func send(_ device: (frames: [[UInt8]], delays: [Int])) {
        let toMenu = menuBackground
        guard let first = device.frames.first else { return }
        model.run(toMenu ? "Imagem adicionada à tela do menu." : "Imagem enviada.", { keyboard in
            let progress = { (p: Double) in DispatchQueue.main.async { model.progress = p } }
            if toMenu {
                try keyboard.uploadClockBackground(first, progress: progress)
                try keyboard.syncClock()
            } else {
                let data = try Packets.screen(frames: device.frames, delaysMs: device.delays)
                try keyboard.uploadScreen(data, progress: progress)
            }
        })
    }

    private func row(_ slide: Binding<Slide>) -> some View {
        let s = slide.wrappedValue
        let index = model.slides.firstIndex { $0.id == s.id } ?? 0
        return HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            if let first = s.image.images.first {
                Image(decorative: first, scale: 1).resizable().frame(width: 36, height: 36).cornerRadius(4)
            }
            Text(s.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
            Spacer()
            if s.isAnimated {
                Text("GIF · \(s.image.frames.count) q.").font(.caption).foregroundStyle(.secondary)
            } else {
                Stepper(String(format: "%.1f s", s.seconds), value: slide.seconds, in: 0.5...30, step: 0.5)
                    .fixedSize()
            }
            Toggle("Inteira", isOn: Binding(get: { s.whole }, set: { model.setWhole(s.id, $0) }))
            Button { model.move(index, by: -1) } label: { Image(systemName: "chevron.up") }.disabled(index == 0)
            Button { model.move(index, by: 1) } label: { Image(systemName: "chevron.down") }
                .disabled(index == model.slides.count - 1)
            Button { model.slides.removeAll { $0.id == s.id } } label: { Image(systemName: "trash") }
        }
        .buttonStyle(.borderless)
    }

    private func saveGIF() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.gif]
        panel.nameFieldStringValue = "slides-ak820.gif"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Slideshow.writeGIF(model.slides, to: url); model.status = "GIF salvo." }
        catch { model.status = error.localizedDescription }
    }
}
