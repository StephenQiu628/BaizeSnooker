import Foundation

/// Permanent IDs in the player's cabinet. Finishes are cosmetic and never feed Shot or Physics.
struct CueDesign: Equatable {
    let id:Int
    let name:String
    let title:String
    let materials:String
    let price:Int

    static let all:[CueDesign] = [
        CueDesign(id:0,name:"琥珀",title:"Amber",materials:"白蜡木  ·  英国胡桃木  ·  黄铜双环",price:0),
        CueDesign(id:1,name:"赤霞",title:"Claret",materials:"红酸枝  ·  玫瑰金卷藤  ·  石榴石",price:2_000),
        CueDesign(id:2,name:"霜月",title:"Moonrise",materials:"鸟眼枫  ·  靛蓝卷纹枫  ·  白蝶贝星月",price:6_000),
        CueDesign(id:3,name:"翠羽",title:"Malachite",materials:"黑檀  ·  孔雀石银杏叶  ·  金丝嵌线",price:12_000),
        CueDesign(id:4,name:"夜航",title:"Midnight",materials:"碳纤维  ·  靛蓝漆  ·  拉丝钛金属",price:25_000),
        CueDesign(id:5,name:"紫宸",title:"Amethyst",materials:"紫心木  ·  鲍鱼贝花钿  ·  铂金饰环",price:50_000),
        CueDesign(id:6,name:"龙章",title:"Imperial Dragon",materials:"陈年白蜡木  ·  黑檀  ·  金蒔绘云龙纹",price:100_000)
    ]
    static func find(_ id:Int)->CueDesign? { all.first { $0.id==id } }
}

struct CueCollection: Codable, Equatable {
    private(set) var owned:[Int] = [0]
    private(set) var equipped = 0

    var current:CueDesign { CueDesign.find(equipped) ?? CueDesign.all[0] }
    func owns(_ id:Int)->Bool { owned.contains(id) }
    var isValid:Bool {
        owns(0) && owns(equipped) && owned.count <= CueDesign.all.count &&
        Set(owned).count == owned.count && owned.allSatisfy { CueDesign.find($0) != nil }
    }
    @discardableResult mutating func equip(_ id:Int)->Bool {
        guard owns(id),CueDesign.find(id) != nil else { return false }
        equipped=id
        return true
    }
    /// The wallet is debited once, only for a valid unowned design. A failed
    /// debit leaves the collection untouched. The caller then saves both together.
    @discardableResult mutating func purchase(_ id:Int,spend:(Int)->Bool)->Bool {
        guard let cue=CueDesign.find(id),cue.price>0,!owns(id),spend(cue.price) else {return false}
        owned.append(id)
        equipped=id
        return true
    }
}
