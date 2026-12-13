import Foundation

@main enum StudioImagineChecks {
    static func main() async throws {
        let access=StudioImagineAccess(sounds:["R","L"],books:["R"],profileLabel:"Ada")
        let prompt="My kid loves dinosaurs and race cars. Make a space game for R."
        let first=try await access.create(prompt,prior:nil,sound:"L",useModel:false)
        precondition(first.item.sound=="R" && first.item.steps.count==4 && first.item.isValid)
        let purple=try await access.create("Make the dinosaur purple",prior:first.plan,sound:"R",useModel:false)
        precondition(purple.plan.contains("9B65EC") && purple.item.steps != first.item.steps)
        let swipe=try await access.create("Make round two a swipe",prior:purple.plan,sound:"R",useModel:false)
        for i in 0..<4 {
            precondition((swipe.item.steps[i] == purple.item.steps[i]) == (i != 1))
        }
        let book=try await access.create("Make it a mystery book",prior:swipe.plan,sound:"R",useModel:false)
        precondition(book.item.kind=="book" && book.item.fork?.alternate.count==2)
        let paint=try await access.create("Make it a coloring game",prior:book.plan,sound:"R",useModel:false)
        precondition(paint.item.steps.allSatisfy { $0.script?.contains("paint ")==true })
        for input in ["A game about Ada and a robot","Give me a robot story for L","A fairy for /sh/","call me at 2085551234","Pikachu in a race","Make a game about a robot and his diagnosis"] {
            do {_ = try await access.create(input,prior:nil,sound:"R",useModel:false);fatalError("Bypassed private or sound controls")}
            catch {precondition(!error.localizedDescription.contains("Ada"))}
        }
        let encoded=try StudioPortable.encode(paint.item,privateLabel:"Ada")
        precondition(!String(decoding:encoded,as:UTF8.self).contains("My kid"))
        let port=try StudioPortable.check(encoded,replyTo:nil,privateLabel:"Ada")
        precondition(port.steps==paint.item.steps)
        var stack=StudioImagineHistory()
        for step in [first,purple,swipe,book,paint] {stack.commit(step)}
        stack.undo();precondition(stack.current?.item==book.item)
        stack.redo();precondition(stack.current?.item==paint.item)
        stack.undo();stack.commit(first);precondition(!stack.canRedo)
        for _ in 0..<12 {stack.commit(first)}
        precondition(stack.versions.count<=8)
        stack.reset();precondition(stack.current==nil && !stack.canRedo)
        print("PASS native conversation, four moves, targeted edits, book and coloring, privacy, sound gates, history, private export")
    }
}
