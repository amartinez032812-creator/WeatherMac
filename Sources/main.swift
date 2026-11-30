import AppKit
import CoreGraphics

struct Flake { var x: CGFloat; var y: CGFloat; var speed: CGFloat; var size: CGFloat; var phase: CGFloat }
struct Ledge { var id: Int; var rect: CGRect; var snow: [CGFloat] }
final class Scene: NSView {
    var flakes: [Flake] = []; var ledges: [Ledge] = []; var lights = true; var snow = true; var intensity = 1; var clock: CGFloat = 0; var gust: CGFloat = 0
    override var isOpaque: Bool { false }
    func step() {
        clock += 0.033; gust *= 0.97
        let target = snow ? [90, 240, 550][intensity] : 0
        while flakes.count < target { flakes.append(Flake(x: .random(in: 0...max(1,bounds.width)), y: .random(in: 0...max(1,bounds.height)), speed: .random(in: 0.7...3.2), size: .random(in: 1...4), phase: .random(in: 0...6.28))) }
        if flakes.count > target { flakes.removeLast(flakes.count-target) }
        for i in flakes.indices {
            let old = flakes[i].y
            flakes[i].x += sin(clock * 1.4 + flakes[i].phase) * 0.7 + gust
            flakes[i].y -= flakes[i].speed
            for j in ledges.indices {
                let r = ledges[j].rect
                if old >= r.maxY && flakes[i].y < r.maxY && flakes[i].x >= r.minX && flakes[i].x < r.maxX {
                    let k = min(ledges[j].snow.count-1, max(0, Int((flakes[i].x-r.minX)/max(1,r.width)*CGFloat(ledges[j].snow.count))))
                    ledges[j].snow[k] = min(12, ledges[j].snow[k]+0.7)
                    flakes[i].y = bounds.height + 5; break
                }
            }
            if flakes[i].y < 0 { flakes[i].y = bounds.height + 5; flakes[i].x = .random(in: 0...max(1,bounds.width)) }
            if flakes[i].x < 0 { flakes[i].x = bounds.width }; if flakes[i].x > bounds.width { flakes[i].x = 0 }
        }
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill(); dirtyRect.fill(using: .copy)
        for f in flakes { NSColor.white.withAlphaComponent(0.8).setFill(); NSBezierPath(ovalIn: CGRect(x:f.x,y:f.y,width:f.size,height:f.size)).fill() }
        let colors: [NSColor] = [.systemRed,.systemYellow,.systemGreen,.systemBlue,.systemPink]
        for l in ledges {
            let r = l.rect; guard r.width > 1 else { continue }
            let p = NSBezierPath(); p.move(to: CGPoint(x:r.minX,y:r.maxY)); let dx = r.width / CGFloat(max(1,l.snow.count-1))
            for (i,h) in l.snow.enumerated() { p.line(to: CGPoint(x:r.minX+CGFloat(i)*dx,y:r.maxY+h)) }
            p.line(to: CGPoint(x:r.maxX,y:r.maxY)); p.close(); NSColor(calibratedRed:0.88,green:0.95,blue:1,alpha:0.97).setFill(); p.fill()
            if lights && l.id != -1 {
                let wire = NSBezierPath(); wire.move(to: CGPoint(x:r.minX+80,y:r.maxY+2)); wire.line(to: CGPoint(x:r.maxX-8,y:r.maxY+2)); NSColor.darkGray.withAlphaComponent(0.6).setStroke(); if r.width > 90 { wire.stroke() }
                var x = r.minX+84; var i = 0
                while x < r.maxX-8 { let c = colors[i % colors.count]; let a = 0.75 + 0.25*sin(clock*1.5+CGFloat(i)); c.withAlphaComponent(0.14*a).setFill(); NSBezierPath(ovalIn:CGRect(x:x-7,y:r.maxY-5,width:14,height:14)).fill(); c.withAlphaComponent(a).setFill(); NSBezierPath(ovalIn:CGRect(x:x-2.5,y:r.maxY-1,width:5,height:7)).fill(); x += 19; i += 1 }
            }
        }
    }
}
final class Controller: NSObject, NSApplicationDelegate {
    var overlays: [NSWindow] = []; var scenes: [Scene] = []; var item: NSStatusItem!; var timer: Timer?; var ticks = 0
    let prefs = UserDefaults.standard
    var enabled = true; var lights = true; var tracking = false; var intensity = 1; var paused = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        prefs.register(defaults:["enabled":true,"lights":true,"tracking":false,"intensity":1]); enabled=prefs.bool(forKey:"enabled"); lights=prefs.bool(forKey:"lights"); tracking=prefs.bool(forKey:"tracking"); intensity=min(2,max(0,prefs.integer(forKey:"intensity")))
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength); item.button?.title = "❄ WeatherMac"; menu(); rebuild()
        NotificationCenter.default.addObserver(self, selector:#selector(displayChanged), name:NSApplication.didChangeScreenParametersNotification, object:nil)
        timer = Timer.scheduledTimer(withTimeInterval:1.0/30.0,repeats:true) { [weak self] _ in self?.frame() }
    }
    @objc func displayChanged() { rebuild() }
    func rebuild() {
        overlays.forEach{$0.close()}; overlays=[]; scenes=[]
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false,screen:screen)
            w.isOpaque=false; w.backgroundColor = .clear; w.hasShadow=false; w.ignoresMouseEvents=true; w.level = .floating; w.collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle]; w.isReleasedWhenClosed=false
            let s=Scene(frame:CGRect(origin:.zero,size:screen.frame.size)); w.contentView=s; overlays.append(w); scenes.append(s); if enabled { w.orderFrontRegardless() }
        }; updateLedges()
    }
    func updateLedges() {
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        let list = tracking ? (CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []) : []
        for (w,s) in zip(overlays,scenes) {
            var next:[Ledge]=[]
            func add(_ id:Int,_ rect:CGRect) { let n=max(2,Int(rect.width/12)); let old=s.ledges.first{$0.id==id}; let h=(old?.snow.count==n ? old?.snow : nil) ?? Array(repeating:0,count:n); next.append(Ledge(id:id,rect:rect,snow:h)) }
            if let screen=w.screen { let v=screen.visibleFrame.offsetBy(dx:-w.frame.minX,dy:-w.frame.minY); add(-1,CGRect(x:v.minX,y:v.minY,width:v.width,height:0)) }
            for info in list {
                guard let layer=info[kCGWindowLayer as String] as? Int, layer==0, let pid=info[kCGWindowOwnerPID as String] as? Int, pid != Int(ProcessInfo.processInfo.processIdentifier), let id=info[kCGWindowNumber as String] as? Int, let b=info[kCGWindowBounds as String] as? [String:CGFloat], let x=b["X"],let y=b["Y"],let width=b["Width"],let height=b["Height"],width>100,height>80 else {continue}
                let r=CGRect(x:x-w.frame.minX,y:primaryTop-y-height-w.frame.minY,width:width,height:height)
                if r.maxY>0 && r.maxY<s.bounds.height && r.minX<s.bounds.width && r.maxX>0 { add(id,r) }
            }; s.ledges=next
        }
    }
    func frame() { guard enabled && !paused else{return}; ticks += 1; if ticks%10==0 {updateLedges()}; for s in scenes {s.snow=enabled;s.lights=lights;s.intensity=intensity;s.step()} }
    func menu() {
        let m=NSMenu(); func add(_ title:String,_ action:Selector,_ checked:Bool=false) { let i=NSMenuItem(title:title,action:action,keyEquivalent:""); i.target=self;i.state=checked ? .on : .off;m.addItem(i) }
        add("Enable WeatherMac",#selector(toggle),enabled); add("Pause",#selector(pause),paused); m.addItem(.separator()); add("Light snow",#selector(light),intensity==0);add("Cozy snow",#selector(cozy),intensity==1);add("Blizzard",#selector(blizzard),intensity==2);add("Christmas lights",#selector(toggleLights),lights);add("Window geometry effects (optional)",#selector(toggleTracking),tracking);add("Globe",#selector(globe));add("Brush off",#selector(brush));m.addItem(.separator());add("Quit WeatherMac",#selector(quit));item.menu=m
    }
    func save(){prefs.set(enabled,forKey:"enabled");prefs.set(lights,forKey:"lights");prefs.set(tracking,forKey:"tracking");prefs.set(intensity,forKey:"intensity");menu()}
    @objc func toggle(){enabled.toggle();for w in overlays {if enabled {w.orderFrontRegardless()}else{w.orderOut(nil)}};save()}
    @objc func pause(){paused.toggle();menu()}
    @objc func light(){intensity=0;save()}; @objc func cozy(){intensity=1;save()}; @objc func blizzard(){intensity=2;save()}
    @objc func toggleLights(){lights.toggle();save()}; @objc func toggleTracking(){tracking.toggle();updateLedges();save()}
    @objc func globe(){scenes.forEach{$0.gust=8}}
    @objc func brush(){for s in scenes {for i in s.ledges.indices {s.ledges[i].snow = Array(repeating:0,count:s.ledges[i].snow.count)};s.needsDisplay=true}}
    @objc func quit(){NSApp.terminate(nil)}
}
let app=NSApplication.shared
let controller=Controller();app.delegate=controller;app.run()
