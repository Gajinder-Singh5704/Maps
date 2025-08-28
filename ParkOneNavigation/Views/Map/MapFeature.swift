//
//  MapFeature.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 20/08/25.
//
import Foundation
import ComposableArchitecture
import CoreLocation
import MapKit

struct StepInfo: Equatable, Identifiable {
    let id = UUID()
    let distanceText: String
    let instruction: String
    let step: MKRoute.Step
}

struct MapFeature: Reducer {
    
    struct State: Equatable {
        var userLocation: CLLocation?
        var hasCenteredMap: Bool  = false
        var searchQuery: String = ""
        var searchResults: [MKMapItem]? = nil
        var destination: MKMapItem? = nil
        var showDestination: Bool = false
        var annotation: MKPointAnnotation?
        var routes: [MKRoute] = []
        var routeInfos: [RouteInfo] = []
        var transportType: MKDirectionsTransportType? = .automobile
        var overlays: [MKPolyline] = []
        var showAllRoutes: Bool = false
        var selectedRouteIndex: Int? = nil
        var navigatingRoute: MKRoute? = nil
        var navigatingRouteInfo: RouteInfo? = nil
        var isNavigating: Bool = false
        var routeCellIndex: Int? = nil
        var instructions: [MKRoute.Step]? = []
//        var instructions: [StepInfo]?
        var navigatingOverlay: MKPolyline? = nil
        // NEW:
            var currentStepIndex: Int = 0
            var denseStepPolylines: [MKPolyline] = []  
        
        var allSteps: [StepInfo] = []
    }
    
    private enum CancelID {
        case routeRefresh
        case navigationTimer
        case trimRoute
    }
    
    struct RouteInfo: Equatable, Identifiable {
        let id = UUID()
        let distance: String
        let expectedTravelTime: String
        let arrivalTime: Date
        let transportType: MKDirectionsTransportType
    }

    enum Action {
        case setUserLocation(CLLocation)
        case setHasCenteredMap(Bool)
        case updateQuery(String)
        case performSearch
        case searchResponse(Result<[MKMapItem], NSError>)
        case resetSearchResults
        case setDestination(MKMapItem)
        case getRoutes(transportType: MKDirectionsTransportType)
        case routesResponse(Result<[MKRoute], NSError>)
        case shouldShowAllRoutes(Bool)
        case selectRoute(Int)
        case clearRoutes
        case startNavigation(Int)
        case navigationTick
        case stopNavigation
        case showRouteCell(Int)
        case updateRoute
        case recalculateRoute(from: CLLocationCoordinate2D, to: MKMapItem, transportType: MKDirectionsTransportType)
        case recalculateRouteResponse(Result<MKRoute, NSError>)
        
    }
    
