import AppKit

enum TourTab:Int,CaseIterable {
    case calendar,draw,leaders,honours
    var title:String {["赛季日历","对阵签表","排行榜","成就与奖杯"][rawValue]}
}

struct TourBrowser {
    var tab:TourTab = .calendar
    var year=2026
    var event=0
    var round=0
    var metric:CircuitMetric = .money
    var page=0
    var profile:Int?
    var confirming=false
    var source:Page = .home
    static let pageSize=8
    var observing:Bool {source != .home}

    func result(_ c:CareerCircuit)->CircuitResult? {
        c.results.last{$0.year==year && $0.eventIndex==event}
    }
    func isCurrent(_ c:CareerCircuit)->Bool {c.year==year && c.eventIndex==event}
    func rounds(_ c:CareerCircuit)->[[CircuitTie]] {
        if isCurrent(c) {return c.rounds}
        return result(c)?.rounds ?? []
    }
    mutating func select(_ index:Int,_ c:CareerCircuit) {
        event=clamp(index,0,CareerCircuit.calendar.count-1)
        let last=max(0,rounds(c).count-1)
        round=isCurrent(c) && !c.finished ? min(c.stage,last):last
    }
    mutating func selectYear(_ value:Int,_ c:CareerCircuit) {
        guard c.years.contains(value) else {return}
        year=value;page=0
        select(year==c.year ? c.eventIndex:CareerCircuit.calendar.count-1,c)
    }
}

extension Play {
    var collection:CueCollection {
        get {season.cueCollection ?? CueCollection()}
        set {season.cueCollection=newValue}
    }
    var wallet:Int {season.circuit?.wallet ?? 0}
    func spend(_ amount:Int)->Bool {season.circuit?.withdraw(amount) == true}
    func enterRoom() {
        guard active==nil else {return}
        roomSelection=collection.equipped;roomConfirm=nil;cueDetail=false
        switchPage(.cueRoom)
    }
    func leaveRoom() {
        roomConfirm=nil
        switchPage(.circuit)
    }
    func openTour(from source:Page = .home) {
        season.openTour()
        guard let c=season.circuit else {return}
        tour=TourBrowser()
        tour.source=source
        tour.selectYear(c.year,c)
        if source != .home {tour.tab = .draw;tour.round=active?.stage ?? tour.round}
        journal.save()
        switchPage(.circuit)
    }
    func closeTour() {
        if tour.profile != nil {tour.profile=nil;switchPage(.circuit);return}
        if tour.confirming {tour.confirming=false;switchPage(.circuit);return}
        switchPage(tour.source)
    }
}

extension Overlay {
    func tourAction(_ a:[String]) {
        let g=game
        if a.count==1,g.page == .home {g.openTour();return}
        guard a.count>=2 else {return}
        let op=a[1],n=Int(a.last ?? "") ?? 0
        if op=="me",g.page == .home {g.openTour();g.tour.profile=0;return}
        if op=="view",g.active?.mode == .circuit,[Page.paused,.frameEnd,.table].contains(g.page) {
            g.openTour(from:g.page);return
        }
        guard g.page == .circuit,let c=g.season.circuit else {return}
        if op=="back" {g.closeTour();return}
        if g.tour.profile != nil {
            if op=="review",c.results.contains(where:{$0.year==g.tour.year && $0.eventIndex==n}) {
                g.tour.profile=nil;g.tour.select(n,c);g.tour.tab = .draw
                g.switchPage(.circuit)
            }
            return
        }
        if g.tour.confirming {
            if op=="pass" && g.active==nil && g.tour.isCurrent(c) {
                if g.season.moveTour(skip:true) {g.openTour()}
            } else {g.closeTour()}
            return
        }
        let editable = !g.tour.observing && g.active==nil
        let here=g.tour.isCurrent(c) && editable
        switch op {
        case "profile":
            if n==0 || Pro.byID(n) != nil {g.tour.profile=n}
        case "tab":
            if let tab=TourTab(rawValue:n) {
                if tab == .draw,g.tour.rounds(c).isEmpty {g.tour.select(c.eventIndex,c)}
                g.tour.tab=tab
            }
        case "year":g.tour.selectYear(n,c)
        case "event":g.tour.select(n,c)
        case "draw":g.tour.tab = .draw
        case "trophy":g.tour.select(n,c);g.tour.tab = .draw
        case "round":g.tour.round=clamp(n,0,max(0,g.tour.rounds(c).count-1))
        case "metric":
            if let m=CircuitMetric(rawValue:a.last ?? "") {g.tour.metric=m;g.tour.page=0}
        case "page":
            let count=c.rankings(year:g.tour.year,by:g.tour.metric).count
            g.tour.page=clamp(n,0,max(0,(count-1)/TourBrowser.pageSize))
        case "here":
            g.tour.selectYear(c.year,c)
            g.tour.tab = .calendar
        case "room" where editable:g.enterRoom();return
        case "play" where here && !c.finished:
            guard let m=g.season.enterEvent() else {return}
            g.begin(m);return
        case "next" where here && c.finished:
            if g.season.moveTour() {g.openTour()}
            return
        case "skip" where here && !c.finished:
            g.tour.confirming=true
        case "length" where here && g.season.campaign==nil:
            if g.season.circuit?.setFull(n==1)==true {g.journal.save()}
        default:return
        }
        g.switchPage(.circuit)
    }
    func tourArrow(_ right:Bool) {
        let v=game.tour
        guard !v.confirming,v.profile==nil else {return}
        let delta=right ? 1:-1
        switch v.tab {
        case .calendar:activate("tour.event.\(v.event+delta)")
        case .draw:activate("tour.round.\(v.round+delta)")
        case .leaders:activate("tour.page.\(v.page+delta)")
        case .honours:activate("tour.year.\(v.year+delta)")
        }
    }
    func tourDefault() {
        let g=game
        guard let c=g.season.circuit else {return}
        if g.tour.profile != nil || g.tour.confirming || g.tour.observing {g.closeTour();return}
        if g.tour.tab != .calendar || !g.tour.isCurrent(c) {activate("tour.here");return}
        activate(c.finished ? "tour.next":"tour.play")
    }
}
