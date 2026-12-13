import Foundation
@main struct Checks {
 static func main() {
  precondition(ReviewPlayerRoute.resume(count:4,finished:[0,2],flags:[]) == 1)
  precondition(ReviewPlayerRoute.resume(count:4,finished:[0,2],flags:[2]) == 2)
  precondition(ReviewPlayerRoute.resume(count:4,finished:[0,1,2,3],flags:[6]) == 0)
  for length in [4,6] {
   let end=length+length-3
   let routes=(0...end).map{ ReviewPlayerRoute(index:$0,length:length,book:true) }
   precondition(routes[0].back == nil && routes[0].forward == 1 && routes[1].forward == nil)
   precondition(routes[2].back == 1 && routes[length].back == 1)
   precondition(routes[length-1].forward == nil && routes[end].forward == nil)
   precondition(routes[end].other == 2 && routes[length-1].other == length)
   precondition(routes[length].number == 3 && routes[end].number == length)
   let all = Set(0...end)
   precondition(!ReviewPlayerRoute.canReview(count:end+1,finished:all.subtracting([3]),flags:[]))
   precondition(!ReviewPlayerRoute.canReview(count:end+1,finished:all,flags:[3]))
   precondition(ReviewPlayerRoute.canReview(count:end+1,finished:all,flags:[]))
   for i in 0..<length {
    let r = ReviewPlayerRoute(index:i,length:length,book:false)
    precondition(r.number==i+1 && r.forward == (i+1 < length ? i+1:nil))
   }
  }
  print("PASS both branches, back, forward, alternate ends, incomplete and flagged review")
 }
}
