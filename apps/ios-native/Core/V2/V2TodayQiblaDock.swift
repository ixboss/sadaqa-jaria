// ============================================================================
// V2TodayQiblaDock.swift — Wave 2.6A Qibla Card Mode & Motion Contract.
// Top-left Qibla Bento card stays permanently in full live compass ring mode;
// post-prayer Salah check-in lives in the thumb-zone `V2TodaySalahCapsule`.
// ============================================================================

import SwiftUI

public enum V2QiblaCardMode: Equatable, Sendable {
    case compass

    public static func resolve(_ state: V2HeroSalahCheckInState, salahModuleVisible: Bool = true) -> V2QiblaCardMode {
        _ = state
        _ = salahModuleVisible
        return .compass
    }
}

public enum V2QiblaDockMotion {
    /// Critically-damped spring (bounce 0); `nil` (no animation) under Reduce Motion.
    public static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(duration: 0.35, bounce: 0)
    }
}
