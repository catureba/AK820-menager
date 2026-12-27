// Protocolo USB do AJAZZ AK820 Pro (0C45:8009).
// Baseado na engenharia reversa (MIT) de hcristosm/ak820-linux,
// gha-projects/ak820-mac e Twyx22/ak820-center.
import Foundation
import IOKit.hid

struct KeyboardError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct MacroEvent: Codable {
    var usage: UInt8      // código HID da tecla
    var down: Bool
    var delayMs: Int      // pausa depois do evento
}

struct Macro: Codable, Identifiable {
    var id = UUID()
    var name: String
    var keyIndex: Int     // tecla física que dispara
    var mode: UInt8       // 0 uma vez, 1 N vezes, 2 liga/desliga, 3 enquanto segura
    var count: UInt8
    var events: [MacroEvent]
}

// MARK: - Montagem dos pacotes (funções puras)

enum Packets {
    static func command(_ id: UInt8, sub: UInt8 = 0, count: Int = 0) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: 64)
        p[0] = 0x04; p[1] = id; p[2] = sub
        p[8] = UInt8(count & 0xFF); p[9] = UInt8(count >> 8)
        return p
    }

    static func light(mode: UInt8, r: UInt8, g: UInt8, b: UInt8, rainbow: Bool,
                      brightness: Int, speed: Int, direction: Int) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: 64)
        p[0] = mode
        if mode != 0 { p[1] = r; p[2] = g; p[3] = b }
        p[8] = rainbow ? 1 : 0
        p[9] = UInt8(max(0, min(5, brightness)))
        p[10] = UInt8(max(0, min(5, speed)))
        p[11] = UInt8(max(0, min(3, direction)))
        p[14] = 0xAA; p[15] = 0x55
        return p
    }

    static func clock(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> [UInt8] {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
        var p = [UInt8](repeating: 0, count: 64)
        p[1] = 1; p[2] = 0x5A
        p[3] = UInt8(c.year! - 2000); p[4] = UInt8(c.month!); p[5] = UInt8(c.day!)
        p[6] = UInt8(c.hour!); p[7] = UInt8(c.minute!); p[8] = UInt8(c.second!)
        p[10] = UInt8(c.weekday! - 1)   // domingo = 0
        p[62] = 0xAA; p[63] = 0x55
        return p
    }

    /// Cabeçalho de 256 bytes + quadros RGB565 128x128, completado até múltiplo de 4096.
    static func screen(frames: [[UInt8]], delaysMs: [Int]) throws -> [UInt8] {
        guard !frames.isEmpty, frames.count <= 140, frames.count == delaysMs.count,
              frames.allSatisfy({ $0.count == 32768 })
        else { throw KeyboardError(message: "Imagem inválida (use de 1 a 140 quadros).") }
        var data = [UInt8](repeating: 0xFF, count: 256)
        data[0] = UInt8(frames.count)
        for (i, ms) in delaysMs.enumerated() { data[1 + i] = UInt8(max(1, min(255, ms / 2))) }
        frames.forEach { data += $0 }
        while data.count % 4096 != 0 { data.append(0xFF) }
        return data
    }

    static func macroBlock(_ macros: [Macro]) throws -> [UInt8] {
        guard macros.count <= 100 else { throw KeyboardError(message: "Máximo de 100 macros.") }
        var block = [UInt8](repeating: 0, count: 400)
        for (i, macro) in macros.enumerated() {
            let offset = block.count
            block[i * 4] = UInt8(offset & 0xFF); block[i * 4 + 1] = UInt8(offset >> 8)
            let count = macro.events.count * 2   // cada tecla + sua pausa
            block += [UInt8(count & 0xFF), UInt8(count >> 8), 0, 0, 0, 0, 0, 0]
            for e in macro.events {
                block += [0, 0, e.usage, e.down ? 0xB0 : 0x30]
                let ms = max(10, min(65535, e.delayMs))
                block += [UInt8(ms & 0xFF), UInt8(ms >> 8), 0, 0x50]
            }
            guard block.count <= 3584 else { break }
        }
        let used = block.count
        let size = (used / 64 + (used % 64 == 0 ? 1 : 2)) * 64
        guard used <= 3584, size <= 3584 else {
            throw KeyboardError(message: "Macros grandes demais para a memória do teclado.")
        }
        block += [UInt8](repeating: 0, count: size - used)
        block[size - 2] = 0xAA; block[size - 1] = 0x55
        return block
    }

    /// Tabela da camada principal: tudo de fábrica, menos as teclas com macro.
    static func keyTable(_ macros: [Macro]) -> [UInt8] {
        var table = [UInt8](repeating: 0, count: 576)
        for (i, m) in macros.enumerated() {
            let at = m.keyIndex * 4
            table[at] = 0x06; table[at + 1] = UInt8(i); table[at + 2] = m.mode
            table[at + 3] = max(1, m.count)
        }
        table[574] = 0xAA; table[575] = 0x55
        return table
    }
}

// MARK: - Comunicação

final class Keyboard {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

