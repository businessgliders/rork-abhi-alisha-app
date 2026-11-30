import UIKit

/// Lets guests swipe back on a pushed screen even where we hide the navigation bar
/// (the couple's and host roots hide it on the root page only). Without this, UIKit
/// disables the interactive pop gesture whenever the bar is hidden.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // Only pop when there is somewhere to go back to.
        viewControllers.count > 1
    }
}
