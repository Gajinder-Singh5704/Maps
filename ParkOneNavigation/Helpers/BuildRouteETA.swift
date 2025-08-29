//
//  File.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 29/08/25.
//

import Foundation
import MapKit

func buildRouteInfo(from route: MKRoute) -> RouteETA {
    let minutes = Int(route.expectedTravelTime / 60)
    let distanceString = String(format: "%.1f", route.distance / 1000)
    let arrivalTime = Date().addingTimeInterval(route.expectedTravelTime)
    
    return RouteETA(
        distance: distanceString,
        expectedTravelTime: "\(minutes)",
        arrivalTime: arrivalTime,
        transportType: route.transportType
    )
}

func buildRouteInfos(from routes: [MKRoute]) -> [RouteETA] {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.hour, .minute]
    formatter.unitsStyle = .short
    
    return routes.map { route in
        let etaString = formatter.string(from: route.expectedTravelTime) ?? ""
        let distanceString = String(format: "%.1f km", route.distance / 1000)
        let arrivalTime = Date().addingTimeInterval(route.expectedTravelTime)
        return RouteETA(
            distance: distanceString,
            expectedTravelTime: etaString,
            arrivalTime: arrivalTime,
            transportType: route.transportType
        )
    }
}
