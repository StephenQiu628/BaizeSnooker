import AppKit

// The photos are unmodified Commons thumbnails. Focus and size refer to a
// 500-unit-wide version of the source, measured from the top left.
final class PortraitBank {
    struct Entry:Decodable {
        let id:Int
        let x,y,side:Double
        let author,license:String
    }
    private let directory:URL
    let records:[Int:Entry]
    private var cache=[Int:NSImage]()

    init(root:URL) {
        directory=root.appendingPathComponent("Players",isDirectory:true)
        let data=try? Data(contentsOf:directory.appendingPathComponent("portraits.json"))
        let all=data.flatMap{try? JSONDecoder().decode([Entry].self,from:$0)} ?? []
        records=Dictionary(all.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
    }
    func image(_ id:Int)->NSImage? {
        if let image=cache[id] {return image}
        guard records[id] != nil,
              let image=NSImage(contentsOf:directory.appendingPathComponent("\(id).jpg")),
              image.size.width>0 && image.size.height>0 else {return nil}
        cache[id]=image
        return image
    }
}

extension Pro {
    var billing:String { seed.map{"第 \($0) 号种子"} ?? "资格赛选手" }
}

extension Overlay {
    func headshot(_ id:Int,_ center:V,_ diameter:Double,ring:NSColor=Ink.line) {
        let r=diameter/2
        let circle=NSBezierPath(ovalIn:rect(center.x-r,center.y-r,diameter,diameter))
        let bank=game.portraits
        if let e=bank.records[id],e.side>0,let image=bank.image(id) {
            NSGraphicsContext.saveGraphicsState()
            circle.addClip()
            let scale=diameter/e.side
            let box=rect(center.x-e.x*scale,center.y-e.y*scale,500*scale,500*scale*image.size.height/image.size.width)
            image.draw(in:box,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,
                       hints:[.interpolation:NSImageInterpolation.high])
            NSGraphicsContext.restoreGraphicsState()
        } else {
            let palette=[0x31465a,0x1c544d,0x6b393f,0x583e60,0x3b4674]
            let tint=id==0 ? Ink.gold:Ink.paper
            dot(center,r,id==0 ? Ink.deep:NSColor.rgb(palette[abs(id)%palette.count]))
            if id==0 {icon("person.fill",center,diameter*0.49,tint)}
            else if let p=Pro.byID(id) {
                let initial=p.id==23 ? "LP":String(p.short.prefix(1))
                if diameter>60 {dot(center,r-6,.clear,tint.a(0.34),1.3)}
                label(initial,center.x,center.y,diameter*0.43,tint,.serif,.center,width:diameter*0.73)
            } else {label("?",center.x,center.y,diameter*0.49,Ink.dim,.medium,.center)}
        }
        ring.setStroke();circle.lineWidth=diameter>65 ? 2:1;circle.stroke()
    }

    func openDraw(from:Page) {
        guard let draw=game.season.draw else {return}
        game.bracketSource=from
        game.drawRound = draw.champion != nil ? 4:min(4,career.round)
        game.switchPage(.bracket)
    }

    func enterChampionship() {
        let g=game
        guard g.active==nil else {return}
        if let m=g.season.journey,!m.done {g.begin(m)}
        else if !career.worldReady {g.start(.ladder)}
        else if career.round==5 {championshipAction("edition",0)}
        else if g.season.draw==nil && !g.season.legacyWorld {
            g.season.drawWorld();g.journal.save();openDraw(from:.road)
        } else {g.start(.world)}
    }

