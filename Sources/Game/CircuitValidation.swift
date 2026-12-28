import Foundation

extension CareerCircuit {
    /// Check shape and IDs *before* indexing into a decoded bracket. Validate
    /// events oldest first so a bad past draw can never be used to seed a
    /// later one. Historical scores are facts; do not rerun the AI model.
    func validate() -> Bool {
        guard (1900...9_998).contains(firstYear), (firstYear...9_999).contains(year),
              Self.calendar.indices.contains(eventIndex), spent>=0,
              results.count==(year-firstYear)*Self.calendar.count+eventIndex+(finished ? 1:0)
        else { return false }
        var earned=0
        for (number,result) in results.enumerated() {
            guard result.year==firstYear+number/Self.calendar.count,
                  result.eventIndex==number%Self.calendar.count,
                  validDraw(result.rounds,year:result.year,index:result.eventIndex,full:result.full,
                            history:results[..<number],complete:true) else { return false }
            earned+=result.prize
        }
        guard earned>=spent else { return false }
        return finished || validDraw(rounds,year:year,index:eventIndex,full:full,
                                     history:results[...],complete:false)
    }

    private func validDraw(_ bracket: [[CircuitTie]], year: Int, index: Int, full: Bool,
                           history: ArraySlice<CircuitResult>, complete: Bool) -> Bool {
        let draw=CircuitDraw(seed:seed,year:year,index:index,full:full)
        let event=draw.event
        guard bracket.count==draw.format.count else { return false }
        let entrants=draw.entrants(Self.admissionOrder(event,history:history,year:year))
        var active=false
        for (r,row) in bracket.enumerated() {
            guard row.count==event.field >> (r+1) else { return false }
            for (i,tie) in row.enumerated() {
                guard tie.bestOf==draw.format[r], tie.matchKey==draw.tableKey(r,i),
                      tie.valid(rule:event.rule), !tie.walkover || complete else { return false }
                let previous = r==0 ? nil:bracket[r-1]
                let left = previous.map { $0[i*2].winner ?? -1 } ?? entrants[i*2]
                let right = previous.map { $0[i*2+1].winner ?? -1 } ?? entrants[i*2+1]
                guard tie.ids==[left,right] else { return false }
            }
            if complete {
                guard row.allSatisfy({ $0.done }) else { return false }
            } else if active {
                guard row.allSatisfy({ !$0.started }) else { return false }
            } else {
                guard let player=row.first(where:{ $0.hasPlayer }) else { return false }
                if player.done {
                    guard player.winner==0, row.allSatisfy({ $0.done }) else { return false }
                } else {
                    if !player.started && row.contains(where:{ $0.started }) { return false }
                    active=true
                }
            }
        }
        return complete || active
    }
}
