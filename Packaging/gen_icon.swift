#!/usr/bin/env swift
// Gera icon_1024.png — identidade Argo: waveform em ouro #D4AF37 (metálico/lapidado)
// sobre fundo carvão. "Transformamos imagens brutas em obras de arte lapidadas."
import AppKit

let size = 1024
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
guard let ctx = NSGraphicsContext.current?.cgContext else { exit(1) }

let radius: CGFloat = CGFloat(size) * 0.2237   // squircle macOS
let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: size, height: size),
                      xRadius: radius, yRadius: radius)
bg.addClip()

// Fundo carvão com gradiente diagonal
let bgColors = [NSColor(calibratedRed: 0.16, green: 0.16, blue: 0.17, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.06, alpha: 1).cgColor] as CFArray
let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors,
                        locations: [0, 1])!
ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: size),
                       end: CGPoint(x: size, y: 0), options: [])

// Barras de waveform em ouro Argo com gradiente metálico vertical
let goldLight = NSColor(calibratedRed: 0.94, green: 0.82, blue: 0.42, alpha: 1).cgColor // #F0D16B
let goldBase  = NSColor(calibratedRed: 0.83, green: 0.686, blue: 0.216, alpha: 1).cgColor // #D4AF37
let goldDark  = NSColor(calibratedRed: 0.62, green: 0.49, blue: 0.13, alpha: 1).cgColor  // #9E7D21
let goldGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [goldLight, goldBase, goldDark] as CFArray,
                          locations: [0, 0.5, 1])!

let bars: [CGFloat] = [0.30, 0.55, 0.85, 0.45, 0.95, 0.40, 0.70, 0.50, 0.25]
let n = bars.count
let barW = CGFloat(size) * 0.052
let gap = CGFloat(size) * 0.030
let totalW = CGFloat(n) * barW + CGFloat(n - 1) * gap
var x = (CGFloat(size) - totalW) / 2
let midY = CGFloat(size) / 2

for h in bars {
    let barH = CGFloat(size) * 0.60 * h
    let r = NSBezierPath(roundedRect: NSRect(x: x, y: midY - barH/2, width: barW, height: barH),
                         xRadius: barW/2, yRadius: barW/2)
    ctx.saveGState()
    r.addClip()
    ctx.drawLinearGradient(goldGrad,
                           start: CGPoint(x: x, y: midY + barH/2),
                           end: CGPoint(x: x, y: midY - barH/2),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
    x += barW + gap
}

// Borda interna sutil em ouro (acabamento "lapidado")
let strokeInset: CGFloat = CGFloat(size) * 0.012
let border = NSBezierPath(roundedRect: NSRect(x: strokeInset, y: strokeInset,
                                              width: CGFloat(size) - 2*strokeInset,
                                              height: CGFloat(size) - 2*strokeInset),
                          xRadius: radius - strokeInset, yRadius: radius - strokeInset)
border.lineWidth = CGFloat(size) * 0.006
NSColor(calibratedRed: 0.83, green: 0.686, blue: 0.216, alpha: 0.55).setStroke()
border.stroke()

img.unlockFocus()

guard let tiff = img.tiffRepresentation,
      let bmp = NSBitmapImageRep(data: tiff),
      let png = bmp.representation(using: .png, properties: [:]) else { exit(1) }

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try! png.write(to: URL(fileURLWithPath: out))
print("Ícone Argo gerado: \(out)")
