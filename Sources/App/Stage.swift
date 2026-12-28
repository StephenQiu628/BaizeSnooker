import AppKit
import MetalKit

final class CourtView:MTKView {
    var arena:Arena!
    var game:Play!
    private var busy=DispatchSemaphore(value:3)
    private var lastBacking:CGFloat=0

    init(arena:Arena,game:Play,size:NSSize) {
        super.init(frame:NSRect(origin:.zero,size:size),device:arena.device)
        self.arena=arena;self.game=game
        framebufferOnly=true; colorPixelFormat = .bgra8Unorm
        autoResizeDrawable=false
        enableSetNeedsDisplay=true
        isPaused=true
        preferredFramesPerSecond=60
        clearColor=MTLClearColor(red:0.023,green:0.052,blue:0.08,alpha:1)
        adjustSize()
    }
    required init(coder:NSCoder) {fatalError("Programmatic view")}
    func adjustSize() {
        let scale=window?.backingScaleFactor ?? 2
        lastBacking=scale
        guard bounds.width>0,bounds.height>0 else {return}
        let q=min(scale,sqrt(4_400_000.0/(bounds.width*bounds.height)))
        let target=NSSize(width:(bounds.width*q).rounded(),height:(bounds.height*q).rounded())
        if drawableSize != target { drawableSize=target }
        game?.refresh()
    }
    override func layout() {
        super.layout()
        adjustSize()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if lastBacking != window?.backingScaleFactor {adjustSize()}
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let game,let arena,bounds.height>0,bounds.width>0 else {return}
        guard busy.wait(timeout:.now()) == .success else {game.dirtyScene=true;return}
        let guardrail=busy
        guard let drawable=currentDrawable else {guardrail.signal();game.dirtyScene=true;return}
        let o=game.showTable && game.settings.markedWhite ? game.cueOrientation:nil
        guard let buffer=arena.draw(drawable.texture,lens:game.lens(bounds.width/bounds.height),balls:game.currentBalls,
                                 pose:game.visibleCue,drops:game.shownDrops,orientation:o,
                                 cueBalls:game.frame?.balls,drawable:drawable,completion:{guardrail.signal()})
        else {guardrail.signal();game.dirtyScene=true;return}
        if buffer.status == .error {game.dirtyScene=true}
    }
}

final class Stage:NSView {
    let court:CourtView
    let overlay:Overlay
    let game:Play
    var timer:Timer?
    var stamp:Double=0
    init(arena:Arena,game:Play,size:NSSize) {
        self.game=game
        court=CourtView(arena:arena,game:game,size:size)
        overlay=Overlay(game:game)
        super.init(frame:NSRect(origin:.zero,size:size))
        wantsLayer=true
        layer?.backgroundColor=Ink.deep.cgColor
        court.autoresizingMask=[.width,.height]
        overlay.frame=bounds;overlay.autoresizingMask=[.width,.height]
        addSubview(court);addSubview(overlay)
    }
    required init?(coder:NSCoder) {fatalError("Programmatic view")}
    func start() {
        stamp=ProcessInfo.processInfo.systemUptime
        let t=Timer(timeInterval:1.0/60.0,repeats:true) { [weak self] _ in self?.pulse() }
        t.tolerance=0.0012
        RunLoop.main.add(t,forMode:.common)
        self.timer=t
    }
    func pulse() {
        let now=ProcessInfo.processInfo.systemUptime
        let elapsed=now-stamp
        let dt=clamp(elapsed,0.00001,0.060); stamp=now
        guard let win=window,win.isVisible,!win.isMiniaturized else {return}
        overlay.repeatKeys(dt)
        game.tick(dt,elapsed:elapsed)
        if game.dirtyScene {
            game.dirtyScene=false
            court.setNeedsDisplay(court.bounds)
        }
        if game.dirtyOverlay {
            game.dirtyOverlay=false;overlay.needsDisplay=true
        }
    }
    deinit {timer?.invalidate()}
}
