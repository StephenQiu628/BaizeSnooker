import Foundation

enum GameMode:String,Codable {
    case practice, ranking, ladder, world, exhibition, circuit
    var title:String {
        switch self {
        case .practice:return "单人练习"
        case .ranking:return "排名赛"
        case .ladder:return "资格挑战"
        case .world:return "世界锦标赛"
        case .exhibition:return "名将约战"
        case .circuit:return "职业赛季"
        }
    }
}
extension Style {
    var title:String {
        switch self {
        case .balanced:return "全面型"
        case .middle:return "中袋快攻"
        case .long:return "远台进攻"
        case .safety:return "防守反击"
        case .bank:return "翻袋进攻"
        case .position:return "连续走位"
        }
    }
    var read:String {
        switch self {
        case .balanced:return "攻守均衡。把白球送回开球区，等他留下机会。"
        case .middle:return "擅长从中袋打开局面。防守时要封住中袋线路。"
        case .long:return "爱拼远台。单纯拉开距离，很难限制他的长台进攻。"
        case .safety:return "宁可放弃薄球，也会把白球藏在彩球后。留意解球路线。"
        case .bank:return "会借库把球翻进对袋。防守时留意反弹线路。"
        case .position:return "擅长连续叫位。让他远离黑球，打断红黑衔接。"
        }
    }
}
extension Tactic {
    var title:String {
        switch self {
        case .direct:return "进攻"
        case .middle:return "攻中袋"
        case .bank:return "翻袋"
        case .safety:return "防守"
        case .escape:return "解球"
        }
    }
}
struct Rival:Codable,Equatable {
    var name:String
    var skill:Double
    var style:Style
    var rating:Int = 0
    var proID:Int?
    var level:String {
        switch skill {
        case ..<0.26:return "俱乐部"
        case ..<0.45:return "联赛"
        case ..<0.63:return "精英"
        case ..<0.78:return "职业"
        case ..<0.92:return "大师"
        default:return "传奇"
        }
    }
    init(_ name:String,_ skill:Double,_ style:Style,_ rating:Int=0) {
        self.name=name;self.skill=skill;self.style=style;self.rating=rating
    }
    init(_ pro:Pro) {
        self.init(pro.name,pro.skill,pro.style)
        proID=pro.id
    }
}

