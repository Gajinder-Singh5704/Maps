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
        var routeInfos: [RouteETA] = []
        var transportType: MKDirectionsTransportType? = .automobile
        var overlays: [MKPolyline] = []
        var showAllRoutes: Bool = false
        var selectedRouteIndex: Int? = nil
        var navigatingRoute: MKRoute? = nil
        var navigatingRouteInfo: RouteETA? = nil
        var isNavigating: Bool = false
        var routeCellIndex: Int? = nil
        var instructions: [MKRoute.Step]? = []
        var navigatingOverlay: MKPolyline? = nil
        var currentStepIndex: Int = 0
        var denseStepPolylines: [MKPolyline] = []
        var allSteps: [StepInfo] = []
    }
    
    private enum CancelID {
        case routeRefresh
        case navigationTimer
        case trimRoute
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
            state.instructions = Array(route.steps.suffix(from: state.currentStepIndex))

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
            let offRouteThreshold: CLLocationDistance = 40 // reroute if further away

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

            // 3. Off-route detection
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

            state.navigatingRouteInfo = RouteETA(
                distance: String(format: "%.1f", remainingDistance / 1000),
                expectedTravelTime: "\(Int(remainingTime / 60))",
                arrivalTime: arrival,
                transportType: route.transportType
            )

            return .none
            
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
            // Also update overlays so the polyline actually shows
            state.overlays = [newRoute.polyline]

            return .none

        case .recalculateRouteResponse(.failure(let error)):
            print("Failed to recalculate route: \(error)")
            return .none
        }
        
    }
}
