//
//  TrimPolyline.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 29/08/25.
//

import Foundation
import MapKit

func nearestProgress(on polyline: MKPolyline, to user: CLLocation)
-> (fraction: Double, lateralDistance: CLLocationDistance) {
    let n = polyline.pointCount
    guard n >= 2 else { return (0.0, .greatestFiniteMagnitude) }

    var coords = [CLLocationCoordinate2D](repeating: .init(), count: n)
    polyline.getCoordinates(&coords, range: NSRange(location: 0, length: n))

    let p = MKMapPoint(user.coordinate)
    var bestDist = CLLocationDistance.greatestFiniteMagnitude
    var bestSeg  = 0
    var bestT    = 0.0

    for i in 0..<(n-1) {
        let a = MKMapPoint(coords[i])
        let b = MKMapPoint(coords[i+1])

        let abx = b.x - a.x, aby = b.y - a.y
        let apx = p.x - a.x, apy = p.y - a.y
        let ab2 = abx*abx + aby*aby
        guard ab2 > 0 else { continue }

        let t = max(0.0, min(1.0, (apx*abx + apy*aby) / ab2))
        let proj = MKMapPoint(x: a.x + abx * t, y: a.y + aby * t)
        let d = p.distance(to: proj)

        if d < bestDist {
            bestDist = d
            bestSeg  = i
            bestT    = t
        }
    }

    let frac = (Double(bestSeg) + bestT) / Double(max(n - 1, 1))
    return (frac, bestDist)
}

func trimPolylinePrecisely(_ polyline: MKPolyline, toUser user: CLLocation) -> MKPolyline {
    let count = polyline.pointCount
    guard count >= 2 else { return polyline }

    var coords = [CLLocationCoordinate2D](repeating: .init(), count: count)
    polyline.getCoordinates(&coords, range: NSRange(location: 0, length: count))

    // Find projection of user on the polyline
    let p = MKMapPoint(user.coordinate)
    var bestSeg = 0
    var bestT   = 0.0
    var bestDist = CLLocationDistance.greatestFiniteMagnitude

    for i in 0..<(count-1) {
        let a = MKMapPoint(coords[i])
        let b = MKMapPoint(coords[i+1])
        let abx = b.x - a.x, aby = b.y - a.y
        let apx = p.x - a.x, apy = p.y - a.y
        let ab2 = abx*abx + aby*aby
        guard ab2 > 0 else { continue }
        let t = max(0.0, min(1.0, (apx*abx + apy*aby) / ab2))
        let proj = MKMapPoint(x: a.x + abx * t, y: a.y + aby * t)
        let d = p.distance(to: proj)
        if d < bestDist {
            bestDist = d
            bestSeg = i
            bestT = t
        }
    }

    // Build a new polyline starting exactly at the projected point
    let a = coords[bestSeg]
    let b = coords[bestSeg+1]
    let start = CLLocationCoordinate2D(
        latitude: a.latitude  + (b.latitude  - a.latitude)  * bestT,
        longitude: a.longitude + (b.longitude - a.longitude) * bestT
    )

    var out: [CLLocationCoordinate2D] = [start]
    if bestSeg + 1 < coords.count {
        out.append(contentsOf: coords[(bestSeg+1)...])
    }

    return MKPolyline(coordinates: out, count: out.count)
}

func densePolyline(from polyline: MKPolyline, spacing: Double = 1.0) -> MKPolyline {
    let count = polyline.pointCount
    guard count >= 2 else { return polyline }

    var coords = [CLLocationCoordinate2D](repeating: .init(), count: count)
    polyline.getCoordinates(&coords, range: NSRange(location: 0, length: count))

    var dense: [CLLocationCoordinate2D] = []
    for i in 0..<(coords.count - 1) {
        let s = coords[i], e = coords[i+1]
        let ds = CLLocation(latitude: s.latitude, longitude: s.longitude)
            .distance(from: CLLocation(latitude: e.latitude, longitude: e.longitude))
        let steps = max(Int(ds / spacing), 1)
        for j in 0..<steps {
            let t = Double(j) / Double(steps)
            dense.append(.init(
                latitude:  s.latitude  + (e.latitude  - s.latitude)  * t,
                longitude: s.longitude + (e.longitude - s.longitude) * t
            ))
        }
    }
    dense.append(coords.last!)
    return MKPolyline(coordinates: dense, count: dense.count)
}