    func championshipAction(_ action:String,_ id:Int) {
        let g=game
        switch action {
        case "backToDraw":g.switchPage(g.playerSource)
        case "returnDraw":g.switchPage(g.bracketSource)
        case "players":
            g.playerSource=g.page
            if let m=g.season.exhibition,!m.done,let opponent=m.rival.proID {g.selectedPro=opponent}
            g.switchPage(.players)
        case "profile":
            guard Pro.byID(id) != nil else {return}
            g.playerSource=g.page;g.selectedPro=id
            g.switchPage(.players)
        case "pickPro":
            if Pro.byID(id) != nil {g.selectedPro=id}
        case "proGroup":
            g.selectedPro=(g.selectedPro-1)%16+1+(id==1 ? 16:0)
        case "challenge":
            guard g.page == .players,g.active==nil else {return}
            if let m=g.season.exhibition,!m.done,m.rival.proID != g.selectedPro {
                g.switchPage(.newChallenge)
            } else {g.begin(g.season.challenge(g.selectedPro))}
        case "switchPro":
            guard g.page == .newChallenge,g.active==nil else {return}
            g.season.exhibition=nil
            g.begin(g.season.challenge(g.selectedPro))
        case "otherPro":
            g.playerSource = .home;g.selectedPro=g.active?.rival.proID ?? 16
            g.exit(to:.players)
        case "draw":
            if g.page == .table {g.remember()}
            openDraw(from:g.page)
        case "drawRound":
            if (0..<5).contains(id) {g.drawRound=id}
        case "edition":
            guard g.active==nil else {return}
            g.nextFull=career.full
            g.switchPage(.newWorld)
        case "nextFormat":g.nextFull=(id==1)
        case "redraw":
            guard g.page == .newWorld,g.active==nil else {return}
            g.season.career.full=g.nextFull
            g.season.redrawWorld();g.journal.save()
            openDraw(from:.road)
        default:break
        }
    }

    func formText(_ value:Double)->(String,String,NSColor) {
        switch value {
        case 0.043...:return ("火热","arrow.up.right",Ink.green)
        case 0.016...:return ("不错","arrow.up.right",Ink.green)
        case ...(-0.043):return ("低迷","arrow.down.right",Ink.warn)
        case ...(-0.016):return ("偏冷","arrow.down.right",Ink.warn)
        default:return ("平稳","arrow.right",Ink.muted)
        }
    }
    func formIndicator(_ delta:Double,_ x:Double,_ y:Double) {
        let (text,symbol,ink)=formText(delta)
        icon(symbol,V(x+6,y),15,ink)
        label(text,x+21,y,15,ink,.semibold)
    }

