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
    static func timeline(_ slides: [Slide], stamp date: Date? = nil) -> [TimedFrame] {
        let frames = slides.flatMap { s -> [TimedFrame] in
            s.image.frames.indices.map { i in
                TimedFrame(data: s.image.frames[i], image: s.image.images[i],
                           ms: s.isAnimated ? s.image.delays[i] : Int(s.seconds * 1000))
            }
        }
        guard let date else { return frames }
        return frames.map { stamp($0, date) }
    }

    /// Escreve DD/MM à esquerda e hh:mm à direita, numa faixa escura no topo.
    static func stamp(_ frame: TimedFrame, _ date: Date) -> TimedFrame {
        var rgba = [UInt8](repeating: 0, count: 128 * 128 * 4)
        let image: CGImage? = rgba.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: 128, height: 128, bitsPerComponent: 8,
                                      bytesPerRow: 512, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
            ctx.draw(frame.image, in: CGRect(x: 0, y: 0, width: 128, height: 128))
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.6))
            ctx.fill(CGRect(x: 0, y: 113, width: 128, height: 15))   // origem embaixo: topo = y alto

            let format = DateFormatter()
            format.locale = Locale(identifier: "pt_BR")
            let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            func text(_ pattern: String, rightAligned: Bool) {
                format.dateFormat = pattern
                let value = NSAttributedString(string: format.string(from: date),
                                               attributes: [.font: font, .foregroundColor: NSColor.white])
                value.draw(at: NSPoint(x: rightAligned ? 124 - value.size().width : 4, y: 114))
            }
            text("dd/MM", rightAligned: false)
            text("HH:mm", rightAligned: true)
            NSGraphicsContext.restoreGraphicsState()
            return ctx.makeImage()
        }
        guard let image else { return frame }
        return TimedFrame(data: ScreenImage.rgb565(rgba), image: image, ms: frame.ms)
    }

    /// O teclado aceita no máximo 500 ms por quadro: pausas longas viram quadros repetidos.
    static func deviceFrames(_ slides: [Slide], stamp date: Date? = nil) -> (frames: [[UInt8]], delays: [Int]) {
        var frames: [[UInt8]] = [], delays: [Int] = []
        for f in timeline(slides, stamp: date) {
            let parts = max(1, Int((Double(f.ms) / 500).rounded(.up)))
            for _ in 0..<parts { frames.append(f.data); delays.append(f.ms / parts) }
        }
        return (frames, delays)
    }

    static func writeGIF(_ slides: [Slide], to url: URL, stamp date: Date? = nil) throws {
        let frames = timeline(slides, stamp: date)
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
    @AppStorage("showDateTime") private var showDateTime = false

    private var stampDate: Date? { showDateTime ? Date() : nil }

    var body: some View {
        let timeline = Slideshow.timeline(model.slides, stamp: stampDate)
        let device = Slideshow.deviceFrames(model.slides)
        let tooBig = device.frames.count > 140
        let cut = model.slides.contains { $0.image.truncated }

        VStack(spacing: 10) {
            SlidePreview(frames: timeline)
            Toggle("Mostrar data e hora no topo", isOn: $showDateTime)
            if showDateTime {
                Text("Ficam fixas no momento do envio. Para atualizar, envie de novo.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(String(format: "%d de 140 quadros · %.1f s por volta", device.frames.count,
                        Double(timeline.reduce(0) { $0 + $1.ms }) / 1000))
                .font(.caption).foregroundStyle(tooBig ? .red : .secondary)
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
        .confirmationDialog("Substituir a imagem atual da tela?", isPresented: $confirming) {
            Button("Substituir") {
                // Carimba de novo agora, para a hora ser a do envio.
                let device = Slideshow.deviceFrames(model.slides, stamp: stampDate)
                model.run("Imagem enviada.", { keyboard in
                    let data = try Packets.screen(frames: device.frames, delaysMs: device.delays)
                    try keyboard.uploadScreen(data) { p in DispatchQueue.main.async { model.progress = p } }
                })
            }
        } message: { Text("A imagem que está no teclado não pode ser recuperada depois.") }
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
        do { try Slideshow.writeGIF(model.slides, to: url, stamp: stampDate); model.status = "GIF salvo." }
        catch { model.status = error.localizedDescription }
    }
}
