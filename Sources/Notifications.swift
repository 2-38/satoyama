import AppKit
import UserNotifications

final class Notices:NSObject, UNUserNotificationCenterDelegate {
    let names=["人口の節目","時代の変化","災害・解体","水不足","復興","結婚","誕生","種分化","住民の相談"]
    let defaults=UserDefaults.standard
    var enabled:Bool {
        get { defaults.bool(forKey:"local-notifications") }
        set { defaults.set(newValue,forKey:"local-notifications") }
    }
    var categories:Set<Int> { Set(defaults.array(forKey:"categories") as? [Int] ?? Array(names.indices)) }
    var suspended=false
    func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler done:@escaping(UNNotificationPresentationOptions)->Void){ done([.banner,.list]) }
    func send(_ news:[News],_ id:UUID) {
        guard enabled,!suspended,let last=news.last else { return }
        let content=UNMutableNotificationContent()
        content.title="里山・ゲーム内　"+(news.count>1 ? "\(news.count)件の出来事":names[last.category])
        content.body=news.suffix(3).map{$0.title}.joined(separator:"　")
        let center=UNUserNotificationCenter.current()
        center.delegate=self
        center.add(UNNotificationRequest(identifier:id.uuidString+"-\(last.number)",content:content,trigger:nil)) { error in
            if let error { NSLog("%@",error.localizedDescription) }
        }
    }
    func settings(_ button:NSButton) {
        let menu=NSMenu()
        let item=menu.addItem(withTitle:"Macにも通知する",action:#selector(toggle(_:)),keyEquivalent:"")
        item.tag = -1;item.target=self;item.state=enabled ? .on:.off
        menu.addItem(.separator())
        for j in names.indices {
            let item=menu.addItem(withTitle:names[j],action:#selector(toggle(_:)),keyEquivalent:"")
            item.tag=j;item.target=self;item.state=categories.contains(j) ? .on:.off
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:0),in:button)
    }
    @objc func toggle(_ item:NSMenuItem){
        if item.tag>=0 {
            var next=categories
            if next.remove(item.tag)==nil { next.insert(item.tag) }
            defaults.set(Array(next),forKey:"categories")
        } else if enabled { enabled=false }
        else {
            UNUserNotificationCenter.current().requestAuthorization(options:[.alert]) { ok,error in
                DispatchQueue.main.async {
                    self.enabled=ok
                    if !ok {
                        let alert=NSAlert()
                        alert.messageText="通知を有効にできませんでした"
                        alert.informativeText=error?.localizedDescription ?? "システム設定の「通知」で許可してください。"
                        alert.runModal()
                    }
                }
            }
        }
    }
}
