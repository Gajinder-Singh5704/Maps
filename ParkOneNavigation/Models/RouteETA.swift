//
//  RouteETA.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 29/08/25.
//

import Foundation
import MapKit

struct RouteETA: Equatable, Identifiable {
    let id = UUID()
    let distance: String
    let expectedTravelTime: String
    let arrivalTime: Date
    let transportType: MKDirectionsTransportType
}
