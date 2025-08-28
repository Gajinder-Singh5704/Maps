//
//  MapView.swift
//  OnlyMaps
//
//  Created by Gajinder Singh on 03/07/25.
//

import Foundation
import MapKit
import ComposableArchitecture

class CustomMapView: MKMapView {
    
    enum MapCenteringMode {
        case userLocation
        case custom(radius: CLLocationDistance)
    }
    
    weak var customDelegate: CustomMapViewDelegate?
    weak var mapVC: MapViewController?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        configureMap()
    }
    
    
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func configureMap() {
        translatesAutoresizingMaskIntoConstraints = false
        showsUserLocation = true
        showsUserTrackingButton = true
    }
    
    func centerToLocation(_ location: CLLocationCoordinate2D, mode: MapCenteringMode = .custom(radius: 300)) {
        let regionRadius: CLLocationDistance
        switch mode {
        case .userLocation:
            regionRadius = 300
        case .custom(let radius):
            regionRadius = radius
        }
        
        let region = MKCoordinateRegion(center: location,
                                        latitudinalMeters: regionRadius,
                                        longitudinalMeters: regionRadius)
        setRegion(region, animated: true)
    }
    
    func showCustomAnnotation(for mapItem: MKMapItem?, annotation: MKAnnotation?) {
        if let annotation = annotation {
            removeCustomAnnotation(annotation: annotation)
        }
        guard let mapItem = mapItem else { return }
        let annotation = MKPointAnnotation()
        annotation.title = mapItem.name
        annotation.subtitle = mapItem.placemark.title
        annotation.coordinate = mapItem.placemark.coordinate
        addAnnotation(annotation)
        selectAnnotation(annotation, animated: true)
        
        let original = annotation.coordinate
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: original.latitude - 0.0030,
                longitude: original.longitude
            ),
            latitudinalMeters: 1000,
            longitudinalMeters: 1000
        )
        
        setRegion(region, animated: true)
        customDelegate?.didAddAnnotation(annotation)
    }
    
    func removeCustomAnnotation(annotation: MKAnnotation?) {
        guard let annotation = annotation else { return }
        removeAnnotation(annotation)
    }
    
    func showRoute(_ route: MKRoute, overlay: MKOverlay?) {
        if let overlay = overlay {
            clearRoute(overlay: overlay)
        }
        let polyline = route.polyline
        addOverlay(polyline)
        // Adjust map region to fit route
        let rect = route.polyline.boundingMapRect
        setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 60, left: 40, bottom: 120, right: 40), animated: true)
        customDelegate?.didAddPolyline(polyline)
    }

    func drawRoutesInstantly(routes: [[CLLocationCoordinate2D]], selectedIndex: Int, polylines: [MKPolyline]) {
        // clear existing overlays if needed
        self.removeOverlays(self.overlays)
        
        for (index, coords) in routes.enumerated() {
            guard coords.count > 1 else { continue }
            
            let polyline = MKPolyline(coordinates: coords, count: coords.count)
            polyline.title = (index == selectedIndex) ? "selected" : "unselected"
            self.addOverlay(polyline)
        }
        
        zoomToFit(routes: polylines)
    }
    
    func showRoute(_ route: MKRoute) {
        // Remove existing overlays
        self.removeOverlays(self.overlays)
        
        // Add new route polyline
        route.polyline.title = "selected"
        self.addOverlay(route.polyline)

    }
    
    func showPolyline(_ route: MKPolyline) {
        // Remove existing overlays
        self.removeOverlays(self.overlays)
        
        // Add new route polyline
        route.title = "selected"
        self.addOverlay(route)
    }
    
    func showRoutes(overlays: [MKPolyline], userLocation: CLLocation) {
        guard !overlays.isEmpty else { return }
        
        // Clear existing overlays first
        clearOverlays(overlays: overlays)
        
        // Add all route polylines
        overlays.forEach { polyline in
            addOverlay(polyline)
        }
        
        customDelegate?.didAddTrimmedPolylines(overlays)
        
        // Set camera facing user's heading (centered on user)
        let camera = MKMapCamera(
            lookingAtCenter: userLocation.coordinate,
            fromDistance: 300,
            pitch: 0,
            heading: userLocation.course
        )
        setCamera(camera, animated: true)
    }
    
    func clearOverlays(overlays: [MKPolyline]) {
        removeOverlays(overlays)
    }
    
    func clearAllOverlays() {
        removeOverlays(overlays)
    }
    
    func clearRoute(overlay: MKOverlay?) {
        guard let overlay = overlay else { return }
        removeOverlay(overlay)
    }
}