    func playerLibrary() {
        guard let selected=Pro.byID(game.selectedPro) else {return}
        heading("名将约战",trailing:"2026 世锦赛  ·  32 人球员库")
        if game.active==nil {
            button("tactics",rect(centerX-185,head+10,171,43),"攻守推演","arrow.triangle.branch",.secondary,size:15)
            button("example",rect(centerX-4,head+10,189,43),game.preparingExample ? "正在推演…":"147 满分示范",
                   "play.rectangle",.secondary,size:15,enabled:!game.preparingExample)
        }
        let x=leading,y=head+101,columns=614.0
        let group=(selected.id-1)/16
        for i in 0...1 {
            button("proGroup.\(i)",rect(x+Double(i)*313,y,301,42),i==0 ? "种子球员  ·  16":"资格赛选手  ·  16",nil,group==i ? .chosen:.secondary,size:15)
        }
        for i in 0..<16 {
            let p=Pro.all[group*16+i],a="pickPro.\(p.id)"
            let box=rect(x+Double(i/8)*313,y+58+Double(i%8)*60,301,55)
            let chosen=selected.id==p.id
            let tint=chosen ? Ink.gold:Ink.paper
            if chosen || hover==a || keyboard==a {
                card(box,chosen ? Ink.gold.a(0.11):Ink.paper.a(0.058),9,chosen ? Ink.gold.a(0.50):nil)
            }
            let left=box.minX,cy=box.midY
            if let seed=p.seed {label("\(seed)",left+20,cy,13,chosen ? Ink.gold:Ink.dim,.number,.center)}
            let col=left+(p.seed==nil ? 32:58)
            headshot(p.id,V(col,cy),42,ring:chosen ? Ink.gold:Ink.line)
            label(p.short,col+32,cy,17,tint,.semibold,width:92)
            label(p.signature,box.maxX-11,cy,13.5,chosen ? Ink.gold:Ink.dim,.medium,.right,width:107)
            tag(a,box,p.name)
        }
        let right=x+columns+54,width=span-columns-54,center=right+width/2
        stroke(right-27,y+3,0,530)
        headshot(selected.id,V(center,y+74),142,ring:Ink.gold.a(0.65))
        label(selected.name,center,y+178,29,Ink.paper,.serif,.center,width:width)
        label(selected.english,center,y+209,17,Ink.muted,.brand,.center,width:width)
        label(selected.region+"    ·    "+selected.billing,center,y+240,15,Ink.muted,.medium,.center)
        stroke(right,y+267,width,0)
        label(selected.signature,right,y+298,19,Ink.gold,.semibold)
        label(selected.style.title,right+width,y+298,14,Ink.muted,.medium,.right)
        lines(selected.summary,rect(right,y+321,width,83),15,Ink.paper)
        let m=game.season.exhibition
        let same=m?.done==false && m?.rival.proID==selected.id
        let locked=game.active != nil
        var info=same ? "已保存  ·  \(game.playerName) \(m!.frame.scores[0]) – \(m!.frame.scores[1]) \(selected.short)":"单局决胜  ·  不影响排名和世锦赛"
        if let draw=game.season.draw {
            let last=(0..<5).last{r in draw.rounds[r].contains{$0.ids.contains(selected.id)}}
            if let r=last,let tie=draw.rounds[r].first(where:{$0.ids.contains(selected.id)}) {
                let round=Tour.rounds[r]
                let status=tie.winner==selected.id ? (r==4 ? "冠军":"晋级"):(tie.done ? "止步":(tie.started ? "进行中":"待赛"))
                label("本届  ·  \(round)  \(status)",right,y+409,14,Ink.paper,.medium)
                formIndicator(draw.form(selected.id,round:r),right+width-57,y+409)
            } else {label("本届由你替补出场",right,y+409,14,Ink.dim,.medium)}
        }
        else {
            let stability=selected.volatility<0.05 ? "稳定":selected.volatility<0.065 ? "略有起伏":"波动较大"
            label("约战难度   "+Rival(selected).level,right,y+409,14,Ink.muted,.medium)
            label("大赛状态   "+stability,right+width,y+409,14,Ink.muted,.medium,.right)
        }
        if locked {info="返回签表可继续当前比赛"}
        label(info,center,y+449,14,Ink.muted,.medium,.center,width:width)
        button(locked ? "backToDraw":"challenge",rect(right+25,y+471,width-50,51),
               locked ? "返回签表":(same ? "继续约战":"约战"+selected.short),locked ? "chevron.left":"play.fill",.primary,size:18)
        if let item=game.portraits.records[selected.id] {
            label("摄影  \(item.author)    ·    \(item.license)",center,y+544,11.5,Ink.dim,.regular,.center,width:width)
        }
    }
}

extension Overlay {
    func chooseFormat(_ x:Double,_ y:Double,_ width:Double,full:Bool,new:Bool=false) {
        let action=new ? "nextFormat":"format"
        for i in 0...1 {
            let box=rect(x+Double(i)*(width+12)/2,y,(width-12)/2,44)
            button("\(action).\(i)",box,i==0 ? "快速赛制":"完整长局制",nil,full==(i==1) ? .chosen:.secondary,size:15)
        }
        let total=full ? Tour.complete:Tour.compact
        label(total.map(String.init).joined(separator:"  /  ")+"  局，过半获胜",x,y+70,14,Ink.muted)
    }

