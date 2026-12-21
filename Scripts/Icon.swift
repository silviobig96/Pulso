import CoreGraphics
import ImageIO
import Foundation

// All icon sizes are drawn from the same vector geometry on the build machine.
func icon(pixels: Int, url: URL) {
    let color = CGColorSpaceCreateDeviceRGB()
    guard let g = CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,
                            bytesPerRow:0,space:color,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fatalError("No se pudo crear el icono") }
    let scale = CGFloat(pixels)/1024.0
    g.scaleBy(x:scale,y:scale)
    let bounds = CGRect(x:84,y:84,width:856,height:856)
    let tile = CGPath(roundedRect:bounds,cornerWidth:192,cornerHeight:192,transform:nil)
    g.saveGState()
    g.setShadow(offset:CGSize(width:0,height:-12),blur:24,color:CGColor(gray:0,alpha:0.29))
    g.setFillColor(CGColor(gray:0.1,alpha:1))
    g.addPath(tile); g.fillPath()
    g.restoreGState()
    g.saveGState()
    g.addPath(tile); g.clip()
    let stops = [CGColor(red:0.08,green:0.22,blue:0.29,alpha:1),
                 CGColor(red:0.015,green:0.055,blue:0.12,alpha:1)] as CFArray
    let gradient = CGGradient(colorsSpace:color,colors:stops,locations:nil)!
    g.drawLinearGradient(gradient,start:CGPoint(x:240,y:930),end:CGPoint(x:720,y:96),
                         options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    if pixels >= 64 {
        g.setLineWidth(3)
        g.setStrokeColor(CGColor(gray:1,alpha:0.065))
        for i in 1...7 {
            let v = CGFloat(112+100*i)
            g.move(to:CGPoint(x:85,y:v)); g.addLine(to:CGPoint(x:940,y:v))
            g.move(to:CGPoint(x:v,y:85)); g.addLine(to:CGPoint(x:v,y:940))
        }
        g.strokePath()
    }
    let pulse = CGMutablePath()
    pulse.move(to:CGPoint(x:194,y:495))
    for (x,y) in [(322,495),(411,738),(535,279),(640,596),(699,495),(830,495)] {
        pulse.addLine(to:CGPoint(x:CGFloat(x),y:CGFloat(y)))
    }
    g.setLineCap(.round); g.setLineJoin(.round)
    g.setLineWidth(pixels<=32 ? 74 : 58)
    let mint = CGColor(red:0.21,green:0.97,blue:0.80,alpha:1)
    g.setShadow(offset:.zero,blur:35,color:mint.copy(alpha:0.35))
    g.setStrokeColor(mint)
    g.addPath(pulse); g.strokePath()
    g.restoreGState()
    guard let image = g.makeImage(),
          let target = CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil) else {
        fatalError("No se pudo crear el PNG")
    }
    CGImageDestinationAddImage(target,image,nil)
    precondition(CGImageDestinationFinalize(target))
}
let folder = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
for points in [16,32,128,256,512] {
    let file = "icon_\(points)x\(points)"
    icon(pixels:points,url:folder.appendingPathComponent(file+".png"))
    icon(pixels:points*2,url:folder.appendingPathComponent(file+"@2x.png"))
}
