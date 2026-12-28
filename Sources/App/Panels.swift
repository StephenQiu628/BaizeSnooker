import AppKit

extension Overlay {
    func preferences() {
        heading("比赛设置")
        label("仅保存在本机",w-leading-262,head+32,14,Ink.muted,.medium,.right)
        button("localName",rect(w-leading-244,head+11,244,42),game.referee.homeName ?? "设置球手姓名","pencil",.small,size:15)
        let op=game.settings
        let x=leading, xx=x+521.0, ww=span-521
        let specs:[(String,String,String,[String],Int)]=[
            ("引导线","G 随时开关。走位预测会显示首撞及后续路线。","guide",["关闭","仅瞄准","走位预测"],op.guides.rawValue),
            ("比赛解球引导","被做斯诺克时，默认只画到白球第一次碰库。练习不受影响。","escapeGuide",["隐藏","到第一库","跟随引导线"],op.escapeMode.rawValue),
            ("球台小地图","显示全台球位，点击地图可以转向。","mini",["关闭","开启"],op.minimap ? 1:0),
            ("出杆后镜头","自动切换会先保留击球画面，再切到全台。","cut",["保持视角","自动切换"],op.automaticCut ? 1:0),
            ("白球标记","白球上的红点随旋转移动，便于练习杆法。","mark",["纯白","显示红点"],op.markedWhite ? 1:0),
            ("瞄准灵敏度","按住 Shift 拖动可微调方向和机位高度。","sens",["细腻","标准","快速"],op.sensitivity==1 ? 1:(op.sensitivity<1 ? 0:2)),
            ("击球视角高度","进入对局时使用此高度，左键拖动可临时调整。","eye",["贴杆","标准","抬高"],op.elevation<0.26 ? 0:(op.elevation>0.40 ? 2:1)),
            ("上下拖动方向","仅影响击球视角。右键下拉始终是蓄力。","vertical",["下拖抬高，上拖降低","上拖抬高，下拖降低"],op.raisesOnDownDrag ? 0:1),
            ("现场音效","观众会为难球、精彩攻防和关键得分鼓掌。","sound",[],0),
            ("裁判报分","英语播报单杆分、犯规、罚分、自由球及局末结果。","referee",["关闭","仅比赛","比赛和练习"],op.refereeMode.rawValue),
            ("对手出杆速度","只改变播放速度，计算结果不受影响。","rate",["原速","1.75 倍","3 倍"],op.speedAI==1 ? 0:(op.speedAI==1.75 ? 1:2))]
        let spacing=55.0
        let firstY=progressBar.minY-5-Double(specs.firstIndex{$0.2=="sound"} ?? 8)*spacing
        for (i,row) in specs.enumerated() {
            let y=firstY+Double(i)*spacing
            label(row.0,x,y+10,18,Ink.paper,.semibold)
            label(row.1,x,y+35,14,Ink.muted,.regular,width:482)
            if row.2=="sound" {
                let pb=progressBar
                let v=op.soundLevel
                card(rect(pb.minX,pb.midY-4,pb.width,8),Ink.line,4)
                card(rect(pb.minX,pb.midY-4,max(1,pb.width*v),8),Ink.gold,4)
                dot(V(pb.minX+v*pb.width,pb.midY),8,Ink.paper)
                tag("sound",pb,"现场音量",false)
                button("mute",rect(xx+287,y+4,102,39),v==0 ? "静音":powerText(v),
                       v>0 ? "speaker.wave.2":"speaker.slash",.secondary,size:14)
                button("crowd",rect(xx+399,y+4,ww-399,39),op.crowdEnabled ? "掌声  开":"掌声  关",
                       "hands.clap",op.crowdEnabled ? .chosen:.secondary,size:14)
            } else {
                let width=(ww+10)/Double(row.3.count)-10
                for (j,s) in row.3.enumerated() {
                    button(row.2+".\(j)",rect(xx+Double(j)*(width+10),y+3,width,41),s,nil,
                           j==row.4 ? .chosen:.secondary,size:15)
                }
            }
            if i<specs.count-1 {stroke(x,y+50,span,0,Ink.line.a(0.11))}
        }
    }
    func instructions() {
        heading("操作指南",trailing:"Esc  返回")
        let x=leading,top=head+118
        let rows=[
            ("左键拖动",game.settings.raisesOnDownDrag ? "左右瞄准，下拖抬高机位，上拖降低":"左右瞄准，上拖抬高机位，下拖降低"),
            ("方向键 ← →","水平微调，按住可连续转动"),
            ("Shift","拖动微调方向和高度，配合方向键精瞄"),
            ("Tab  /  Shift + Tab","按进球难度切换目标，Shift 反向。Z 放大"),
            ("滚轮  /  ↑ ↓","调整力度，也可直接拖动力度条"),
            ("W A S D  /  X","调整白球击点  /  恢复中杆"),
            ("空格  /  右键","按设定力度出杆，或右键下拉后松开"),
            ("C  /  G  /  M","切换视角  /  引导线  /  小地图"),
            ("B  /  数字 2–7","摆放白球  /  指定彩球或自由球"),
            ("H  /  R  /  V","练习参考杆法  /  重打  /  上一杆回放"),
            ("Esc  /  空格","暂停比赛  /  球在动时跳过本杆")]
        label("键鼠与触控板",x,top+12,22,Ink.gold,.semibold)
        for (i,p) in rows.enumerated() {
            let y=top+65+Double(i)*43
            label(p.0,x,y,15,Ink.paper,.semibold,width:142)
            label(p.1,x+159,y,15,Ink.muted,.medium,width:340)
        }
        let xx=x+559,width=span-559
        stroke(xx-31,top,0,535)
        label("第一杆怎么打",xx,top+12,22,Ink.gold,.semibold)
        lines("在单人练习里选直线入门，第一杆已对准。直接按空格出杆。切到俯视图后，点球台可以快速瞄准，按住 Shift 拖动会更精细。",rect(xx,top+48,width,90))
        label("看懂球路",xx,top+157,19,Ink.paper,.semibold)
        lines("每杆后先朝向较容易进袋的球，切角由你微调。金线表示目标球路线，白色虚线表示白球走位。比赛解球默认只画到第一库。",rect(xx,top+181,width,96))
        label("红彩交替，最后清彩",xx,top+289,19,Ink.paper,.semibold)
        for i in 1...7 {
            let cx=xx+21+Double(i-1)*(width-45)/6
            orb(V(cx,top+336),11,Ink.balls[i])
            label("\(i)",cx,top+364,14,Ink.muted,.number,.center)
        }
        lines("打进红球后选一颗彩球，彩球进袋后复位。最后一颗红球之后还可打一颗彩球，再从黄到黑依次清台。白球落袋回到 D 区，犯规对方获 4 至 7 分，末黑平分则重摆。",rect(xx,top+398,width,122))
    }
    func intermission() {
        let cx=centerX,cy=centerY
        let m=match, f=m.frame
        fade(area,[Ink.deep.a(0.84),Ink.deep.a(0.62),Ink.deep.a(0.85)],vertical:true)
        func panel(_ height:Double,_ width:Double=544){
            card(rect(cx-width/2,cy-height/2,width,height),Ink.stage.a(0.973),17,Ink.paper.a(0.17))
        }
        switch game.page {
        case .paused:
            panel(548)
            label("暂停",cx,cy-217,32,Ink.paper,.serif,.center)
            label(m.label + (m.isPractice ? "":"   ·   \(game.playerName) \(f.scores[0]) – \(f.scores[1]) \(m.rival.name)"),cx,cy-167,16,Ink.muted,.medium,.center,width:498)
            let x=cx-200
            button("unpause",rect(x,cy-120,400,52),"继续对局","play.fill",.primary,size:18)
            button("settings",rect(x,cy-52,192,49),"比赛设置","gearshape")
            button("help",rect(cx+8,cy-52,192,49),"操作指南","keyboard")
            if m.isPractice {
                button("restart",rect(x,cy+10,192,49),"重置练习","arrow.counterclockwise")
                button("lessons",rect(cx+8,cy+10,192,49),"选择项目","list.bullet")
            } else {
                button("replay",rect(x,cy+10,192,49),"上一杆回放","play.rectangle",.secondary,enabled:game.canReplay)
                button("surrender",rect(cx+8,cy+10,192,49),m.canConcede ? "认输本局":"开球后可认输","flag",.destructive,enabled:m.canConcede)
            }
            if game.canStudy {
                button("study",rect(x,cy+82,192,51),"大师思路  T","book")
                button("home",rect(cx+8,cy+82,192,51),"保存并退出","house")
            } else {button("home",rect(x,cy+82,400,51),"保存并返回主菜单","house")}
            if m.isPractice {label("各模式分别存档。",cx,cy+189,15,Ink.muted,.regular,.center)}
            else if m.mode == .world && game.season.draw != nil {
                button("report",rect(x,cy+163,192,46),"对手表现","chart.bar.xaxis",.link)
                button("draw",rect(cx+8,cy+163,192,46),"世锦赛签表","list.bullet",.link)
            }
            else if m.mode == .circuit {
                button("report",rect(x,cy+163,192,46),"对手表现","chart.bar.xaxis",.link)
                button("tour.view",rect(cx+8,cy+163,192,46),"赛季签表","list.bullet",.link)
            }
            else {button("report",rect(cx-116,cy+163,232,46),"对手表现","chart.bar.xaxis",.link)}
        case .warning:
            panel(328)
            label("认输本局？",cx,cy-98,28,Ink.paper,.semibold,.center)
            let lost=m.frames[1]+1>m.bestOf/2
            let sentence=m.mode == .circuit ? (lost ? "对手将赢下这场比赛。本站随后结算，无法重赛。":"此局判负，系列赛继续。"):m.mode == .exhibition ? "本次约战结束，不影响排名或世锦赛进度。":m.mode == .ranking ? "本场记为失利，积分按赛前显示的规则结算。":(m.frames[1]+1>m.bestOf/2 ? "本场结束，仍可从当前轮次重试。":"对方获得这一局，进入下一局。")
            label(sentence,cx,cy-25,16,Ink.muted,.medium,.center,width:469)
            button("cancel",rect(cx-209,cy+49,195,52),"继续比赛",nil,.primary)
            button("concede",rect(cx+14,cy+49,195,52),"认输本局",nil,.destructive)
        case .decision:
            panel(340)
            let blue=m.frame.blueDecider
            let id=blue ? "blue.":"black."
            label(blue ? "蓝球决胜":"决胜黑球",cx,cy-108,30,Ink.paper,.serif,.center)
            label(blue ? "双方同分，你赢得了比球，可以选择先手。":"双方同分，你抽到了选择权。",cx,cy-34,17,Ink.muted,.medium,.center)
            label(blue ? "从 D 区直接打进蓝球，双方每轮各有一次机会。":"重新摆放黑球，白球从 D 区开始。",cx,cy+1,15,Ink.muted,.regular,.center)
            button(id+"0",rect(cx-210,cy+63,198,52),"我先打",nil,.primary)
            button(id+"1",rect(cx+12,cy+63,198,52),"对手先打")
        case .drillEnd:
            guard let grade=m.lastGrade,let d=m.drill else {return}
            panel(434,580)
            circledIcon(V(cx,cy-161),23,grade.passed ? "checkmark":"arrow.counterclockwise",grade.passed ? Ink.green:Ink.gold)
            label(grade.passed ? d.title+"完成":"再试一杆",cx,cy-102,29,Ink.paper,.serif,.center)
            label(grade.reason,cx,cy-47,17,Ink.muted,.medium,.center,width:519)
            let memo=m.memo
            let first=memo?.report.first.first.map{Table.names[Table.value($0)]} ?? "未碰球"
            let force=memo.map{powerText($0.stroke.shot.power)} ?? "—"
            let report=memo?.report
            let railInfo=d.isEscape ? "白球首碰前吃库  \(report?.railsBeforeContact ?? report?.rails.count ?? 0) 次"
                                   : "碰库  \(report?.rails.count ?? 0) 次"
            label("首碰  \(first)     ·     力度  \(force)     ·     "+railInfo,cx,cy+2,14,Ink.gold,.medium,.center)
            let next=grade.passed && d.index<Drill.allCases.count-1
            button(next ? "nextDrill":"undo",rect(cx-235,cy+55,222,51),next ? "下一项练习":"重打这一杆  R",next ? "arrow.right":"arrow.counterclockwise",.primary)
            button("replay",rect(cx+12,cy+55,222,51),"回放  V","play.rectangle")
            button("lessons",rect(cx-234,cy+123,222,48),"返回练习场","list.bullet",.link)
            if next {button("undo",rect(cx+12,cy+123,222,48),"再练一次  R","arrow.counterclockwise",.link)}
            else {button("restart",rect(cx+12,cy+123,222,48),"重新摆台","arrow.triangle.2.circlepath",.link)}
        case .frameEnd:
            let win=f.winner==0
            let champ=win && m.mode == .world && m.done && m.stage==4
            let crown=m.mode == .circuit && m.done && win && game.season.circuit?.champion==0
            let title=crown ? "本站冠军":champ ? "世界冠军":(win ? (m.done ? "比赛胜利":"拿下本局"):(m.done ? "比赛结束":"本局失利"))
            panel(567,618)
            if champ || crown {icon("trophy.fill",V(cx-114,cy-218),32,Ink.gold)}
            label(title,cx,cy-221,36,win ? Ink.gold:Ink.paper,.serif,.center)
            label(m.label+"  ·  "+Tour.format(m.bestOf),cx,cy-173,16,Ink.muted,.medium,.center)
            label(game.playerName,cx-173,cy-104,19,Ink.paper,.semibold,.center,width:141)
            if let id=m.rival.proID,let p=Pro.byID(id) {
                headshot(id,V(cx+131,cy-104),40)
                label(p.short,cx+161,cy-104,18,Ink.paper,.semibold,width:101)
            } else {label(m.rival.name,cx+173,cy-104,19,Ink.paper,.semibold,.center)}
            label("\(f.scores[0])  –  \(f.scores[1])",cx,cy-107,35,Ink.paper,.number,.center)
            let frameScore=f.blueDecider ? "蓝球决胜  \(f.bluePots[0])  –  \(f.bluePots[1])":"局分  \(m.frames[0])  –  \(m.frames[1])"
            label(frameScore,cx,cy-64,15,Ink.muted,.number,.center)
            stroke(cx-241,cy-28,482,0)
            let rows=[("全场最高单杆",m.high),("得分杆数",m.stats.map{$0.scores}),("犯规次数",m.stats.map{$0.fouls})]
            for (i,row) in rows.enumerated(){
                let y=cy+1+Double(i)*32
                label(row.0,cx,y,15,Ink.muted,.medium,.center)
                label("\(row.1[0])",cx-173,y,17,Ink.paper,.number,.center)
                label("\(row.1[1])",cx+173,y,17,Ink.paper,.number,.center)
            }
            var detail="下一局由\(m.frameIndex%2==0 ? "你":"对方")开球"
            if m.done {
                if m.mode == .circuit,let c=game.season.circuit {
                    if let result=c.settlement {
                        detail=result.place+"   ·   到账 "+sterling(result.prize)+"    ·    余额 "+sterling(c.wallet)
                    } else if let next=c.playerMatch {
                        detail="晋级"+c.event.roundName(next.stage)+"    ·    下一场对阵 "+next.opponent.name
                    }
                }
                else if m.mode == .ranking {detail="积分 \(signed(m.ratingDelta))    ·    \(career.rating) 分    ·    本地排名 #\(career.rank)"}
                else if m.mode == .exhibition {detail="名将约战  ·  不影响排名与世锦赛进度"}
                else if champ {detail="第 \(career.titles) 次捧起冠军奖杯"}
                else if win {detail="已晋级  ·  "+career.stageLabel}
                else {detail="本轮进度已保留，可以再次挑战"}
            }
            if let titles=m.unlocked,!titles.isEmpty {
                label("解锁成就   ·   "+titles.joined(separator:"   /   "),cx,cy+94,14,Ink.green,.semibold,.center,width:502)
            } else if m.mode == .circuit && (m.stats[0].maximums ?? 0)>0 {
                label((m.stats[0].golds ?? 0)>0 ? "167  ·  金球满分":"147  ·  满分杆",cx,cy+94,13,Ink.green,.semibold,.center)
            }
            label(detail,cx,cy+119,16,Ink.gold,.semibold,.center,width:527)
            let primary=m.mode == .circuit && m.done ? "返回赛季":m.mode == .exhibition ? "再战一局":m.done ? (m.mode == .ranking ? "下一站":champ ? "回到大师之路":win ? "查看下一轮":"重新挑战"):"下一局"
            button("nextRound",rect(cx-239,cy+156,230,51),primary,"arrow.right",.primary)
            if m.mode == .circuit {
                button("tour.view",rect(cx+9,cy+156,230,51),"查看签表","list.bullet")
            } else if m.mode == .world && game.season.draw != nil {
                button("draw",rect(cx+9,cy+156,230,51),"查看签表","list.bullet")
            } else if m.mode == .exhibition {
                button("otherPro",rect(cx+9,cy+156,230,51),"返回球员库","person.2.fill")
            } else {button("home",rect(cx+9,cy+156,230,51),"返回主菜单","house")}
            if game.canStudy {
                button("report",rect(cx-242,cy+218,152,40),"对手表现","chart.bar.xaxis",.link,size:14)
                button("study",rect(cx-80,cy+218,160,40),"大师思路  T","book",.link,size:14)
                button("replay",rect(cx+84,cy+218,160,40),"上一杆回放  V","play.rectangle",.link,size:14,enabled:game.canReplay)
            } else {
                button("report",rect(cx-236,cy+218,223,40),"对手表现","chart.bar.xaxis",.link,size:14)
                button("replay",rect(cx+9,cy+218,230,40),"上一杆回放  V","play.rectangle",.link,size:14,enabled:game.canReplay)
            }
        default:break
        }
    }
}