    init() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x0C45, kIOHIDProductIDKey: 0x8009] as CFDictionary)
    }

    private func device(usagePage: Int) throws -> IOHIDDevice {
        let all = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        guard let d = all.first(where: {
            (IOHIDDeviceGetProperty($0, kIOHIDPrimaryUsagePageKey as CFString) as? Int) == usagePage
        }) else { throw KeyboardError(message: "AK820 não encontrado. Ligue o teclado pelo cabo USB.") }
        let r = IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else {
            throw KeyboardError(message: String(format: "Não consegui abrir o teclado (0x%08X).", r))
        }
        return d
    }

    var isConnected: Bool {
        let all = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        return !all.isEmpty
    }

    private func pause(_ ms: Int = 35) { usleep(useconds_t(ms * 1000)) }

    private func send(_ d: IOHIDDevice, _ packet: [UInt8]) throws {
        pause()
        let r = IOHIDDeviceSetReport(d, kIOHIDReportTypeFeature, 0, packet, packet.count)
        guard r == kIOReturnSuccess else {
            throw KeyboardError(message: String(format: "Falha ao enviar ao teclado (0x%08X).", r))
        }
        pause()
    }

    /// Envia um comando e confere a confirmação (byte 3 == 1).
    private func confirmed(_ d: IOHIDDevice, _ packet: [UInt8]) throws {
        try send(d, packet)
        var reply = [UInt8](repeating: 0, count: 64)
        var length = reply.count
        let r = IOHIDDeviceGetReport(d, kIOHIDReportTypeFeature, 0, &reply, &length)
        guard r == kIOReturnSuccess, length > 3, reply[3] == 0x01 else {
            throw KeyboardError(message: String(format: "O teclado não confirmou o comando %02X.", packet[1]))
        }
    }

    private func sendBlock(_ d: IOHIDDevice, _ data: [UInt8]) throws {
        for start in stride(from: 0, to: data.count, by: 64) {
            var p = Array(data[start..<min(start + 64, data.count)])
            p += [UInt8](repeating: 0, count: 64 - p.count)
            try send(d, p)
        }
    }

    func setLight(_ packet: [UInt8]) throws {
        let d = try device(usagePage: 0xFF13)
        try confirmed(d, Packets.command(0x18))
        try confirmed(d, Packets.command(0x13, count: 1))
        try send(d, packet)
        try confirmed(d, Packets.command(0x02))
        try send(d, Packets.command(0xF0))
    }

    func syncClock() throws {
        let d = try device(usagePage: 0xFF13)
        try confirmed(d, Packets.command(0x18))
        try confirmed(d, Packets.command(0x28, count: 1))
        try send(d, Packets.clock(Date()))
        try confirmed(d, Packets.command(0x02))
    }

    func writeMacros(_ macros: [Macro]) throws {
        let block = try Packets.macroBlock(macros)
        let d = try device(usagePage: 0xFF13)
        try confirmed(d, Packets.command(0x19))
        try confirmed(d, Packets.command(0x15, count: block.count / 64))
        try sendBlock(d, block)
        try confirmed(d, Packets.command(0x02))

        try confirmed(d, Packets.command(0x18))
        try confirmed(d, Packets.command(0x11, count: 9))
        try sendBlock(d, Packets.keyTable(macros))
        try confirmed(d, Packets.command(0x02))
        try send(d, Packets.command(0xF0))
    }

    /// Imagens e slides (tela de animação).
    func uploadScreen(_ data: [UInt8], progress: @escaping (Double) -> Void) throws {
        try upload(data, command: 0x72, sub: 1, progress: progress)
    }

    /// Fundo da tela do relógio: um único quadro RGB565, sem cabeçalho.
    /// O tamanho é fixo porque a memória seguinte guarda os ícones do teclado.
    func uploadClockBackground(_ frame: [UInt8], progress: @escaping (Double) -> Void) throws {
        guard frame.count == 32768 else { throw KeyboardError(message: "O fundo do relógio precisa ter 128x128.") }
        try upload(frame, command: 0x38, sub: 0, progress: progress)
    }

    private func upload(_ data: [UInt8], command: UInt8, sub: UInt8,
                        progress: @escaping (Double) -> Void) throws {
        let config = try device(usagePage: 0xFF13)
        let bulk = try device(usagePage: 0xFF68)

        let ack = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
        ack.initialize(to: false)
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        IOHIDDeviceRegisterInputReportCallback(bulk, buffer, 4096, { context, _, _, _, _, _, _ in
            context!.assumingMemoryBound(to: Bool.self).pointee = true
        }, ack)
        let loop = CFRunLoopGetCurrent()!
        IOHIDDeviceScheduleWithRunLoop(bulk, loop, CFRunLoopMode.defaultMode.rawValue)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(bulk, loop, CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceRegisterInputReportCallback(bulk, buffer, 4096, nil, nil)
            buffer.deallocate(); ack.deallocate()
        }

        let blocks = data.count / 4096
        try confirmed(config, Packets.command(0x18))
        try confirmed(config, Packets.command(command, sub: sub, count: blocks))
        for i in 0..<blocks {
            ack.pointee = false
            let chunk = Array(data[i * 4096..<(i + 1) * 4096])
            let r = IOHIDDeviceSetReport(bulk, kIOHIDReportTypeOutput, 0, chunk, chunk.count)
            guard r == kIOReturnSuccess else {
                throw KeyboardError(message: String(format: "Falha no bloco %d da imagem (0x%08X).", i + 1, r))
            }
            let limit = Date().addingTimeInterval(1)
            while !ack.pointee && Date() < limit { CFRunLoopRunInMode(.defaultMode, 0.01, true) }
            guard ack.pointee else { throw KeyboardError(message: "O teclado parou de responder durante o envio.") }
            progress(Double(i + 1) / Double(blocks))
        }
        // Sem o comando F0 aqui: ele corrompe a imagem.
        try confirmed(config, Packets.command(0x02))
    }
}
