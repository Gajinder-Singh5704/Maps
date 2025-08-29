//
//  InstructionsInfo.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 29/08/25.
//

import Foundation
import MapKit

struct StepInfo: Equatable, Identifiable {
    let id = UUID()
    let distanceText: String
    let instruction: String
    let step: MKRoute.Step
}
