import AppKit
let dest = URL(fileURLWithPath:CommandLine.arguments[1])
for points in [16,32,128,256,512] {
    for scale in 1...2 {
        let size = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let ctx = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
        let cg = ctx.cgContext
        func rgb(_ hex:Int,_ a:CGFloat=1)->NSColor {
            NSColor(srgbRed:CGFloat((hex >> 16)&255)/255,green:CGFloat((hex >> 8)&255)/255,blue:CGFloat(hex&255)/255,alpha:a)
        }
        // One shared laptop, drawn in a top-left artwork coordinate system.
        let outline=0x604129, fine=size >= 64
        let inkWidth:CGFloat = fine ? 21:28
        func p(_ x:CGFloat,_ y:CGFloat) -> NSPoint { NSPoint(x:x,y:1024-y) }
        func stroke(_ s:NSBezierPath,_ color:Int,_ w:CGFloat) {
            s.lineCapStyle = .round;s.lineJoinStyle = .round;s.lineWidth=w
            rgb(color).setStroke();s.stroke()
        }
        func paint(_ s:NSBezierPath,_ c:Int,_ w:CGFloat = 0) {
            rgb(c).setFill();s.fill()
            if w>0 { stroke(s,outline,w) }
        }
        func oval(_ x:CGFloat,_ y:CGFloat,_ u:CGFloat,_ v:CGFloat,_ c:Int) {
            paint(NSBezierPath(ovalIn:.init(x:x-u,y:1024-y-v,width:u*2,height:v*2)),c)
        }
        func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->NSBezierPath {
            NSBezierPath(roundedRect:.init(x:x,y:1024-y-h,width:w,height:h),xRadius:r,yRadius:r)
        }
        func path(_ x:CGFloat,_ y:CGFloat)->NSBezierPath {
            let s=NSBezierPath();s.move(to:p(x,y));return s
        }
        func curve(_ s:NSBezierPath,_ a:CGFloat,_ b:CGFloat,_ c:CGFloat,_ d:CGFloat,_ x:CGFloat,_ y:CGFloat) {
            s.curve(to:p(x,y),controlPoint1:p(a,b),controlPoint2:p(c,d))
        }
        func line(_ x:CGFloat,_ y:CGFloat,_ u:CGFloat,_ v:CGFloat,_ c:Int,_ w:CGFloat) {
            let s=path(x,y);s.line(to:p(u,v));stroke(s,c,w)
        }
        func star(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) {
            let s=path(x,y-r)
            curve(s,x+r*0.15,y-r*0.23,x+r*0.25,y-r*0.14,x+r*0.88,y)
            curve(s,x+r*0.25,y+r*0.14,x+r*0.15,y+r*0.23,x,y+r)
            curve(s,x-r*0.15,y+r*0.23,x-r*0.25,y+r*0.14,x-r*0.88,y)
            curve(s,x-r*0.25,y-r*0.14,x-r*0.15,y-r*0.23,x,y-r)
            paint(s,0xffffed)
        }
        let base = rect(3,3,1018,1018,220)
        NSGradient(colors:[rgb(0xe0faea),rgb(0xb8efda),rgb(0x8cdeca)])!.draw(in:base,angle:-81)
        cg.saveGState();base.addClip();stroke(base,0x81cdb7,13)
        if fine {
            rgb(0xffffff,0.52).setStroke();let edge=rect(14,14,996,996,208);edge.lineWidth=5;edge.stroke()
            star(293,125,51);star(939,230,34);star(73,688,33)
            oval(214,98,12,12,0xfffef2);oval(91,284,11,11,0xfffef2)
        }
        let orange=0xffb357, stripe=0xdf762d, white=0xfffdf4, peach=0xffb2a0
        oval(514,924,371,54,0x7ecdb9)
        paint(rect(109,498,436,331,147),orange,inkWidth)
        paint(rect(491,501,425,322,151),white,inkWidth)
        oval(331,667,116,82,0xfff1d9)
        line(150,652,186,669,stripe,23)
        line(154,698,185,705,stripe,20)
        // Ginger tabby with a tilted grin and three forehead markings.
        let cat = path(109,331)
        curve(cat,100,252,113,162,151,158)
        curve(cat,181,153,227,204,255,234)
        curve(cat,294,224,318,225,351,231)
        curve(cat,391,181,423,151,450,161)
        curve(cat,482,174,498,257,495,333)
        curve(cat,534,384,553,471,516,534)
        curve(cat,477,605,390,626,290,622)
        curve(cat,172,622,80,581,65,486)
        curve(cat,57,424,74,370,109,331);cat.close()
        paint(cat,orange)
        cg.saveGState();cat.addClip()
        let cheeks=path(127,601)
        curve(cheeks,148,511,246,534,272,464)
        curve(cheeks,291,422,328,428,344,462)
        curve(cheeks,379,525,471,496,488,581)
        cheeks.line(to:p(461,656));cheeks.line(to:p(121,650));cheeks.close()
        paint(cheeks,0xfff2d5)
        for i in [-1,0,1] {
            let x=298+CGFloat(i)*58
            let mark=path(x-22,218)
            curve(mark,x-13,CGFloat(i==0 ? 345:319),x+12,CGFloat(i==0 ? 345:319),x+23,217)
            paint(mark,stripe)
        }
        line(59,412,118,432,stripe,22);line(61,466,106,473,stripe,21)
        line(514,395,473,413,stripe,22);line(532,452,489,462,stripe,20)
        cg.restoreGState()
        stroke(cat,outline,inkWidth)
        let ear=path(151,301);curve(ear,144,258,151,215,161,212);curve(ear,170,208,195,244,206,259);curve(ear,187,267,167,285,151,301)
        paint(ear,peach)
        let ear2=path(400,258);curve(ear2,411,236,429,211,438,215);curve(ear2,449,221,452,271,452,303);curve(ear2,438,284,418,269,400,258)
        paint(ear2,peach)
        func eye(_ x:CGFloat,_ y:CGFloat) {
            oval(x,y,29,39,0x503425)
            oval(x-8,y-14,9,10,0xfffefa)
            if fine { oval(x+8,y+14,4,4,0xffddaa) }
        }
        func blush(_ x:CGFloat,_ y:CGFloat) {
            oval(x,y,39,25,0xff9c96)
            if fine { line(x-13,y+6,x-7,y-7,0xf07879,6);line(x+6,y+7,x+12,y-6,0xf07879,6) }
        }
        eye(220,421);eye(401,415)
        blush(164,497);blush(457,487)
        let grin = path(267,490)
        curve(grin,278,513,302,510,312,482)
        curve(grin,319,506,348,509,359,488)
        stroke(grin,outline,fine ? 14:20)
        let nose=path(294,462);curve(nose,282,447,340,445,330,461);curve(nose,316,482,308,482,294,462);paint(nose,outline)
        if fine {
            line(37,460,112,470,outline,11);line(43,527,114,512,outline,11)
            line(484,450,536,437,outline,10);line(493,499,537,505,outline,10)
        }
        // Bunny ears and face share a single outer contour.
        let bunny=path(561,317)
        curve(bunny,512,219,501,94,555,78)
        curve(bunny,618,60,658,191,673,268)
        curve(bunny,703,261,740,263,758,268)
        curve(bunny,781,171,839,66,889,95)
        curve(bunny,931,120,900,239,864,320)
        curve(bunny,924,360,961,423,956,488)
        curve(bunny,948,582,858,625,722,625)
        curve(bunny,596,627,496,586,489,492)
        curve(bunny,480,417,509,355,561,317);bunny.close()
        paint(bunny,white,inkWidth)
        let pink1=path(592,293);curve(pink1,565,244,542,129,563,122);curve(pink1,586,112,627,245,631,280);curve(pink1,617,282,599,290,592,293)
        let pink2=path(795,280);curve(pink2,807,216,855,126,871,139);curve(pink2,887,153,848,259,831,297);curve(pink2,820,289,804,283,795,280)
        paint(pink1,0xffb6af);paint(pink2,0xffb6af)
        eye(625,437);eye(804,444)
        blush(571,511);blush(861,519)
        let muzzle=path(682,491);curve(muzzle,697,512,724,515,740,495);stroke(muzzle,outline,15)
        oval(711,477,14,10,0x945444)
        // The keyboard is visible above the back of the one shared display.
        let deck=path(219,645)
        deck.line(to:p(805,645))
        curve(deck,844,645,859,653,880,702)
        deck.line(to:p(913,831));deck.line(to:p(111,831));deck.line(to:p(144,702))
        curve(deck,164,653,180,645,219,645);deck.close()
        paint(deck,0xbdf0ed,inkWidth)
        let count=fine ? 10:7
        for row in 0..<(fine ? 3:2) {
            let step:CGFloat=fine ? 42:58
            let y=668+CGFloat(row)*step
            let width=(656+CGFloat(row)*32)/CGFloat(count)
            for i in 0..<count {
                let x=512+(CGFloat(i)-CGFloat(count)/2)*width+5
                paint(rect(x,y,width-10,step-11,7),0xf6ffff)
                stroke(rect(x,y,width-10,step-11,7),0x457482,fine ? 7:10)
            }
        }
        func paw(_ x:CGFloat,_ y:CGFloat,_ c:Int,_ dir:CGFloat) {
            cg.saveGState();cg.translateBy(x:x,y:1024-y);cg.rotate(by:dir*0.17)
            let shape=NSBezierPath(roundedRect:.init(x:-57,y:-65,width:114,height:127),xRadius:54,yRadius:54)
            paint(shape,c,fine ? 17:23)
            if fine {
                for t:CGFloat in [-18,18] {
                    let toe=NSBezierPath();toe.move(to:.init(x:t,y:-57));toe.line(to:.init(x:t,y:-38));stroke(toe,outline,8)
                }
            }
            cg.restoreGState()
        }
        paw(207,662,0xffc476,1);paw(392,644,0xffc476,-1)
        paw(627,647,white,1);paw(811,669,white,-1)
        let lid=path(129,779)
        lid.line(to:p(895,779))
        curve(lid,932,779,944,793,935,828)
        lid.line(to:p(907,910))
        curve(lid,898,941,887,949,846,949)
        lid.line(to:p(178,949))
        curve(lid,137,949,126,941,117,910)
        lid.line(to:p(89,828))
        curve(lid,80,793,92,779,129,779);lid.close()
        NSGradient(starting:rgb(0xc5f7f5),ending:rgb(0x71cbd5))!.draw(in:lid,angle:-83)
        stroke(lid,outline,inkWidth)
        if fine { line(139,804,881,804,0xeffffa,10) }
        let pad=path(476,887)
        curve(pad,476,870,497,853,512,853)
        curve(pad,527,853,548,870,548,887)
        curve(pad,548,912,519,897,512,897)
        curve(pad,505,897,476,912,476,887)
        paint(pad,0xf8ffff)
        oval(474,853,11,13,0xf8ffff);oval(512,831,12,14,0xf8ffff);oval(550,853,11,13,0xf8ffff)
        cg.restoreGState()
        ctx.flushGraphics()
        let filename = "icon_\(points)x\(points)" + (scale == 1 ? "" : "@2x") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to:dest.appendingPathComponent(filename))
    }
}
func chunk(_ type: String,_ payload: Data) -> Data {
    var result = Data(type.utf8)
    var length = UInt32(payload.count + 8).bigEndian
    withUnsafeBytes(of:&length) { result.append(contentsOf:$0) }
    result.append(payload)
    return result
}
var entries = Data()
for (size,types) in [(16,["icp4","ic11"]),(32,["icp5","ic12"]),(128,["ic07","ic13"]),(256,["ic08","ic14"]),(512,["ic09","ic10"])] {
    for (idx,code) in types.enumerated() {
        let file = "icon_\(size)x\(size)" + (idx == 0 ? "" : "@2x") + ".png"
        entries.append(chunk(code,try Data(contentsOf:dest.appendingPathComponent(file))))
    }
}
try chunk("icns",entries).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