// Qualifiers, local rankings and the legacy fixed campaign use fictional rivals.
// Skills are gameplay parameters, not measured statistics or odds.
enum Tour {
    static let qualifiers = [Rival("陆平",0.20,.balanced),Rival("许衡",0.33,.long),Rival("雷恩",0.43,.position)]
    static let qualifyingNames=["清彩考验","三红争夺","六红决胜"]
    static let world = [Rival("伊文斯",0.49,.position), Rival("沈砚",0.60,.long),
                        Rival("麦克林",0.72,.bank),Rival("塞顿",0.84,.safety),Rival("罗恩",0.94,.middle)]
    static let rounds=["32 强","16 强","四分之一决赛","半决赛","决赛"]
    static let compact=[1,3,5,7,9], complete=[19,25,25,33,35]
    static let ladder:[Rival] = {
        let names = ["方泽","海登","周谦","考尔","孙洋","尤里","季川","史密斯",
                     "裴森","卡尔","吴铮","沙阿","柳晨","杜克","孔明远","莱昂",
                     "梁奕","迪恩","霍尔","马修","贺一鸣","费尔南","尹博","索恩",
                     "程远","琼斯","阿尔文","唐峻","怀特","科林斯","米勒"]
        let styles:[Style] = [.balanced,.position,.long,.middle,.safety,.bank]
        return names.enumerated().map { i,name in
            let x=Double(i)/30
            return Rival(name,0.15+0.65*pow(x,1.09),styles[i%6],910+21*i)
        }
    }()
    static func format(_ best:Int) -> String { best == 1 ? "单局决胜" : "\(best) 局 \(best/2+1) 胜" }
    static func stage(_ mode:GameMode, _ stage:Int) -> String {
        switch mode {
        case .world: return rounds[stage]
        case .ladder: return qualifyingNames[stage]
        case .ranking: return ["海港公开赛","山城经典赛","河畔杯","金叶公开赛","滨海挑战赛","天际杯"][stage%6]
        case .practice:return "练习场"
        case .exhibition,.circuit:return mode.title
        }
    }
}
enum Guide:Int,Codable,CaseIterable {
    case off, basic, paths
    var title:String { ["关闭","瞄准线","走位预测"][rawValue] }
}
enum EscapeGuide:Int,Codable {
    case hidden, firstCushion, normal
}
enum Camera:Int,Codable,CaseIterable {
    case cue, overhead, tv
    var title:String { ["击球","俯视","转播"][rawValue] }
}
enum RefereeMode:Int,Codable {case off, matches, all}
struct Options:Codable {
    var referee:RefereeMode?
    var refereeMode:RefereeMode {referee ?? .all}
    var guides:Guide = .paths
    var lastGuide:Guide = .paths
    var escapeGuide:EscapeGuide?
    var escapeMode:EscapeGuide {escapeGuide ?? .firstCushion}
    var minimap=true
    var automaticCut=true
    var soundLevel=0.55
    var crowd:Bool?
    var crowdEnabled:Bool {crowd ?? true}
    var speedAI=1.75
    var studyPauses:Bool?
    var sensitivity=1.0
    var markedWhite=true
    var elevation=0.293
    // Version 1.0 saves omit this key. Both new and existing players start with down to raise.
    var dragDownRaises:Bool?
    var raisesOnDownDrag:Bool {dragDownRaises ?? true}
    var guideOn:Bool {guides != .off}
    mutating func toggleGuides() {
        if guides == .off {guides=lastGuide}
        else {lastGuide=guides;guides = .off}
    }
}
struct Record:Codable {
    var mode:GameMode
    var rival:String
    var label:String
    var frames:[Int]
    var highest:Int
    var delta:Int
    var report:MatchReport? = nil
}
struct Career:Codable {
    var rating=900
    var rankedWins=0,rankedLosses=0,winStreak=0,bestStreak=0
    var qualified=0
    var round=0
    var full=false
    var entries=0
    var titles=0
    var fullTitles=0
    var high=0
    var centuries=0
    var visits=0
    var recent:[Record]=[]
    var completedDrills:[String]=[]
    var attempts:[String:Int]=[:]
    var joined=false
    var hasEarnedSeed=false
    var rank:Int { 1+Tour.ladder.filter{$0.rating>rating}.count }
    var played:Int { rankedWins+rankedLosses }
    var worldReady:Bool { qualified >= 3 || rank<=16 || hasEarnedSeed || joined }
    var opponent:Rival {
        // Match nearby seeds with a little variety, especially at the foot of the ladder.
        let ix = max(0,min(30,(rating-900)/21))
        let changes=[0,1,-1,2,0,-2,1,-1]
        let desired = ix+changes[played%changes.count]
        let recentRival=recent.first(where:{$0.mode == .ranking})?.rival
        var i = clamp(desired,0,30)
        if Tour.ladder[i].name == recentRival { i = i>=30 ? 29:i+1 }
        return Tour.ladder[i]
    }
    var bestOf:Int {(full ? Tour.complete:Tour.compact)[min(round,4)]}
    var stageLabel:String {
        if joined && round==5 {return "世界冠军"}
        if worldReady {return "世锦赛 · "+Tour.rounds[min(round,4)]}
        return "资格挑战 · "+Tour.qualifyingNames[qualified]
    }
    func change(against opponent:Rival,win:Bool) -> Int {
        let favored=1/(1+pow(10.0,Double(opponent.rating-rating)/400))
        let delta = Int(((win ? 44.0:-18.0)+(0.5-favored)*42.0).rounded())
        return clamp(rating+delta,880,1680)-rating
    }
    mutating func recordMatch(_ match:Match) {
        guard !match.isPractice,match.done,!match.recorded else {return}
        match.recorded=true
        let win=match.frames[0]>match.frames[1]
        let old=rating
        high=max(high,match.high[0])
        centuries += match.stats[0].centuries
        visits += 1
        switch match.mode {
        case .ranking:
            rating+=change(against:match.rival,win:win)
            if win {rankedWins+=1;winStreak+=1;bestStreak=max(bestStreak,winStreak)}
            else {rankedLosses+=1;winStreak=0}
            if rank<=16 {hasEarnedSeed=true}
        case .ladder:
            if win {qualified=max(qualified,match.stage+1)}
        case .world:
            if win {
                round=max(round,match.stage+1)
                if round==5 {titles+=1;if full {fullTitles+=1}}
            }
        default:break
        }
        match.ratingDelta=rating-old
        recent.insert(Record(mode:match.mode,rival:match.rival.name,label:match.label,frames:match.frames,highest:match.high[0],delta:rating-old,report:match.report ?? MatchReport()),at:0)
        recent=Array(recent.prefix(18))
    }
}
struct Stroke:Codable {
    var shot:Shot
    var nominated:Int?
    var freeBall:Int?
    var tactic:Tactic? = nil
    var choice:ShotChoice? = nil
    var insight:MasterPlan? = nil
}
struct History:Codable {
    var frame:Frame
    var stroke:Stroke
    var ruling:Ruling
    var report:StrokeReport
}
struct MatchStats:Codable {
    var shots=0
    var scores=0
    var fouls=0
    var centuries=0
    // A golden break is one century, one completed 147 and one conversion.
    var maximums:Int?
    var golds:Int?
    var safetyCount=0
    var middleCount=0
    var bankCount=0
    mutating func add(_ h:History) {
        shots+=1
        if h.ruling.points>0 {scores+=1}
        if h.ruling.penalty>0 {fouls+=1}
        if h.frame.run<100 && h.frame.run+h.ruling.points>=100 {centuries+=1}
        if h.frame.target==7 && h.frame.maximumLive && h.frame.run==140 && h.ruling.points==7 {
            maximums=(maximums ?? 0)+1
        }
        if h.frame.target==8 && h.frame.goldOn && h.frame.run==147 && h.ruling.points==20 {
            golds=(golds ?? 0)+1
        }
        if h.stroke.tactic == .safety {safetyCount+=1}
        if h.stroke.tactic == .middle {middleCount+=1}
        if h.stroke.tactic == .bank {bankCount+=1}
    }
}
final class Match:Codable {
    var mode:GameMode
    var rival:Rival
    var bestOf:Int
    var stage:Int
    var frames=[0,0]
    var high=[0,0]
    var stats=[MatchStats(),MatchStats()]
    var report:MatchReport?
    var frame:Frame
    var memo:History?
    // Per-frame, and only for named opponents. An old save starts its
    // notebook at the next CPU stroke; it never invents a previous intent.
    static let studyLimit=80
    var studies:[History]?
    var pending:Stroke?
    var draft:Shot?
    var draftColor:Int?
    var draftFree:Int?
    var draftTarget:Int?
    var savedCamera:Camera?
    var recorded=false
    var frameCounted:Bool?
    var eventIndex:Int?
    var clock:ShootClock?
    var contest:OpeningLag?
    var lagWinner:Int?
    var blueStarter:Int?
    var unlocked:[String]?
    var canConcede:Bool {
        !isPractice && !done && frame.winner==nil &&
        (mode != .circuit || shotSerial>0 || frames != [0,0] || pending != nil)
    }
    var ratingDelta=0
    var seed:UInt64
    var drill:Drill?
    var lastGrade:Grade?
    var drillShots=0
    var shotSerial=0
    // Present only in a drawn championship. The seed and baseline keep a
    // given frame's opponent stable across suspensions and checkpoint retries.
    var roundSkill:Double?
    var frameStartSerial:Int?
    var drillStart:Frame?
    var offeredReplay=false
    var requestedByCPU:Bool?
    var isPractice:Bool { mode == .practice }
    var done:Bool {frames.max()! > bestOf/2}
    var label:String {
        if let event {return event.title+" · "+event.roundName(stage)}
        return drill?.title ?? Tour.stage(mode,stage)
    }
    var frameIndex:Int {frames[0]+frames[1]+(frame.winner == nil ? 1:0)}
    var cpuTurn:Bool {!isPractice && frame.turn==1 && frame.winner == nil}
    var sequence:UInt64 {seed &+ UInt64(shotSerial) &* 0x9E3779B97F4A7C15}
    init(_ mode:GameMode, _ rival:Rival, _ stage:Int, _ bestOf:Int=1,
         drill:Drill?=nil,seed:UInt64 = UInt64.random(in:1...UInt64.max),roundSkill:Double?=nil,eventIndex:Int?=nil) {
        self.mode=mode;self.rival=rival;self.stage=stage;self.bestOf=bestOf
        self.seed=seed;self.drill=drill;self.roundSkill=roundSkill;self.eventIndex=eventIndex
        frame=Frame(seed:seed)
        resetTable()
    }
    func resetTable() {
        contest=nil;lagWinner=nil;blueStarter=nil;unlocked=nil
        frameCounted=false;draftColor=nil;draftFree=nil;draftTarget=nil;requestedByCPU=nil
        studies=nil
        memo=nil;pending=nil;draft=nil;lastGrade=nil;drillShots=0;offeredReplay=false
        if let roundSkill,let id=rival.proID,let pro=Pro.byID(id) {
            frameStartSerial=shotSerial
            rival.skill=WorldDraw.frameSkill(roundSkill,pro:pro,seed:seed,frame:frames[0]+frames[1])
        }
        if let drill {
            frame=drill.layout(seed:seed)
            drillStart=frame
        } else {
            frame=Frame(first:(frames[0]+frames[1])%2,seed:sequence,special:event?.rule.special)
            clock=frame.special == .shootout ? ShootClock():nil
            if mode == .ladder {
                if stage==0 {
                    for i in 1...15 {frame.balls[i].on=false}
                    frame.target=2; frame.inHand=false
                    frame.balls[0]=Ball(0,V(-0.10,-0.770))
                } else {
                    for i in (stage==1 ? 4:7)...15 {frame.balls[i].on=false}
                }
            }
        }
    }
    func finishFrame() {
        guard let winner=frame.winner,!isPractice,!done,frameCounted != true else {return}
        frameCounted=true
        for i in 0...1 {high[i]=max(high[i],frame.high[i])}
        frames[winner]+=1
    }
    func resolve(_ result:Physics, _ stroke:Stroke) {
        let before=frame
        var ruling=frame.apply(result.report,balls:result.balls,nominated:stroke.nominated,
                               freeBall:stroke.freeBall,direction:stroke.shot.direction)
        if !before.blueDecider,let elapsed=clock?.roll(result.report.time),elapsed,frame.winner==nil,!frame.blueDecider {
            let end=frame.finishClock()
            ruling.message += " · "+end.message
        }
        let history=History(frame:before,stroke:stroke,ruling:ruling,report:result.report)
        if let drill {
            drillShots+=1
            frame.turn=0
            lastGrade=drill.evaluate(history:history,after:frame,count:drillShots)
            if let grade=lastGrade {ruling.message=grade.reason}
        } else {
            stats[before.turn].add(history)
            if before.turn==1 || before.fullyBlocked {
                var recap=report ?? MatchReport()
                recap.observe(history,after:frame)
                report=recap
            }
            high[before.turn]=max(high[before.turn],frame.high[before.turn])
        }
        // Stronger opponents may put the striker back in after a called
        // miss. The referee alone determines if replacement is permitted.
        requestedByCPU=false
        if !isPractice && clock==nil && before.turn==0 && frame.winner==nil && ruling.penalty>0 && rival.skill>=0.43 {
            if ruling.miss && !frame.freeBallAvailable && !Opponent.simplePot(frame) &&
               frame.requestReplay(from:before,restore:true) {
                requestedByCPU=true
                ruling.message += " · 对手要求复位重打"
            } else if Opponent.returnSnooker(frame) && frame.requestReplay(from:before,restore:false) {
                requestedByCPU=true
                ruling.message=ruling.message.replacingOccurrences(of:" · 自由球",with:"")
                ruling.message += " · 对手让你从现位继续打"
            }
        }
        if before.turn==1,rival.proID != nil,stroke.insight != nil {
            if studies==nil {studies=[]}
            studies?.append(history)
            if (studies?.count ?? 0) > Self.studyLimit {studies?.removeFirst()}
        }
        memo=history;memo?.ruling=ruling
        shotSerial+=1
        pending=nil;draft=nil;draftColor=nil;draftFree=nil;draftTarget=nil
        // Keep the player's own sight line for a requested repeat so a
        // previous attempt can be adjusted by hand. No trajectory is solved.
        if requestedByCPU == true && frame.retries>0 {
            draft=stroke.shot
            draftColor=stroke.nominated
        }
        offeredReplay = !isPractice && clock==nil && frame.winner==nil && frame.blackChoice==nil && ruling.penalty>0 && before.turn==1
        if frame.winner != nil {finishFrame()}
    }
    func askAgain(restore:Bool) -> Bool {
        guard offeredReplay,let previous=memo,frame.requestReplay(from:previous.frame,restore:restore) else {return false}
        draft=nil;draftColor=nil;draftFree=nil;draftTarget=nil;offeredReplay=false
        return true
    }
    func retryPractice() {
        guard isPractice,let h=memo else {return}
        frame=h.frame;draft=h.stroke.shot;draftTarget=nil;lastGrade=nil
        memo=nil;pending=nil;drillShots=max(0,drillShots-1)
    }
}