    func reduce(into state: inout State, action: Action) -> Effect<Action> {
        switch action {
            
        case .setUserLocation(let userLocation):
            state.userLocation = userLocation
            return .none
            
        case .setHasCenteredMap(let bool):
            state.hasCenteredMap = bool
            return .none
            
        case .updateQuery(let query):
            state.searchQuery = query
            return .run { send in
                try await Task.sleep(nanoseconds: 500_000_000)
                await send(.performSearch)
            }
            
        case .performSearch:
            guard let location = state.userLocation?.coordinate else { return .none }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = state.searchQuery
            request.resultTypes = .pointOfInterest
            request.region = MKCoordinateRegion(
                center: location,
                latitudinalMeters: 300,
                longitudinalMeters: 300
            )
            return .run { send in
                do {
                    let response = try await MKLocalSearch(request: request).start()
                    await send(.searchResponse(.success(response.mapItems)))
                } catch {
                    await send(.searchResponse(.failure(error as NSError)))
                }
            }
            
        case let .searchResponse(.success(items)):
            state.searchResults = items.isEmpty ? nil : items
            return .none
            
        case .searchResponse(.failure):
            state.searchResults = nil
            return .none
            
        case .resetSearchResults:
            state.searchResults = nil
            return .none
            
        case .setDestination(let destination):
            state.destination = destination
            return .send(.getRoutes(transportType: .automobile))
            
        case .getRoutes(let transportType):
            state.routes = []
            state.showAllRoutes = false
            state.selectedRouteIndex = nil
            
            guard let userLocation = state.userLocation,
                  let destination = state.destination else {
                return .none
            }
            state.transportType = transportType
            return .run { send in
                let request = MKDirections.Request()
                request.source = MKMapItem(placemark: MKPlacemark(coordinate: userLocation.coordinate))
                request.destination = destination
                request.requestsAlternateRoutes = true
                request.transportType = transportType
                
                do {
                    let response = try await MKDirections(request: request).calculate()
                    let routes = response.routes
                    await send(.routesResponse(.success(routes)))
                } catch {
                    await send(.routesResponse(.failure(error as NSError)))
                }
            }
            
        case .routesResponse(let .success(routes)):
            state.routes = routes
            state.showDestination = true
            state.routeInfos = buildRouteInfos(from: routes)
            state.overlays = routes.map { $0.polyline }
            guard let transportType = state.transportType else { return .none}
            return .run { send in
                for await _ in Timer.publish(every: 60, on: .main, in: .common).autoconnect().values {
                    await send(.getRoutes(transportType: transportType))
                }
            }
            .cancellable(id: CancelID.routeRefresh, cancelInFlight: true)
            
        case .routesResponse(.failure(let error)):
            print(error)
            state.routes = []
            state.routeInfos = []
            return .none
            
        case .shouldShowAllRoutes(let shouldShowAllRoutes):
            state.showAllRoutes = shouldShowAllRoutes
            return .none
            
        case .selectRoute(let index):
            state.selectedRouteIndex = index
            state.showAllRoutes = true
            return .none

        case .clearRoutes:
            state.routes = []
            state.showAllRoutes = false
            state.selectedRouteIndex = nil
            state.showDestination = false
            state.destination = nil
            return .cancel(id: CancelID.routeRefresh)

        case .startNavigation(let index):
            let route = state.routes[index]
            state.navigatingRoute = route
            state.navigatingRouteInfo = buildRouteInfo(from: route)
            state.instructions = route.steps
//            state.instructions = route.steps
//                .filter { !$0.instructions.isEmpty }
//                .map { step in
//                    StepInfo(
//                        distanceText: formatDistance(step.distance),
//                        instruction: step.instructions,
//                        step: step
//                    )
//                }

            state.routes = []
            state.routeInfos = []
            state.routeCellIndex = nil
            state.overlays = []
            state.showAllRoutes = false
            state.selectedRouteIndex = nil
            state.isNavigating = true

            // Dense route overlay & step caches
            state.navigatingOverlay = densePolyline(from: route.polyline, spacing: 0.5)
            state.denseStepPolylines = route.steps.map { densePolyline(from: $0.polyline, spacing: 1.0) }
            state.currentStepIndex = 0
            // (optional) drop empty-geometry steps at the front
            while state.currentStepIndex < route.steps.count,
                  route.steps[state.currentStepIndex].polyline.pointCount == 0 {
                state.currentStepIndex += 1
            }
            // 👇 Build StepInfo array instead of raw MKRoute.Step
            state.instructions = Array(route.steps.suffix(from: state.currentStepIndex))
//                let remainingSteps = Array(route.steps.suffix(from: state.currentStepIndex))
//                state.instructions = remainingSteps.map { step in
//                    StepInfo(
//                        distanceText: formatDistance(step.distance),
//                        instruction: step.instructions,
//                        step: step
//                    )
//                }

            return .merge(
                .cancel(id: CancelID.routeRefresh),
                .run { send in
                    for await _ in Timer.publish(every: 60, on: .main, in: .common).autoconnect().values {
                        await send(.navigationTick)
                    }
                }
                .cancellable(id: CancelID.navigationTimer)
            )


        case .navigationTick:
            if let route = state.navigatingRoute {
                state.navigatingRouteInfo = buildRouteInfo(from: route)
            }
            return .none

        case .stopNavigation:
            state.navigatingRoute = nil
            state.navigatingRouteInfo = nil
            state.destination = nil
            state.showDestination = false
            state.isNavigating = false
            state.navigatingOverlay = nil
            state.instructions = []
            return .merge(
                .cancel(id: CancelID.navigationTimer),
                .cancel(id: CancelID.routeRefresh)
            )
            
        case .showRouteCell(let index):
            state.routeCellIndex = index
            return .none
            
        case .updateRoute:
            guard let userLocation = state.userLocation,
                  let route = state.navigatingRoute,
                  var polyline = state.navigatingOverlay else { return .none }

            // 1. Trim polyline to user projection
            polyline = trimPolylinePrecisely(polyline, toUser: userLocation)
            state.navigatingOverlay = polyline

            // 2. Find nearest step and lateral distance
            let corridor: CLLocationDistance = 40
            let completeThreshold: Double = 0.95
            let offRouteThreshold: CLLocationDistance = 40 // ✅ reroute if further away

            let maxIndex = route.steps.count - 1
            var bestIdx = state.currentStepIndex
            var bestDist = CLLocationDistance.greatestFiniteMagnitude
            var bestFrac = 0.0

            for i in state.currentStepIndex...maxIndex {
                let stepLine = state.denseStepPolylines.indices.contains(i)
                    ? state.denseStepPolylines[i]
                    : route.steps[i].polyline

                let (fraction, lateral) = nearestProgress(on: stepLine, to: userLocation)

                if lateral < bestDist {
                    bestDist = lateral
                    bestFrac = fraction
                    bestIdx = i
                }
            }

            // 3. 🚨 Off-route detection
            if bestDist > offRouteThreshold {
                print("REROUTING")
                if let dest = state.destination,
                   let transport = state.transportType {
                    return .send(
                        .recalculateRoute(
                            from: userLocation.coordinate,
                            to: dest,
                            transportType: transport
                        )
                    )
                    .throttle(
                        id: CancelID.trimRoute,
                        for: .seconds(2.0), // avoid spamming reroutes
                        scheduler: DispatchQueue.main,
                        latest: true
                    )
                }
            }

            // 4. Step advancing logic
            if bestDist < corridor {
                if bestIdx > state.currentStepIndex {
                    state.currentStepIndex = bestIdx
                }
                if bestFrac >= completeThreshold,
                   state.currentStepIndex < maxIndex {
                    state.currentStepIndex += 1
                }
            }

            // 5. Update instructions
            state.instructions = Array(
                route.steps.suffix(from: min(state.currentStepIndex, route.steps.count))
            )

            // 6. Update ETA/distance dynamically
            let remainingDistance = state.navigatingOverlay?.distance() ?? route.distance
            let avgSpeed = remainingDistance > 0 ? route.expectedTravelTime / route.distance : 0
            let remainingTime = avgSpeed * remainingDistance
            let arrival = Date().addingTimeInterval(remainingTime)

            state.navigatingRouteInfo = RouteInfo(
                distance: String(format: "%.1f", remainingDistance / 1000),
                expectedTravelTime: "\(Int(remainingTime / 60))",
                arrivalTime: arrival,
                transportType: route.transportType
            )

            return .none

            
//        case .updateRoute:
//            guard let userLocation = state.userLocation,
//                  let route = state.navigatingRoute,
//                  var polyline = state.navigatingOverlay else { return .none }
//            
//            // Trim polyline to user
//            polyline = trimPolylinePrecisely(polyline, toUser: userLocation)
//            state.navigatingOverlay = polyline
//            
//            // Advance current step
//            let corridor: CLLocationDistance = 40
//            let completeThreshold: Double = 0.95
//            let maxIndex = route.steps.count - 1
//            
//            var bestIdx   = state.currentStepIndex
//            var bestDist  = CLLocationDistance.greatestFiniteMagnitude
//            var bestFrac  = 0.0
//            
//            for i in state.currentStepIndex...maxIndex {
//                let stepLine = state.denseStepPolylines.indices.contains(i)
//                ? state.denseStepPolylines[i]
//                : route.steps[i].polyline
//                let (fraction, lateral) = nearestProgress(on: stepLine, to: userLocation)
//                if lateral < bestDist {
//                    bestDist = lateral
//                    bestFrac = fraction
//                    bestIdx  = i
//                }
//            }
//            
//            if bestDist < corridor {
//                if bestIdx > state.currentStepIndex { state.currentStepIndex = bestIdx }
//                if bestFrac >= completeThreshold, state.currentStepIndex < maxIndex {
//                    state.currentStepIndex += 1
//                }
//            }
//            
//            // Keep instructions in sync
//            state.instructions = Array(route.steps.suffix(from: min(state.currentStepIndex, route.steps.count)))
//            
//            // ✅ Update route info dynamically (ETA, distance, arrival)
//            let remainingDistance = state.navigatingOverlay?.distance() ?? route.distance
//            let avgSpeed = remainingDistance > 0
//            ? route.expectedTravelTime / route.distance // sec per meter
//            : 0
//            let remainingTime = avgSpeed * remainingDistance
//            let arrival = Date().addingTimeInterval(remainingTime)
//            
//            state.navigatingRouteInfo = RouteInfo(
//                distance: String(format: "%.1f", remainingDistance / 1000),
//                expectedTravelTime: "\(Int(remainingTime / 60))",
//                arrivalTime: arrival,
//                transportType: route.transportType
//            )
//            
//            return .none

//        case .updateRoute:
//            guard let userLocation = state.userLocation,
//                  let route = state.navigatingRoute,
//                  var polyline = state.navigatingOverlay else { return .none }
//
//            // 1. Trim polyline to user projection
//            polyline = trimPolylinePrecisely(polyline, toUser: userLocation)
//            state.navigatingOverlay = polyline
//
//            // 2. Find nearest step and lateral distance
//            let corridor: CLLocationDistance = 40
//            let completeThreshold: Double = 0.95
//            let offRouteThreshold: CLLocationDistance = 40
//            let maxIndex = route.steps.count - 1
//
//            var bestIdx   = state.currentStepIndex
//            var bestDist  = CLLocationDistance.greatestFiniteMagnitude
//            var bestFrac  = 0.0
//
//            for i in state.currentStepIndex...maxIndex {
//                let stepLine = state.denseStepPolylines.indices.contains(i)
//                    ? state.denseStepPolylines[i]
//                    : route.steps[i].polyline
//                let (fraction, lateral) = nearestProgress(on: stepLine, to: userLocation)
//                if lateral < bestDist {
//                    bestDist = lateral
//                    bestFrac = fraction
//                    bestIdx  = i
//                }
//            }
//
//            // 3. 🚨 Off-route detection
//            if bestDist > offRouteThreshold {
//                print("REROUTING")
//                if let dest = state.destination, let transport = state.transportType {
//                    return .send(.recalculateRoute(
//                        from: userLocation.coordinate,
//                        to: dest,
//                        transportType: transport
//                    ))
//                    .throttle(
//                        id: CancelID.trimRoute,
//                        for: .seconds(2.0),
//                        scheduler: DispatchQueue.main,
//                        latest: true
//                    )
//                }
//            }
//
//            // 4. Step advancing
//            if bestDist < corridor {
//                if bestIdx > state.currentStepIndex { state.currentStepIndex = bestIdx }
//                if bestFrac >= completeThreshold, state.currentStepIndex < maxIndex {
//                    state.currentStepIndex += 1
//                }
//            }
//
//            // 5. Update instructions ✅
//            let remainingSteps = Array(route.steps.suffix(from: min(state.currentStepIndex, route.steps.count)))
//            let filteredSteps = remainingSteps.drop { step in
//                getStepDistance(on: state.navigatingOverlay, from: userLocation, to: step) == "In 0 m"
//            }
//            state.instructions = filteredSteps.map { step in
//                StepInfo(
//                    distanceText: getStepDistance(on: state.navigatingOverlay, from: userLocation, to: step),
//                    instruction: step.instructions,
//                    step: step
//                )
//            }
//
//            
//            // 6. Update ETA/distance
//            let remainingDistance = state.navigatingOverlay?.distance() ?? route.distance
//            let avgSpeed = remainingDistance > 0
//                ? route.expectedTravelTime / route.distance
//                : 0
//            let remainingTime = avgSpeed * remainingDistance
//            let arrival = Date().addingTimeInterval(remainingTime)
//
//            state.navigatingRouteInfo = RouteInfo(
//                distance: String(format: "%.1f", remainingDistance / 1000),
//                expectedTravelTime: "\(Int(remainingTime / 60))",
//                arrivalTime: arrival,
//                transportType: route.transportType
//            )
//
//            return .none

            
        case let .recalculateRoute(from, to, transportType):
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
            request.destination = to
            request.transportType = transportType
            request.requestsAlternateRoutes = true
            
            return .run { send in
                do {
                    let response = try await MKDirections(request: request).calculate()
                    let routes = response.routes
                    if let firstRoute = routes.first {
                        await send(.recalculateRouteResponse(.success(firstRoute)))
                    }
                } catch {
                    await send(.recalculateRouteResponse(.failure(error as NSError)))
                }
            }
            
        case let .recalculateRouteResponse(.success(newRoute)):
            state.navigatingRoute = newRoute
            state.navigatingRouteInfo = buildRouteInfo(from: newRoute)

            // Dense route overlay & step caches
            state.navigatingOverlay = densePolyline(from: newRoute.polyline, spacing: 0.5)
            state.denseStepPolylines = newRoute.steps.map { densePolyline(from: $0.polyline, spacing: 1.0) }

            // Reset current step index
            state.currentStepIndex = 0
            while state.currentStepIndex < newRoute.steps.count,
                  newRoute.steps[state.currentStepIndex].polyline.pointCount == 0 {
                state.currentStepIndex += 1
            }

            // Update instructions from new step index
            state.instructions = Array(newRoute.steps.suffix(from: state.currentStepIndex))
            
//            let remainingSteps = Array(newRoute.steps.suffix(from: state.currentStepIndex))
//            state.instructions = remainingSteps.map { step in
//                StepInfo(
//                    distanceText: formatDistance(step.distance),
//                    instruction: step.instructions,
//                    step: step
//                )
//            }

            // Also update overlays so the polyline actually shows
            state.overlays = [newRoute.polyline]

            return .none

            
        case .recalculateRouteResponse(.failure(let error)):
            print("Failed to recalculate route: \(error)")
            return .none
        }
        
    }
    
