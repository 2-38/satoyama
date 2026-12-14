import ScreenSaver
import AppKit

// Compile the same ScreenSaverView in both targets. Never discover or load
// third-party modules from the user's Screen Savers directory in this process.
private final class PreviewWindow:NSWindow {
    override func cancelOperation(_ sender:Any?) {
        if styleMask.contains(.fullScreen) {toggleFullScreen(sender)}
        else {performClose(sender)}
    }
}

final class SaverPreview:NSObject,NSWindowDelegate {
    let window:NSWindow
    let view:SatoyamaSaver
    var didClose:(()->Void)?
    init?(_ game:Game){
        let area=game.window?.screen?.visibleFrame.size ?? NSSize(width:1280,height:800)
        let width=min(960,max(480,min(area.width*0.91,(area.height-72)*16/9)))
        let bounds=NSRect(x:0,y:0,width:width,height:width*9/16)
        guard let view=SatoyamaSaver(frame:bounds,isPreview:false) else {return nil}
        self.view=view
        window=PreviewWindow(contentRect:bounds,styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        super.init()
        window.title="スクリーンセーバーのプレビュー"
        window.isReleasedWhenClosed=false
        window.contentMinSize=NSSize(width:360,height:220)
        window.backgroundColor = .black
        window.delegate=self
        window.contentView=view
        window.center()
        view.previewRecord={ [weak feed=game.sceneryFeed] in feed?.previewRecord() ?? (nil,false) }
        view.previewScene={ [weak window] shared in
            window?.subtitle=shared ? "共有中の箱庭":"内蔵の村"
        }
        view.setAccessibilityLabel("里山のスクリーンセーバー")
        let nc=NotificationCenter.default
        nc.addObserver(self,selector:#selector(suspendPreview(_:)),name:NSApplication.didHideNotification,object:NSApp)
        nc.addObserver(self,selector:#selector(resumePreview(_:)),name:NSApplication.didUnhideNotification,object:NSApp)
        nc.addObserver(self,selector:#selector(suspendPreview(_:)),name:NSApplication.willTerminateNotification,object:NSApp)
    }
    func show(){
        if window.isMiniaturized {window.deminiaturize(nil)}
        window.makeKeyAndOrderFront(nil)
        resumePreview()
    }
    @objc private func resumePreview(_ notification:Notification?=nil){
        guard window.isVisible,!window.isMiniaturized,!NSApp.isHidden,!view.isAnimating else {return}
        view.startAnimation()
    }
    @objc private func suspendPreview(_ notification:Notification?=nil){
        if view.isAnimating {view.stopAnimation()}
    }
    func windowDidMiniaturize(_ notification:Notification) {suspendPreview()}
    func windowDidDeminiaturize(_ notification:Notification) {resumePreview()}
    func windowWillClose(_ notification:Notification){
        NotificationCenter.default.removeObserver(self)
        suspendPreview()
        view.previewRecord=nil;view.previewScene=nil
        didClose?()
    }
}

extension Preferences {
    func previewSaver(){
        if let preview {preview.show();return}
        // The replay and the globe are private working views. Leave the
        // existing shared picture undisturbed while either of them is open.
        if !game.readonly && game.replay==nil && game.creation==nil &&
           (!game.testing || game.sceneryFeed.isolated) {
            game.sceneryFeed.publish(game.archive,flush:true)
        }
        guard let panel=SaverPreview(game) else {
            let alert=NSAlert()
            alert.messageText="スクリーンセーバーを表示できませんでした"
            alert.beginSheetModal(for:window)
            return
        }
        preview=panel
        panel.didClose={ [weak self] in self?.preview=nil }
        panel.show()
    }
}
