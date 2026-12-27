// Desenha a logo sobre um quadrado branco arredondado, no padrão de ícones do macOS.
import AppKit

let args = CommandLine.arguments
let logo = NSImage(contentsOfFile: args[1])!
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSColor.white.setFill()
NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
// O desenho ocupa só o miolo do arquivo, por isso é ampliado além do quadrado.
logo.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