    private func buildRouteInfo(from route: MKRoute) -> RouteInfo {
        let minutes = Int(route.expectedTravelTime / 60)
        let distanceString = String(format: "%.1f", route.distance / 1000)
        let arrivalTime = Date().addingTimeInterval(route.expectedTravelTime)
        
        return RouteInfo(
            distance: distanceString,
            expectedTravelTime: "\(minutes)",
            arrivalTime: arrivalTime,
            transportType: route.transportType
        )
    }

    private func buildRouteInfos(from routes: [MKRoute]) -> [RouteInfo] {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .short
        
        return routes.map { route in
            let etaString = formatter.string(from: route.expectedTravelTime) ?? ""
            let distanceString = String(format: "%.1f km", route.distance / 1000)
            let arrivalTime = Date().addingTimeInterval(route.expectedTravelTime)
            return RouteInfo(
                distance: distanceString,
                expectedTravelTime: etaString,
                arrivalTime: arrivalTime,
                transportType: route.transportType
            )
        }
    }
}

private func nearestProgress(on polyline: MKPolyline, to user: CLLocation)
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

private func trimPolylinePrecisely(_ polyline: MKPolyline, toUser user: CLLocation) -> MKPolyline {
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

private func densePolyline(from polyline: MKPolyline, spacing: Double = 1.0) -> MKPolyline {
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
private extension MKPolyline {
    func distance() -> CLLocationDistance {
        var total: CLLocationDistance = 0
        var coords = [CLLocationCoordinate2D](repeating: .init(), count: pointCount)
        getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        for i in 0..<(coords.count-1) {
            let a = CLLocation(latitude: coords[i].latitude, longitude: coords[i].longitude)
            let b = CLLocation(latitude: coords[i+1].latitude, longitude: coords[i+1].longitude)
            total += a.distance(from: b)
        }
        return total
    }
}

func formatDistance(_ distance: CLLocationDistance) -> String {
    if distance >= 1000 {
        print(String(format: "In %.1f km", distance / 1000))
        return String(format: "In %.1f km", distance / 1000)
    } else {
        print(String(format: "In %.1f m", distance))
        return String(format: "In %.0f m", distance)
    }
}

func getStepDistance(on trimmedOverlay: MKPolyline?,
                     from userLocation: CLLocation,
                     to step: MKRoute.Step) -> String {
    // Preferred: along-route distance using the trimmed overlay
    if let overlay = trimmedOverlay, overlay.pointCount >= 2 {
        let target = stepStartCoordinate(step)
        let d = distanceAlong(overlay, to: target)
        return formatDistance(d)
    }

    // Fallback: straight-line distance to the step start
    let start = stepStartCoordinate(step)
    let d = CLLocation(latitude: start.latitude, longitude: start.longitude)
        .distance(from: userLocation)
//    print(formatDistance(d))
    return formatDistance(d)
}

/// Start coordinate of a step (the maneuver for turn steps is at the *start* of that step)
private func stepStartCoordinate(_ step: MKRoute.Step) -> CLLocationCoordinate2D {
    if step.polyline.pointCount > 0 {
        var first = [CLLocationCoordinate2D](repeating: .init(), count: 1)
        step.polyline.getCoordinates(&first, range: NSRange(location: 0, length: 1))
        return first[0]
    }
    // Graceful fallback if step has no geometry
    let rect = step.polyline.boundingMapRect
    return MKMapPoint(x: rect.midX, y: rect.midY).coordinate
}

/// Distance ALONG a polyline from its start to the nearest point on the polyline to `target`.
/// Assumes `polyline` is already trimmed so its start is the user's projection.
private func distanceAlong(_ polyline: MKPolyline, to target: CLLocationCoordinate2D) -> CLLocationDistance {
    let n = polyline.pointCount
    guard n >= 2 else { return 0 }

    var coords = [CLLocationCoordinate2D](repeating: .init(), count: n)
    polyline.getCoordinates(&coords, range: NSRange(location: 0, length: n))

    let targetPoint = MKMapPoint(target)
    var bestSeg = 0
    var bestT = 0.0
    var bestDist = CLLocationDistance.greatestFiniteMagnitude

    // Find closest projection of target onto the overlay
    for i in 0..<(n-1) {
        let a = MKMapPoint(coords[i])
        let b = MKMapPoint(coords[i+1])
        let abx = b.x - a.x, aby = b.y - a.y
        let ab2 = abx*abx + aby*aby
        guard ab2 > 0 else { continue }

        let apx = targetPoint.x - a.x, apy = targetPoint.y - a.y
        let t = max(0.0, min(1.0, (apx*abx + apy*aby) / ab2))
        let proj = MKMapPoint(x: a.x + abx*t, y: a.y + aby*t)
        let d = targetPoint.distance(to: proj)

        if d < bestDist {
            bestDist = d
            bestSeg = i
            bestT = t
        }
    }

    // Sum full segments up to bestSeg
    var along: CLLocationDistance = 0
    for i in 0..<bestSeg {
        let s = CLLocation(latitude: coords[i].latitude, longitude: coords[i].longitude)
        let e = CLLocation(latitude: coords[i+1].latitude, longitude: coords[i+1].longitude)
        along += s.distance(from: e)
    }

    // Add partial of the best segment
    let s2 = CLLocation(latitude: coords[bestSeg].latitude, longitude: coords[bestSeg].longitude)
    let e2 = CLLocation(latitude: coords[bestSeg+1].latitude, longitude: coords[bestSeg+1].longitude)
    let segLen = s2.distance(from: e2)
    along += segLen * bestT

    return along
}