protocol CustomMapViewDelegate: AnyObject {
    func didAddAnnotation(_ annotation: MKPointAnnotation)
    func didAddTrimmedPolylines(_ overlays: [MKPolyline])
    func didAddPolyline(_ overlay: MKPolyline)
    func didAddTrimmedPolyline(_ overlay: MKPolyline)
}

extension MKMapView {
    func zoomToFit(route: MKPolyline, edgePadding: UIEdgeInsets = .init(top: 40, left: 40, bottom: 40, right: 40), animated: Bool = true) {
        self.setVisibleMapRect(route.boundingMapRect, edgePadding: edgePadding, animated: animated)
    }
    
    func zoomToFit(routes: [MKPolyline], edgePadding: UIEdgeInsets = .init(top: 80, left: 80, bottom: 80, right: 80), animated: Bool = true) {
        guard !routes.isEmpty else { return }
        
        // Union of all bounding rects
        var zoomRect = routes.first!.boundingMapRect
        for route in routes.dropFirst() {
            zoomRect = zoomRect.union(route.boundingMapRect)
        }
        
        self.setVisibleMapRect(zoomRect, edgePadding: edgePadding, animated: animated)
    }
}


extension CustomMapView {
    func enablePolylineSelection(vstore: StoreOf<MapFeature>) {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleMapTap(_:)))
        self.addGestureRecognizer(tapGesture)
        // Store reference to vstore safely
        self.vstore = vstore
    }
    
    private struct AssociatedKeys {
        static var vstoreKey = "vstoreKey"
    }
    
    private var vstore: StoreOf<MapFeature>? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.vstoreKey) as? StoreOf<MapFeature> }
        set { objc_setAssociatedObject(self, &AssociatedKeys.vstoreKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    @objc private func handleMapTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let point = gesture.location(in: self)
        let coordinate = self.convert(point, toCoordinateFrom: self)
        let mapPoint = MKMapPoint(coordinate)
        
        // Max distance threshold in meters (like ~22px at current zoom)
        let maxMeters: Double = metersFromPixel(22, at: point)
        
        var nearestIndex: Int?
        var nearestDistance: Double = .greatestFiniteMagnitude
        
        for (index, overlay) in self.overlays.enumerated() {
            guard let polyline = overlay as? MKPolyline else { continue }
            let distance = distanceOfPoint(mapPoint, to: polyline)
            
            if distance < nearestDistance {
                nearestDistance = distance
                nearestIndex = index
            }
        }
        
        if let index = nearestIndex, nearestDistance <= maxMeters {
            vstore?.send(.selectRoute(index))
            vstore?.send(.showRouteCell(index))
        }
    }
    
    private func distanceOfPoint(_ pt: MKMapPoint, to poly: MKPolyline) -> Double {
        var distance = Double.greatestFiniteMagnitude
        for i in 0 ..< poly.pointCount - 1 {
            let ptA = poly.points()[i]
            let ptB = poly.points()[i + 1]
            
            let xDelta = ptB.x - ptA.x
            let yDelta = ptB.y - ptA.y
            if xDelta == 0 && yDelta == 0 { continue }
            
            let u = ((pt.x - ptA.x) * xDelta + (pt.y - ptA.y) * yDelta) / (xDelta * xDelta + yDelta * yDelta)
            
            let closest: MKMapPoint
            if u < 0 {
                closest = ptA
            } else if u > 1 {
                closest = ptB
            } else {
                closest = MKMapPoint(x: ptA.x + u * xDelta, y: ptA.y + u * yDelta)
            }
            
            distance = min(distance, pt.distance(to: closest))
        }
        return distance
    }
    
    private func metersFromPixel(_ px: CGFloat, at point: CGPoint) -> Double {
        let ptB = CGPoint(x: point.x + px, y: point.y)
        let coordA = self.convert(point, toCoordinateFrom: self)
        let coordB = self.convert(ptB, toCoordinateFrom: self)
        
        let mpA = MKMapPoint(coordA)
        let mpB = MKMapPoint(coordB)
        return mpA.distance(to: mpB)
    }
}