    func journey() {
        let season=game.season,draw=season.draw
        let current=season.journey.flatMap{$0.done ? nil:$0}
        let champ=career.joined && career.round==5
        let world=current.map{$0.mode == .world} ?? career.worldReady
        let i=current?.stage ?? (world ? min(career.round,4):min(career.qualified,2))
        let legacy=season.legacyWorld
        let full=draw?.full ?? career.full
        let total=full ? Tour.complete:Tour.compact
        let x=leading,y=head+106,col=490.0
        heading("大师之路",trailing:"世锦赛冠军  \(career.titles)  次")
        label("晋级路线",x,y+14,21,Ink.paper,.semibold)
        label(career.joined ? "第 \(career.entries) 届":(world ? "排名直通":"三场资格挑战"),x+col,y+14,14,Ink.muted,.medium,.right)
        var line=y+69
        for idx in 0..<8 {
            if idx==3 {
                stroke(x,line-19,col,0)
                label(legacy ? "世界锦标赛  ·  旧版存档":"世界锦标赛  ·  2026 阵容",x,line+7,15,Ink.gold,.semibold)
                line+=48
            }
            let prelim=idx<3
            let r=prelim ? idx:idx-3
            let focused = !champ && idx==(world ? 3+i:i)
            let won=prelim ? r<career.qualified:r<career.round
            let skipped=prelim && !won && world
            let color=focused ? Ink.gold:won ? Ink.paper:Ink.muted
            let box=rect(x-6,line-22,col+12,46)
            let tie=prelim ? nil:draw?.playerTie(r)
            let pro=prelim ? nil:draw?.opponent(r)
            if focused {card(box,Ink.gold.a(0.12),8)}
            let symbol=won ? "checkmark.circle.fill":skipped ? "forward.end":focused ? "arrow.right":"circle"
            icon(symbol,V(x+16,line),16,won ? Ink.green:(focused ? Ink.gold:Ink.dim))
            label(prelim ? Tour.qualifyingNames[r]:Tour.rounds[r],x+43,line,16,color,.medium,width:115)
            var name=draw==nil ? "抽签后确定":"待晋级"
            if prelim {name=Tour.qualifiers[r].name}
            else if let pro {name=pro.short;headshot(pro.id,V(x+186,line),32)}
            else if legacy {name=Tour.world[r].name}
            else if draw?.eliminated==true {name="—"}
            label(name,pro==nil ? x+172:x+214,line,16,color,.medium,width:116)
            var info=skipped ? "直通":prelim ? "单局":Tour.format(total[r])
            if let tie,tie.started,let k=tie.ids.firstIndex(of:0) {
                info="\(tie.frames[k]) – \(tie.frames[1-k])"
            }
            label(info,x+col-10,line,15,color,.medium,.right)
            line+=56
        }
        let xx=x+col+81,width=span-col-81
        stroke(xx-41,y,0,544)
        if let draw {
            let opponent=draw.opponent(i)
            let title=champ ? "世界冠军":(draw.eliminated ? "止步"+Tour.rounds[i]:"世锦赛  ·  "+Tour.rounds[i])
            label(title,xx,y+14,23,Ink.paper,.semibold)
            label(Tour.format(total[i]),xx+width,y+14,15,Ink.muted,.medium,.right)
            if let p=opponent {
                let box=rect(xx,y+55,width,124)
                let how="profile.\(p.id)"
                if hover==how {card(box,Ink.paper.a(0.05),10)}
                headshot(p.id,V(xx+59,y+116),108,ring:Ink.gold.a(0.68))
                label(p.name,xx+141,y+81,29,Ink.paper,.serif,width:width-171)
                label(p.billing+"   ·   "+p.signature,xx+142,y+122,16,Ink.gold,.semibold)
                label("本轮状态",xx+142,y+155,14,Ink.muted,.medium)
                formIndicator(draw.form(p.id,round:i),xx+217,y+155)
                icon("chevron.right",V(xx+width-12,y+115),15,Ink.dim)
                tag(how,box,p.name+"的资料")
                lines(p.summary,rect(xx,y+206,width,72),16)
            }
            stroke(xx,y+292,width,0)
            if let m=current {
                label("局分  \(m.frames[0]) – \(m.frames[1])       本局  \(m.frame.scores[0]) – \(m.frame.scores[1])",xx,y+332,19,Ink.gold,.semibold)
            } else if let winner=draw.champion {
                let name=Pro.byID(winner)?.name ?? game.playerName
                icon("trophy.fill",V(xx+13,y+332),22,Ink.gold)
                label("本届冠军    "+name,xx+39,y+332,19,Ink.gold,.semibold,width:width-40)
            } else {
                label((full ? "完整长局制":"快速赛制")+"    ·    每局自动保存",xx,y+332,16,Ink.paper,.medium)
            }
            let copy=champ ? "你已连过五轮，新的签表和球员状态将在下一届生成。":
                draw.eliminated ? "可以从这一轮重试，保留本轮对手和其他球桌的赛果，也可以重新抽签。":"打开签表查看其他球桌的局分和下一轮可能遇到的选手。"
            lines(copy,rect(xx,y+361,width,61),15)
            if !champ {button("edition",rect(xx-9,y+420,157,40),"重新开一届","arrow.triangle.2.circlepath",.link,size:14)}
            let primary=champ ? "下一届":draw.eliminated ? "重试本轮":current==nil ? "开始比赛":"继续比赛"
            button("journey",rect(xx,y+486,241,54),primary,"play.fill",.primary,size:18)
            button("draw",rect(xx+259,y+486,width-259,54),"查看签表","list.bullet",.secondary,size:17)
        } else {
            if world && !legacy {
                label("世锦赛正赛",xx,y+14,23,Ink.paper,.semibold)
                for (k,id) in [16,12,8,2].enumerated() {
                    headshot(id,V(xx+56+Double(k)*86,y+112),108,ring:Ink.stage)
                }
                label("32 人",xx+width,y+114,23,Ink.gold,.semibold,.right)
                label("16 名种子  ·  16 个资格席位",xx,y+215,19,Ink.gold,.semibold)
                lines("你将随机替补一位资格赛选手。每届重新抽签，其他球桌会随你的比赛逐局推进。",rect(xx,y+244,width,65),16)
            } else {
                label(world ? "世锦赛  ·  \(Tour.rounds[i])":Tour.qualifyingNames[i],xx,y+14,22,Ink.paper,.semibold)
                label(world ? Tour.format(total[i]):"单局决胜",xx+width,y+14,15,Ink.muted,.medium,.right)
                rival(current?.rival ?? (world ? Tour.world[i]:Tour.qualifiers[i]),xx,y+88,width)
                let text=current.map{"局分  \($0.frames[0]) – \($0.frames[1])     当前比分  \($0.frame.scores[0]) – \($0.frame.scores[1])"} ??
                    (legacy ? "可继续本届比赛，也可换到 2026 阵容。":"通过三场挑战或进入本地前 16 名，即可参加正赛。")
                label(text,xx,y+265,15,Ink.muted,.medium,width:width)
            }
            if legacy {
                stroke(xx,y+316,width,0)
                lines("这届沿用旧版对手和比分。换届后启用真实球员库和随机签表，已获冠军保留。",rect(xx,y+364,width,78),16)
            } else {
                label("正赛赛制",xx,y+326,15,Ink.paper,.semibold)
                chooseFormat(xx,y+353,width,full:full)
            }
            let primary=current != nil ? "继续比赛":legacy ? "继续本届":world ? "抽取对手":"开始挑战"
            button("journey",rect(xx,y+486,238,54),primary,world && !legacy ? "shuffle":"play.fill",.primary,size:18)
            if !world || legacy {
                button("edition",rect(xx+256,y+486,width-256,54),legacy ? "切换到 2026":"直接参加世锦赛","trophy",.secondary,size:16)
            } else {button("players",rect(xx+256,y+486,width-256,54),"球员库","person.2.fill",.secondary,size:16)}
        }
    }

