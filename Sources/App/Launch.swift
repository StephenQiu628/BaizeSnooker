import Cocoa
import MetalKit

#if !UI_TEST
@main
final class Application:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var window:NSWindow?
    var stage:Stage?
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--training-board" {
            do {try TrainingBoard.run()} catch {
                fputs("Baize · \(error.localizedDescription)\n",stderr)
                exit(1)
            }
            return
        }
        let app=NSApplication.shared
        let delegate=Application()
        app.delegate=delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) {app.run()}
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        do {
            guard let device=MTLCreateSystemDefaultDevice(),let resources=Bundle.main.resourceURL else {
                throw GameError("此 Mac 无法使用 Metal，无法打开 3D 球场。")
            }
            let app=NSApp!
            app.appearance=NSAppearance(named:.darkAqua)
            buildMenu()
            let test=CommandLine.arguments.contains("--playtest")
            let folder:URL
            if test {
                folder=URL(fileURLWithPath:"/private/tmp/baize-window-\(getuid())",isDirectory:true)
            } else {
                folder=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
                    .appendingPathComponent("BaizeSnooker",isDirectory:true)
            }
            let game=Play(journal:Journal(directory:folder),root:resources)
            let arena=try Arena(root:resources,device:device)
            let screen=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1440,height:900)
            let initialWidth=min(1440.0,screen.width*0.94,screen.height*1.60*0.96)
            let size=NSSize(width:floor(initialWidth),height:floor(initialWidth/1.60))
            let win=NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            win.title = test ? "巅峰斯诺克 · 试玩":"巅峰斯诺克"
            win.titlebarAppearsTransparent=true
            win.titleVisibility = .hidden
            win.isReleasedWhenClosed=false;win.backgroundColor=Ink.deep
            win.isRestorable=false
            win.tabbingMode = .disallowed
            win.collectionBehavior=[.moveToActiveSpace,.fullScreenPrimary]
            win.contentMinSize=NSSize(width:min(1000,size.width),height:min(625,size.height))
            let stage=Stage(arena:arena,game:game,size:size)
            win.contentView=stage;win.delegate=self
            self.stage=stage;window=win
            win.setFrameOrigin(pt(screen.midX-size.width/2,screen.midY-size.height/2))
            win.makeKeyAndOrderFront(nil);win.makeFirstResponder(stage.overlay)
            app.activate(ignoringOtherApps:true)
            stage.start()
        } catch {
            let alert=NSAlert();alert.messageText="暂时无法打开巅峰斯诺克";alert.informativeText=error.localizedDescription
            alert.addButton(withTitle:"退出");alert.runModal();NSApp.terminate(nil)
        }
    }
    func buildMenu() {
        let bar=NSMenu()
        func submenu(_ title:String)->NSMenu {
            let top=NSMenuItem()
            bar.addItem(top)
            let sub=NSMenu(title:title);top.submenu=sub
            return sub
        }
        let main=submenu("巅峰斯诺克")
        main.addItem(withTitle:"关于巅峰斯诺克",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        main.addItem(.separator())
        main.addItem(withTitle:"设置…",action:#selector(openSettings),keyEquivalent:",").target=self
        main.addItem(.separator())
        main.addItem(withTitle:"隐藏巅峰斯诺克",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        main.addItem(withTitle:"退出巅峰斯诺克",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let window=submenu("窗口")
        window.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        window.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let full=window.addItem(withTitle:"切换全屏",action:#selector(NSWindow.toggleFullScreen(_:)),keyEquivalent:"f")
        full.keyEquivalentModifierMask=[.control,.command]
        let help=submenu("帮助")
        help.addItem(withTitle:"操作指南",action:#selector(openHelp),keyEquivalent:"/").target=self
        NSApp.mainMenu=bar
    }
    @objc func openSettings() {openPanel("settings")}
    @objc func openHelp() {openPanel("help")}
    func openPanel(_ id:String) {
        guard let stage else {return}
        if stage.game.page == .help || stage.game.page == .settings {stage.overlay.activate("back")}
        stage.overlay.activate(id)
    }
    func windowDidResignKey(_ notification:Notification) {
        stage?.overlay.resetInput()
        guard let g=stage?.game else {return}
        if g.page == .table {
            if g.replay != nil {g.skip()}
            if g.page == .table {g.remember();g.switchPage(.paused);g.audio.stop();g.referee.stop()}
        }
    }
    func windowDidBecomeKey(_ notification:Notification) {
        if let stage {window?.makeFirstResponder(stage.overlay);stage.game.refresh()}
    }
    func windowWillClose(_ notification:Notification) {
        stage?.timer?.invalidate();stage?.game.remember();stage?.game.audio.stop();stage?.game.referee.stop()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationWillTerminate(_ notification:Notification) {stage?.game.remember();stage?.game.audio.stop();stage?.game.referee.stop()}
}
#endif
