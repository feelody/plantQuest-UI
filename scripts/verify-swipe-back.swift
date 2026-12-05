import Foundation

@main enum CheckSwipeBack {
    static func main() {
        var checks = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition,message);checks += 1
        }
        check(!V6BackSwipePolicy.shouldBegin(velocity:.init(x:0,y:200)),"vertical scroll must not begin back")
        check(!V6BackSwipePolicy.shouldBegin(velocity:.init(x:-200,y:0)),"left swipe remains available to content")
        check(!V6BackSwipePolicy.shouldBegin(velocity:.init(x:100,y:100)),"diagonal gesture remains a scroll")
        check(V6BackSwipePolicy.shouldBegin(velocity:.init(x:300,y:30)),"intentional right edge drag begins")
        for width: CGFloat in [320,393,768,1024] {
            check(!V6BackSwipePolicy.shouldComplete(translation:.init(x:15,y:0),velocity:.init(x:0,y:0),width:width),"short drag must cancel without a back action")
            check(!V6BackSwipePolicy.shouldComplete(translation:.init(x:100,y:0),velocity:.init(x:-150,y:0),width:width),"reversing direction must restore the page")
            check(!V6BackSwipePolicy.shouldComplete(translation:.init(x:100,y:150),velocity:.init(x:0,y:0),width:width),"vertical motion must not pop")
            check(V6BackSwipePolicy.shouldComplete(translation:.init(x:100,y:4),velocity:.init(x:0,y:0),width:width),"deliberate completed drag returns")
            check(V6BackSwipePolicy.shouldComplete(translation:.init(x:25,y:0),velocity:.init(x:650,y:0),width:width),"short deliberate flick returns")
            check(!V6BackSwipePolicy.shouldComplete(translation:.init(x:4,y:0),velocity:.init(x:650,y:0),width:width),"tap jitter is not a flick")
            check(V6BackSwipePolicy.distance(translation:-20,width:width)==0,"reverse drag never exposes the wrong edge")
            check(V6BackSwipePolicy.distance(translation:width+100,width:width)==width,"drag stays within screen width")
            for translation in [CGFloat(0), 18, 85, width, width + 100] {
                let distance = V6BackSwipePolicy.distance(translation: translation, width: width)
                check(V6BackSwipePolicy.presentationDistance(translation: distance, revealsUnderlyingPage: false) == 0,
                      "step and modal pages remain visible until their predecessor exists; no blank reveal")
                check(V6BackSwipePolicy.presentationDistance(translation: distance, revealsUnderlyingPage: true) == distance,
                      "drawers and backpack follow the finger over their already-mounted garden")
            }
        }
        check(!V6BackSwipePolicy.shouldComplete(translation:.init(x:100,y:0),velocity:.init(x:0,y:0),width:0),"detached view cannot complete a return")
        print("PASS: \(checks) swipe direction, completion, reversal and progress checks")
    }
}
