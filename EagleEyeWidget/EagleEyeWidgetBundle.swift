//
//  EagleEyeWidgetBundle.swift
//  EagleEyeWidget
//

import WidgetKit
import SwiftUI

@main
struct EagleEyeWidgetBundle: WidgetBundle {
    var body: some Widget {
        TopBillWidget()
        ElectionCountdownWidget()
    }
}
