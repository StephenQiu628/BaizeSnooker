import Foundation
import simd

enum Page:Equatable {
    case circuit, cueRoom, lag
    case players, bracket, newWorld, newChallenge, study
    case home, practice, ranking, road, table, paused, settings, help, history, standings, report, warning, decision, drillEnd, frameEnd
}
enum Motion {case ready, opponent, windup, travel, resting}
struct Sink {
    let position:V
    let pocket:Int
    let time:Double
}

final class Play {
    let journal:Journal
    var season:Season {journal.state}
    var settings:Options { get { season.options } set {season.options=newValue} }
    let audio:MatchAudio
    let referee=ScoreCaller()
    static let nameKey="BaizePlayerName"
    var playerName:String {referee.homeName ?? "你"}
    func setPlayerName(_ raw:String,persist:Bool=false) {
        let clean=raw.split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
        let name=String(clean.prefix(18))
        referee.homeName=name.isEmpty ? nil:name
        #if !UI_TEST
        if persist {UserDefaults.standard.set(referee.homeName,forKey:Self.nameKey)}
        #endif
        refresh(false)
    }
    private var audience=Audience()
    private var crowdActive:Bool {
        !quick && replay==nil && active?.isPractice==false && settings.crowdEnabled && settings.soundLevel>0
    }
    var page:Page = .home
    var backTo:Page = .home
    var lastMenu:Page = .home
    let portraits:PortraitBank
    var tour=TourBrowser()
    var roomSelection=0
    var roomConfirm:Int?
    var fitting:CueTrial?
    var onTrial:CueTrial? {page == .cueRoom ? fitting:nil}
    var cueDetail=false
    var cueFocus=0.72
    let cueAlbum:CueAlbum
    var lagTime=0.0
    var lagPower=OpeningLag.suggestedPower
    var selectedPro=16
    var playerSource:Page = .home
    var bracketSource:Page = .road
    var drawRound=0
    var nextFull=false
    var reportFrom:Page = .paused
    var reportRecord:Record?
    var seeksCover=false
    var insight:MasterPlan?
    var studyFrom:Page = .table
    var studyIndex=0
    var studyView:StudyView = .plan
    var study:MasterStudy?
    var studiedThisTurn=false
    var example:[History]?
    var preparingExample=false
    var tactics=false
    var compareID:Int?
    var reviewAnimation:Physics?
    var reviewTime=0.0
    var showRest=false
    var paceProbe:StudyStroke?
    var paceDelta=0
    var selectedDrill:Drill = .straight
    var active:Match?
    var motion:Motion = .ready
    var camera:Camera = .cue
    var switched=false
    var elevation=0.293
    var zoom=false
    var placing=false
    var selection:Int?
    var nominated:Int?
    var freeBall:Int?
    var pickBall=false
    var shot=Shot()
    var aiming:Int?
    private(set) var aimOrder:[TargetChoice]=[]
    private var movedBall=false
    var escapeGuide:EscapeGuide {
        snookered && freeBall == nil && !cpu ? settings.escapeMode:.normal
    }
    var showGuide:Bool {settings.guideOn && escapeGuide != .hidden}
    var suggestedPocket:Int? {
        guard ready,showGuide,let id=aiming,let m=active,!m.frame.mustKeepPink,
              m.drill == nil || m.drill == .solo || m.drill == .lineup || m.drill == .colours || m.drill == .golden || m.drill == .rail,
              let choice=aimOrder.first(where:{$0.id==id}),let pocket=choice.pocket,
              nominated == nil || nominated == id else {return nil}
        let delta=m.frame.balls[id].p-m.frame.balls[0].p
        guard delta.dot(shot.direction)>0,abs(delta.dot(shot.direction.perp)) < Table.d*1.12 else {return nil}
        if settings.guides == .paths,trial?.first==id,let actual=trial?.pot {return actual}
        return pocket
    }
    var helpIndex=0
    var pull:Double?
    var live:Physics?
    var strike:Stroke?
    var trial:Prediction?
    var replay:History?
    var replayReturn:Page = .table
    var quick=false
    private var matchOrientation=simd_quatd(angle:0.45,axis:simd_normalize(P3(1,1,1)))
    var cueOrientation:simd_quatd {onTrial?.orientation ?? matchOrientation}
    static func rollMarker(_ orientation:inout simd_quatd,ball b:Ball) {
        guard b.on else {return}
        let axis=P3(-b.roll.y,b.roll.x,b.side)
        let mag=simd_length(axis)
        if mag>0.00001 {
            let rotation=simd_quatd(angle:mag*Physics.step/Table.r,axis:axis/mag)
            orientation=simd_normalize(rotation*orientation)
        }
    }
    var falls:[Int:Sink]=[:]
    var status=""
    var statusTime=0.0
    var pressedShift=false
    var playerViewTime=0.0
    var t=0.0, remainder=0.0
    var dirtyScene=true,dirtyOverlay=true
    var revision=0
    var plan:Plan?
    var delayedSeed:UInt64?
    var returnCamera:Camera = .cue
    var snookered=false
    var frame:Frame? { onTrial?.layout ?? replay?.frame ?? active?.frame }
    var cpu:Bool {replay == nil && (active?.cpuTurn ?? false)}
    var ready:Bool {page == .table && motion == .ready && !cpu && !placing && !pickBall && frame?.winner == nil && replay==nil}
    var canReplay:Bool { (page == .frameEnd || page == .drillEnd || page == .paused || ready) && active?.memo != nil && replay == nil && motion == .ready }
    var canUndo:Bool {active?.isPractice == true && active?.memo != nil && (motion == .ready || page == .drillEnd) && replay==nil}
    var displayCamera:Camera {
        if placing || page == .lag {return .overhead}
        if replay != nil {return camera}
        if camera == .cue && !switched && (cpu || (motion == .travel || motion == .resting) && settings.automaticCut && playerViewTime>1.05) {return .tv}
        return camera
    }
    var showTable:Bool {
        if onTrial != nil {return true}
        if active == nil {return false}
        switch page {
        case .table,.paused,.frameEnd,.drillEnd,.warning,.decision,.study,.lag:return true
        case .settings,.help:return backTo == .paused
        default:return false
        }
    }
    var currentBalls:[Ball] {
        if let onTrial {return onTrial.balls}
        if page == .lag {return lagBalls}
        if showTable {return live?.balls ?? frame?.balls ?? Table.rack()}
        return Table.rack()
    }
    var shownDrops:[Int:P3] {
        var result:[Int:P3]=[:]
        for (id,fall) in falls {
            let dt=(live?.report.time ?? 0) + (motion == .resting ? t:0) - fall.time
            guard dt>=0 && dt<0.194 else {continue}
            let u=min(1,dt/0.137)
            let p=fall.position+(Table.pockets[fall.pocket]-fall.position)*(u*(2-u))
            result[id]=xyz(p,Table.r-4.9*dt*dt)
        }
        return result
    }
    var activeShot:Shot {strike?.shot ?? plan?.shot ?? shot}
    var visibleCue:CuePose? {
        if let onTrial {return onTrial.pose}
        guard showTable,page != .lag,!placing,frame?.winner==nil,frame?.balls[0].on==true else {return nil}
        let s=activeShot
        var impactTime:Double?
        var d=0.021
        switch motion {
        case .ready:
            if let pull {d+=pull*0.243}
        case .opponent:
            if plan==nil {return nil}
            d+=0.028*(1-cos(t*15))
        case .windup:
            d=CuePose.backswing(s,time:t,duration:windTime)
        case .travel:
            // Follow-through and flex share the ball solver's timebase, even
            // during AI fast-forward and when watching a previous stroke.
            let elapsed=live?.report.time ?? t
            impactTime=elapsed
            d=CuePose.follow(s,time:elapsed)
            if elapsed>0.91 || displayCamera != .cue && elapsed>(s.power>0.5 ? 0.26:0.12) {return nil}
        case .resting:return nil
        }
        return CuePose(shot:s,withdrawal:d,impactTime:impactTime)
    }
    var windTime:Double { (pull != nil ? 0.119:0.39) + (pull==nil ? 0.16*activeShot.power:0) }
    func lens(_ aspect:Double) -> Lens {
        if let onTrial {return onTrial.lens(aspect,finish:roomSelection)}
        if page == .lag {return .overhead(aspect:aspect,padding:0.62)}
        guard showTable,let f=frame else {
            var l=Lens.portrait(aspect:aspect,phase:page == .home ? 0:0.72)
            l.style=0.3
            return l
        }
        var l:Lens
        switch displayCamera {
        case .cue:l = CuePose(shot:activeShot).address(f.balls,elevation:elevation,zoom:zoom ? 1.7:1,aspect:aspect)
        case .overhead:l = .overhead(aspect:aspect,padding:0.70)
        case .tv:l = .broadcast(aspect:aspect)
        }
        l.style = active?.mode == .world || active?.event?.id=="world" ? 1:0
        l.cueStyle=(replay?.frame.turn ?? frame?.turn)==0 ? collection.equipped:0
        return l
    }
    init(journal:Journal, root:URL) {
        self.journal=journal
        self.portraits=PortraitBank(root:root)
        self.cueAlbum=CueAlbum(root:root)
        self.audio=MatchAudio(root:root)
        #if !UI_TEST
        setPlayerName(UserDefaults.standard.string(forKey:Self.nameKey) ?? "")
        #endif
        audio.volume=settings.soundLevel
        elevation=settings.elevation
        if let d=season.practice?.drill {selectedDrill=d}
    }
    func refresh(_ scene:Bool=true) {
        if scene {dirtyScene=true}
        dirtyOverlay=true
    }
    func notice(_ s:String,_ duration:Double=2.8) {
        status=s;statusTime=duration;refresh(false)
    }
    func switchPage(_ target:Page) {
        page=target;revision+=1;zoom=false;pressedShift=false
        if page != .table {statusTime=0;status=""}
        refresh()
    }
    func remember() {
        if page == .lag || page == .decision {journal.save();return}
        if replay==nil {active?.savedCamera=camera}
        if motion == .ready && !cpu && active?.frame.winner==nil && replay==nil && active?.lastGrade==nil {
            active?.draft=shot;active?.draftColor=nominated;active?.draftFree=freeBall;active?.draftTarget=aiming
        }
        journal.save()
    }
    func start(_ mode:GameMode,drill:Drill?=nil,fresh:Bool=false) {
        if mode == .circuit {
            if let match=season.enterEvent() {begin(match)}
            return
        }
        let next:Match
        if !fresh,let saved=season[mode],!saved.done,
           drill==nil || (saved.drill == drill && saved.lastGrade==nil) {next=saved}
        else {next=season.stage(mode,drill:drill)}
        begin(next)
    }
    func begin(_ m:Match) {
        active=m;season.last=m.mode
        camera=m.savedCamera ?? .cue;elevation=settings.elevation
        audio.volume=settings.soundLevel
        audio.prepare()
        if let d=m.drill {selectedDrill=d}
        turn();remember()
    }
    private func clearMotion() {
        remainder=0;t=0;playerViewTime=0
        live=nil;falls.removeAll();strike=nil;plan=nil;pull=nil;replay=nil;quick=false
        delayedSeed=nil;seeksCover=false;insight=nil;study=nil;studiedThisTurn=false
        trial=nil
        motion = .ready
        selection=nil;pickBall=false;placing=false;switched=false;snookered=false
    }
    func turn() {
        guard let m=active else {return}
        clearMotion()
        helpIndex=0;nominated=nil;freeBall=nil;aiming=nil;aimOrder=[];movedBall=false
        status="";statusTime=0
        if m.lastGrade != nil {switchPage(.drillEnd);return}
        if m.frame.winner != nil {switchPage(.frameEnd);return}
        if prepareLag(m) {return}
        if m.frame.blackChoice == 0 && !m.isPractice {switchPage(.decision);return}
        if let choice=m.frame.blackChoice {m.frame.chooseBlack(choice)}
        if m.cpuTurn && m.clock==nil && m.frame.target != 8 && m.frame.computerWouldConcede {
            m.frame.concede(1);m.finishFrame();season.recordMatch(m);journal.save()
            referee.frameWon(0,pro:m.rival.proID,done:m.done,option:settings.refereeMode,volume:settings.soundLevel)
            switchPage(.frameEnd);return
        }
        switchPage(.table)
        snookered = !m.isPractice && !m.frame.inHand && m.frame.isSnookered()
        if let h=m.memo {
            if h.ruling.penalty>0 {
                let player=h.frame.turn==0 ? playerName:m.rival.name
                notice("\(player) · "+h.ruling.message,4)
            } else if h.ruling.points>0 {
                notice(h.ruling.message+"   ·   单杆 \(m.frame.run)",1.8)
            } else if snookered && m.cpuTurn {
                notice("做成斯诺克 · 对手解球",2.4)
            } else if !m.isPractice && !m.cpuTurn {
                if snookered {notice("对手做成斯诺克 · 轮到你",3.0)}
                else {notice((h.stroke.tactic?.title ?? "对手")+"结束 · 轮到你",2.2)}
            }
        }
        if m.cpuTurn {
            motion = .opponent
            let f=m.frame, s=m.sequence, rival=m.rival, secondsLeft=m.clock?.seconds
            delayedSeed=s
            DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                let decision=Opponent.decision(frame:f,skill:rival.skill,style:rival.style,seed:s,
                                               profile:rival.proID.flatMap{Pro.byID($0)?.profile},secondsLeft:secondsLeft)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.delayedSeed==s,self.active===m,self.motion == .opponent else {return}
                    let plan=decision.plan
                    self.seeksCover=decision.seeksCover
                    self.insight=decision.insight
                    if let p=plan.cuePlacement {m.frame.place(p)}
                    self.plan=plan
                    if self.page == .study && self.studyIndex==self.studyCount-1 { self.selectStudy(self.studyIndex) }
                    self.refresh()
                }
            }
        } else {
            if m.draft != nil {nominated=m.draftColor;freeBall=m.draftFree}
            aimOrder=Coach.targetChoices(m.frame,free:freeBall)
            let saved=m.draft == nil ? nil:m.draftTarget
            aiming=freeBall ?? nominated ?? aimOrder.first(where:{$0.id==saved})?.id ?? aimOrder.first?.id
            shot=Coach.aim(m,preferred:aiming)
            updateAim()
        }
    }
    func updateAim() {
        shot.power=clamp(shot.power,0.01,1)
        shot.spin /= max(1,shot.spin.len)
        if !shot.yaw.isFinite {shot.yaw=0}
        if let f=frame,showGuide && !cpu && motion == .ready && !placing && replay==nil {
            trial=Prediction(balls:f.balls,shot:shot,stopAtFirstRail:escapeGuide == .firstCushion,
                             extendedKick:active?.drill == .multiRail)
        } else {trial=nil}
        refresh()
    }
    func cycleTarget(backwards:Bool=false) {
        guard ready,let m=active,!aimOrder.isEmpty else {return}
        let n=aimOrder.count
        let last=aiming.flatMap{ball in aimOrder.firstIndex(where:{$0.id==ball})} ?? (backwards ? 0:-1)
        let position=(last+(backwards ? -1:1)+n)%n
        let id=aimOrder[position].id
        let touching=m.frame.touching.contains(id)
        let target=m.frame.balls[id].p
        aimAt(touching ? 2*m.frame.balls[0].p-target:target)
        aiming=id
        if m.frame.target==0 && nominated != nil {nominated=id}
        let detail=touching ? "贴球，向外打":(aimOrder[position].centreVisible ? "微调后出杆":"球心受挡，注意首碰")
        notice("\(position+1) / \(n)   "+Table.names[Table.value(id)]+" · "+detail,1.6)
    }
    func aimAt(_ p:V) {
        guard let f=frame,ready else {return}
        let v=p-f.balls[0].p
        if v.len<0.024 {return}
        shot.yaw=v.yaw
        aiming=f.balls.dropFirst().first(where:{$0.on && (p-$0.p).len<Table.r})?.id
        updateAim()
        // In the overhead view a cut is aimed at the contact position,
        // typically outside the object's circle. Keep that choice for Tab.
        if aiming==nil,let first=trial?.first,trial?.incoming.count==2,aimOrder.contains(where:{$0.id==first}) {
            aiming=first
        }
    }
    func assign(_ id:Int?) {
        guard let f=frame,let m=active,!cpu,motion == .ready else {return}
        if let i=id {
            guard f.balls.indices.contains(i),(16...21).contains(i),f.balls[i].on,
                  f.target==0 || f.freeBallAvailable && f.balls[i].value != f.target else {return}
            if f.target==0 {nominated=i} else {freeBall=i}
            pickBall=false
            if freeBall != nil {aimOrder=Coach.targetChoices(f,free:freeBall)}
            aimAt(f.balls[i].p)
            notice((f.target==0 ? "指定彩球":"自由球")+" · "+Table.names[Table.value(i)])
        } else {
            freeBall=nil;nominated=nil;pickBall=false
            aimOrder=Coach.targetChoices(f)
            updateAim()
        }
        m.offeredReplay=false
        refresh()
    }
    func offerHint() {
        guard ready,let m=active,m.isPractice,let d=m.drill else {return}
        guard let suggestion=Coach.plan(in:m.frame,drill:d,index:helpIndex) else {
            notice("没有稳妥的直接进球线路，可以试试借库或防守。");return
        }
        if freeBall != nil {aimOrder=Coach.targetChoices(m.frame)}
        nominated=nil;freeBall=nil;shot=suggestion;helpIndex+=1;updateAim()
        aiming=trial?.first ?? aiming
        notice(d == .safety ? "右塞薄碰 · 观察白球两次吃库":"参考杆法已摆好 · 可继续微调")
    }
    func placeMode() {
        guard let m=active, motion == .ready, !cpu, page == .table,
              m.frame.inHand || m.drill == .solo else {return}
        if !placing {selection=0;pickBall=false;movedBall=false}
        else {
            selection=nil
            if movedBall {
                aimOrder=Coach.targetChoices(m.frame,free:freeBall)
                aiming=freeBall ?? nominated ?? aimOrder.first?.id
                if let id=aiming {
                    let delta=m.frame.balls[id].p-m.frame.balls[0].p
                    shot.yaw=m.frame.touching.contains(id) ? (-delta).yaw:delta.yaw
                    if Coach.breakOff(m.frame) && id==15 {shot.yaw += asin(0.43*Table.d/delta.len)}
                }
            }
        }
        placing.toggle();updateAim();remember()
    }
    @discardableResult func move(_ p:V, id:Int) -> Bool {
        guard let m=active,placing,m.frame.balls.indices.contains(id) else {return false}
        if m.drill == .solo {
            guard m.frame.balls[id].on,
                  abs(p.x)<=Table.w-Table.r,abs(p.y)<=Table.l-Table.r,
                  !m.frame.balls.contains(where:{$0.id != id && $0.on && ($0.p-p).len <= Table.d+0.0001}),
                  !Table.pockets.enumerated().contains(where:{($0.element-p).len<Table.pocketRadius($0.offset)+0.004})
            else {return false}
            m.frame.balls[id].p=p
            m.frame.inHand=false
            m.memo=nil;m.frame.run=0
        } else {
            guard id==0,m.frame.place(p) else {return false}
        }
        movedBall=true;helpIndex=0;refresh();return true
    }
    func shoot() {
        guard let m=active,ready else {return}
        zoom=false;m.offeredReplay=false
        commit(Stroke(shot:shot,nominated:nominated,freeBall:freeBall))
    }
    private func commit(_ stroke:Stroke) {
        guard let m=active else {return}
        strike=stroke
        trial=nil
        if replay==nil {
            m.pending=stroke;m.draft=nil
            journal.save()
        }
        motion = .windup;t=0
        status="";statusTime=0
        refresh()
    }
    private func hit() {
        guard let f=frame,let delivery=strike else {return}
        audience=Audience()
        referee.beginStroke()
        live=Physics(balls:f.balls,shot:delivery.shot)
        audio.listenerYaw = displayCamera == .cue ? delivery.shot.yaw : -.pi/2
        if !quick {audio.strike(delivery.shot)}
        motion = .travel; t=0;remainder=0;pull=nil
    }
    func watchLast() {
        guard canReplay,let h=active?.memo else {return}
        replayReturn=page
        returnCamera=camera
        camera = .tv
        replay=h
        switchPage(.table)
        commit(h.stroke)
    }
    func skip() {
        guard motion != .ready || replay != nil else {return}
        quick=true
        if motion == .opponent {
            if let plan {beginAI(plan);if motion != .windup {return}}
            else {return}
        }
        if motion == .windup {hit()}
        live?.finish()
        conclude()
    }
    private func beginAI(_ plan:Plan) {
        guard let m=active else {return}
        if handleClock(m.opponentTime) {return}
        commit(Stroke(shot:plan.shot,nominated:m.frame.target==0 ? plan.ball:nil,
                      freeBall:plan.freeBall,tactic:plan.tactic,
                      choice:ShotChoice(id:plan.ball,pocket:plan.pocket,seeksCover:seeksCover),insight:insight))
    }
    private func conclude() {
        guard let m=active,let sim=live,let action=strike else {return}
        if replay != nil {
            camera=returnCamera
            clearMotion()
            snookered = !m.isPractice && !m.frame.inHand && m.frame.isSnookered()
            switchPage(replayReturn)
            if page == .table {updateAim()}
            return
        }
        season.settle(m,result:sim,stroke:action)
        // The replay branch above and journal recovery never enqueue a call.
        if let h=m.memo {
            referee.call(h,option:settings.refereeMode,practice:m.isPractice,volume:settings.soundLevel,
                         after:m.frame,pro:m.rival.proID,done:m.done)
        }
        if crowdActive,let h=m.memo,let response=audience.stopped(h,after:m.frame) {
            audio.applause(response)
        }
        turn()
        remember()
    }
    @discardableResult private func handleClock(_ dt:Double)->Bool {
        guard let m=active,m.timed,replay==nil else {return false}
        let player=m.frame.turn
        let prior=m.clock?.shot ?? 0
        guard let limit=m.spendTime(dt,nominated:nominated) else {
            if Int(ceil(prior*10)) != Int(ceil((m.clock?.shot ?? 0)*10)) {refresh(false)}
            return false
        }
        season.recordMatch(m)
        referee.timeCall(limit,after:m.frame,side:player,pro:m.rival.proID,option:settings.refereeMode,volume:settings.soundLevel)
        turn();remember()
        if page == .table {notice(limit.message,3.6)}
        return true
    }
    func tick(_ dt:Double,elapsed:Double?=nil) {
        if let onTrial {
            if onTrial.time != nil {onTrial.step(dt,audio:audio);refresh()}
            return
        }
        if page == .lag {tickLag(dt);return}
        if page == .study { advanceReview(dt);return }
        guard page == .table else {return}
        if statusTime>0 {statusTime-=dt;if statusTime<=0 {status="";refresh(false)}}
        if motion == .ready {
            if !cpu {handleClock(elapsed ?? dt)}
            return
        }
        let pace=cpu ? settings.speedAI:1
        t+=dt
        switch motion {
        case .opponent:
            if settings.studyPauses == true && !quick && !studiedThisTurn && insight != nil {
                openStudy()
                return
            }
            if let plan, t>max(0.53,1.35/pace) || quick {
                beginAI(plan)
                if quick && motion == .windup {skip()}
            }
        case .windup:
            if t>=windTime {hit()}
        case .travel:
            playerViewTime+=dt
            remainder+=dt*pace
            let watching=crowdActive
            var loudest:Impact?
            while remainder>=Physics.step && live?.settled==false {
                remainder-=Physics.step
                if let b=live?.balls[0] {Self.rollMarker(&matchOrientation,ball:b)}
                live?.tick()
                guard let sim=live else {break}
                if !sim.events.isEmpty,replay==nil,let m=active,let strike {
                    referee.observe(sim,frame:m.frame,stroke:strike,option:settings.refereeMode,
                                    practice:m.isPractice,volume:settings.soundLevel)
                }
                for e in sim.events {
                    if watching {audience.observe(e)}
                    if e.kind == .pocket {
                        falls[e.id]=Sink(position:e.position,pocket:e.other,time:sim.report.time)
                        audio.impact(e)
                        if watching,let f=frame,let strike,
                           let reaction=audience.dropped(sim,from:f,stroke:strike) {
                            audio.applause(reaction)
                        }
                    } else if e.speed > (loudest?.speed ?? 0) { loudest=e }
                }
            }
            if let peak=loudest {audio.impact(peak)}
            if live?.settled==true {motion = .resting;t=0}
        case .resting:
            if t>0.40 {conclude()}
        case .ready:break
        }
        refresh()
    }
    func pause() {
        if page == .table {
            if replay != nil {skip();return}
            if placing {placeMode();return}
            if pickBall {pickBall=false;refresh(false);return}
            if motion == .ready {pull=nil}
            remember()
            switchPage(.paused)
        }
    }
    func exit(to menu:Page = .home) {
        if motion != .ready && motion != .opponent {skip()}
        if active != nil {remember()}
        audio.stop();referee.stop()
        clearMotion();active=nil
        switchPage(menu)
    }
    func concede() {
        guard let m=active,m.canConcede else {return}
        if motion != .ready && motion != .opponent {skip()}
        if m.frame.winner != nil {return}
        clearMotion()
        m.frame.concede(0);m.finishFrame();season.recordMatch(m)
        referee.frameWon(1,pro:m.rival.proID,done:m.done,option:settings.refereeMode,volume:settings.soundLevel)
        journal.save();switchPage(.frameEnd)
    }
    func gameOver() -> Bool { active?.done ?? false }
}
