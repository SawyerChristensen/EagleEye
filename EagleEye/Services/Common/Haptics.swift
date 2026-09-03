//
//  Haptics.swift
//  EagleEye
//
//  Thin wrapper over UIKit's feedback generators for the app's key one-shot
//  interactions (a bookmark toggle, a completed purchase, a filter tap). Each
//  call prepares its generator immediately before firing so the Taptic Engine
//  is warm. Everything is `#if canImport(UIKit)` guarded and no-ops on
//  platforms without UIKit. Do not call these from anything that repeats during
//  a scroll or a continuous gesture.
//

#if canImport(UIKit)
import UIKit
#endif

@MainActor
enum Haptics {
    /// A task completed successfully (e.g. a bill was bookmarked, a purchase
    /// went through).
    static func success() {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        #endif
    }

    /// A task didn't complete as intended (e.g. a purchase failed).
    static func warning() {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.warning)
        #endif
    }

    /// A discrete selection changed (e.g. a filter chip was picked, a bookmark
    /// was removed).
    static func selection() {
        #if canImport(UIKit)
        let generator = UISelectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
        #endif
    }

    #if canImport(UIKit)
    /// A physical-feeling tap, weighted by `style` (e.g. the onboarding
    /// hand-off). UIKit-only: the enum's other calls no-op without UIKit, but
    /// this one takes a UIKit type, so callers on non-UIKit platforms would
    /// need their own guard.
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
    #endif
}
