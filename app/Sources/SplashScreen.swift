// Port of :app MainActivity.kt's splash screen of the Android version:
// keepSplashWhileEngineStarts() and animateSplashAway(), with the icon that
// prints itself (res/drawable/splash_icon.xml, splash_icon_animated.xml and
// res/animator/splash_plate.xml, splash_reveal.xml) of Theme.Orcinus.Splash.
//
// iOS: the system's launch screen shows no animation, only what Info.plist's
// UILaunchScreen names, until the app draws its first frame. It has the
// splash screen's background alone, and the app's own window over the
// workspace goes on from there: the icon prints itself on that background and
// goes as the engine has answered. A launch that shows no splash screen (the
// Preferences' "Show splash screen") goes from the launch screen to the app.

import CoreConcurrency
import CoreModel
import UIKit

/// The splash screen of a window: a window of its own over the scene's, whose
/// touches it takes, as nothing of the app is drawn yet behind Android's.
@MainActor
final class SplashScreen {
    /// windowSplashScreenAnimationDuration: how long the icon prints itself.
    private static let splashIcon: Duration = .milliseconds(800)
    /// Waiting longer than this shows the app with the plate of the last run.
    private static let splashLimit: Duration = .milliseconds(2_500)
    private static let splashExitSeconds = 0.22
    private static let splashExitScale = 1.12
    /// The launch's own preference: the "Show splash screen" OrcaSlicer.conf held last.
    private static let showSplashScreen = "launch.show_splash_screen"

    private let window: UIWindow
    private let view = SplashView()

    private init(over scene: UIWindowScene) {
        window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        let controller = UIViewController()
        controller.view = view
        window.rootViewController = controller
        // Not the key window: that is the workspace's, which the keys go to.
        window.isHidden = false
    }

    /// The icon prints itself while OrcaSlicer loads its profiles. The screen
    /// goes as soon as the engine has answered, and never hangs on it: a slow
    /// start (the first run after an install reads every profile) gives up
    /// waiting, since the app draws the last plate meanwhile.
    /// GUI_App::on_init_inner() shows its splash screen only while the
    /// Preferences' "Show splash screen" is on; OrcaSlicer.conf is read once
    /// the engine runs, so the launch goes by the value read last.
    static func keepWhileEngineStarts(over scene: UIWindowScene, container: AppContainer) {
        Task {
            for await shown in container.showSplashScreen {
                if let shown { UserDefaults.standard.set(shown, forKey: showSplashScreen) }
            }
        }
        if UserDefaults.standard.object(forKey: showSplashScreen) != nil && !UserDefaults.standard.bool(forKey: showSplashScreen) { return }
        let splash = SplashScreen(over: scene)
        let plate = container.observePlate()
        Task {
            // iOS: from the first frame, which the window's content is laid out for before this runs.
            let shown = ContinuousClock.now
            _ = await withTimeoutOrNull(splashLimit) {
                try await plate.first { $0.engine.availability != .starting }
            }
            // The printing is not cut in half when the engine is quick.
            let left = splashIcon - (ContinuousClock.now - shown)
            if left > .zero { try? await Task.sleep(for: left) }
            splash.animateAway()
        }
    }

    /// animateSplashAway(): the icon grows a little and the screen fades into the app behind it.
    private func animateAway() {
        let easing = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.4, y: 0), controlPoint2: CGPoint(x: 1, y: 1))
        let animation = UIViewPropertyAnimator(duration: Self.splashExitSeconds, timingParameters: easing)
        animation.addAnimations { [view] in
            view.icon.transform = CGAffineTransform(scaleX: Self.splashExitScale, y: Self.splashExitScale)
            view.alpha = 0
        }
        // The window is kept by its scene until it is hidden.
        animation.addCompletion { [window] _ in window.isHidden = true }
        animation.startAnimation()
    }
}