    func confirmTournamentAction() {
        let challenge=game.page == .newChallenge
        let fresh = !career.joined && game.season.journey?.done != false
        let x=centerX-260,y=centerY-(challenge ? 151:207),width=520.0
        shadeMenu()
        card(rect(x-42,y-40,width+84,challenge ? 381:494),Ink.panel,18,Ink.line)
        let title=challenge ? "更换约战对手？":fresh ? "直接参加世锦赛？":"开启新一届世锦赛？"
        label(title,x,y+18,28,Ink.paper,.serif)
        if challenge {
            let old=game.season.exhibition?.rival.name ?? ""
            let newName=Pro.byID(game.selectedPro)?.name ?? ""
            lines("你与\(old)的约战尚未结束。选择\(newName)后，当前约战将被替换。排名赛和大师之路进度都会保留。",rect(x,y+84,width,128),17)
        } else {
            let text:String
            if fresh {text="你将直接进入 2026 年阵容的 32 强正赛，随机占一个资格赛席位。这样可以跳过资格挑战，不会获得排名积分。"}
            else if career.round==5 {text="将重新抽签并生成新的球员状态。本届签表会被替换，已获冠军与生涯战绩保留。"}
            else {text="当前大师之路的对局和签表将被替换。新一届从 32 强开始，排名积分、已获冠军和生涯战绩保留。"}
            lines(text,rect(x,y+65,width,119),17,Ink.muted,7)
            label("正赛赛制",x,y+187,16,Ink.paper,.semibold)
            chooseFormat(x,y+216,width,full:game.nextFull,new:true)
        }
        let row=y+(challenge ? 234:347)
        button("back",rect(x,row,232,53),"取消","chevron.left")
        button(challenge ? "switchPro":"redraw",rect(x+250,row,width-250,53),challenge ? "更换并开球":"确认抽签",challenge ? "play.fill":"shuffle",
               challenge || (!fresh && career.round<5) ? .destructive:.primary,size:17)
    }
}