/// The splash screen's drawing: the icon in the middle of the launcher's background.
private final class SplashView: UIView {
    /// The splash screen's 288 dp icon, whose drawing is on a grid of 108.
    let icon = UIView(frame: CGRect(x: 0, y: 0, width: iconSize, height: iconSize))
    private static let iconSize = 288.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        // windowSplashScreenBackground, which the launch screen has shown until now.
        backgroundColor = UIColor(named: "LaunchBackground")
        // The UI scenarios wait for it to go.
        accessibilityIdentifier = "splash-screen"
        icon.isUserInteractionEnabled = false
        addSubview(icon)
        drawIcon()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        icon.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// splash_icon.xml, and splash_icon_animated.xml's animations of it. The
    /// drawing is whole as it stands: the animations start it from the plate
    /// alone and an empty clip.
    private func drawIcon() {
        // The grid's units in points: the paths are scaled rather than the layers, so their edges stay sharp.
        let unit = Self.iconSize / 108
        func grid(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(x: x * unit, y: y * unit, width: width * unit, height: height * unit)
        }

        // The plate the fin is printed on; it grows out of its own middle.
        let plate = CALayer()
        plate.frame = grid(28, 75, 52, 4)
        plate.cornerRadius = 2 * unit
        plate.backgroundColor = CGColor(srgbRed: 0x26 / 255.0, green: 0xA6 / 255.0, blue: 0x9A / 255.0, alpha: 1)
        plate.add(plateAnimation(), forKey: "plate")
        icon.layer.addSublayer(plate)

        // The print layers, as in the launcher icon.
        let fin = CAShapeLayer()
        let drawing = CGMutablePath()
        drawing.move(to: CGPoint(x: 30, y: 72))
        drawing.addCurve(to: CGPoint(x: 70, y: 26), control1: CGPoint(x: 42, y: 62), control2: CGPoint(x: 52, y: 44))
        drawing.addCurve(to: CGPoint(x: 76, y: 72), control1: CGPoint(x: 64, y: 44), control2: CGPoint(x: 64, y: 60))
        drawing.closeSubpath()
        var scale = CGAffineTransform(scaleX: unit, y: unit)
        fin.path = drawing.copy(using: &scale)
        fin.fillColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let layers = CAShapeLayer()
        let bands = CGMutablePath()
        for y in stride(from: 18.0, through: 66, by: 8) { bands.addRect(grid(0, y, 108, 6)) }
        layers.path = bands
        fin.mask = layers

        // Grows from the plate upwards, so a layer appears at a time.
        let printed = CALayer()
        printed.frame = icon.bounds
        printed.addSublayer(fin)
        let reveal = CALayer()
        reveal.backgroundColor = CGColor(gray: 0, alpha: 1)
        reveal.anchorPoint = CGPoint(x: 0, y: 1)
        reveal.frame = grid(0, 18, 108, 54)
        reveal.add(revealAnimation(height: 54 * unit), forKey: "reveal")
        printed.mask = reveal
        icon.layer.addSublayer(printed)
    }

    /// splash_plate.xml: the build plate slides open from its middle before
    /// anything is printed, with Android's OvershootInterpolator.
    private func plateAnimation() -> CAAnimation {
        let from = 0.12
        let tension = 2.0
        let steps = 32
        let animation = CAKeyframeAnimation(keyPath: "transform.scale.x")
        animation.values = (0...steps).map { step in
            let t = Double(step) / Double(steps) - 1
            return from + (1 - from) * (t * t * ((tension + 1) * t + tension) + 1)
        }
        animation.duration = 0.32
        return animation
    }

    /// splash_reveal.xml: the fin is printed: the clip grows from the plate to
    /// the top of the fin, and the layer bands of the icon turn that into one
    /// layer appearing after another.
    private func revealAnimation(height: Double) -> CAAnimation {
        let grow = CABasicAnimation(keyPath: "bounds.size.height")
        grow.fromValue = 0
        grow.toValue = height
        grow.beginTime = 0.18
        grow.duration = 0.62
        // linear_out_slow_in
        grow.timingFunction = CAMediaTimingFunction(controlPoints: 0, 0, 0.2, 1)
        // The clip is empty until then.
        grow.fillMode = .backwards
        let animation = CAAnimationGroup()
        animation.animations = [grow]
        animation.duration = grow.beginTime + grow.duration
        return animation
    }
}
