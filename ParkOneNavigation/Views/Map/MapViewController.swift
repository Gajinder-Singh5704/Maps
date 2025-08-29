//
//  ViewController.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 20/08/25.
//

import UIKit
import MapKit
import ComposableArchitecture
import Combine

class MapViewController: UIViewController {
    
    let mapView = CustomMapView()
    let searchBar = UISearchBar()
    let tableView = UITableView()
    let locationManager = CLLocationManager()
    let instruction = UIStackView()
    let instructionLabel = UILabel()
    let container = UIView()
    var lastDirection: String?
    var recenterBtn = UIButton()
    var hasChangedAngle: Bool = false

    //MARK: Store
    let store: StoreOf<MapFeature>
    let viewStore: ViewStoreOf<MapFeature>
    var cancellables: Set<AnyCancellable> = []
    
    //MARK: Init
    init(store: StoreOf<MapFeature>) {
        self.store = store
        self.viewStore = ViewStore(store, observe: { $0 })
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupMapView()
        startLocationServices()
        bindWithState()
        setupSearchBar()
        setupTableView()
        setupInstructionStack()
    }
    
    private func setupInstructionStack() {
        // Card-like container
        container.backgroundColor = UIColor.black.withAlphaComponent(0.85)
        container.layer.cornerRadius = 14
        container.layer.masksToBounds = false
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOpacity = 0.25
        container.layer.shadowOffset = CGSize(width: 0, height: 3)
        container.layer.shadowRadius = 6
        
        view.addSubview(container)
        container.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16)
        ])
        
        // Stack inside container
        instruction.axis = .vertical
        instruction.alignment = .center
        instruction.distribution = .equalSpacing
        instruction.spacing = 0
        container.addSubview(instruction)
        instruction.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            instruction.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            instruction.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
            instruction.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            instruction.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12)
        ])
        
        // Single instruction label (big + bold)
        instructionLabel.font = UIFont.systemFont(ofSize: 20, weight: .semibold)
        instructionLabel.textColor = .white
        instructionLabel.textAlignment = .center
        instructionLabel.numberOfLines = 0
        instructionLabel.text = "Starting Navigation"
        
        instruction.addArrangedSubview(instructionLabel)
        container.isHidden = true
    }
    
    
    private func bindWithState() {
        //Center to UserLocation Once
        viewStore.publisher.hasCenteredMap
            .combineLatest(viewStore.publisher.userLocation.compactMap { $0 })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hasCenteredMap, userLocation in
                guard let self = self else { return }
                
                if !hasCenteredMap {
                    self.mapView.centerToLocation(userLocation.coordinate,mode: .userLocation)
                    self.viewStore.send(.setHasCenteredMap(true))
                }
            }
            .store(in: &cancellables)
        
        //Show Location Search Results
        viewStore.publisher.searchResults
            .receive(on: DispatchQueue.main)
            .sink { [weak self] results in
                guard let self = self else { return }
                
                if let results = results, !results.isEmpty {
                    self.tableView.isHidden = false
                    self.tableView.reloadData()
                } else {
                    self.tableView.isHidden = true
                }
            }
            .store(in: &cancellables)
        
        //Move Camera to Searched Location
        viewStore.publisher.showDestination
            .receive(on: DispatchQueue.main)
            .removeDuplicates()
            .sink{ [weak self] showDestination in
                guard let self = self else { return }
                if let destination = viewStore.state.destination {
                    configureSheet(presentingVC: self, destination: destination)
                } else {
                    dismissSheet()
                }
                if showDestination {
                    mapView.showCustomAnnotation(for: viewStore.state.destination, annotation: viewStore.state.annotation)
                    self.navigationController?.isNavigationBarHidden = true
                } else {
                    guard let userLocation = self.viewStore.state.userLocation else { return }
                    mapView.removeAnnotations(mapView.annotations)
                    mapView.centerToLocation(userLocation.coordinate, mode: .userLocation)
                    self.navigationController?.isNavigationBarHidden = false
                }
            }
            .store(in: &cancellables)
        
        //Show all Routes
        viewStore.publisher.selectedRouteIndex
            .receive(on: DispatchQueue.main)
            .sink { [weak self] selectedRouteIndex in
                guard let self = self,let selectedIndex = self.viewStore.state.selectedRouteIndex else {
                    self?.mapView.clearAllOverlays()
                    return }
                let routes = self.viewStore.state.routes
                let allCoords = allRoutesCoordinates(from: routes)
                let polylines = routes.map { $0.polyline }
                
                self.mapView.showAllRoutes(
                    routes: allCoords,
                    selectedIndex: selectedIndex,
                    polylines: polylines
                )
            }
            .store(in: &cancellables)

        viewStore.publisher.navigatingOverlay
            .receive(on: DispatchQueue.main)
            .sink { [weak self] navigatingOverlay in
                guard let self = self else { return }
                
                if self.viewStore.state.isNavigating {
                    mapView.userTrackingMode = .follow
                    if !hasChangedAngle {
                        guard let userLocation  = viewStore.state.userLocation else { return }
                        // Set camera facing user's heading
                        let camera = MKMapCamera(
                            lookingAtCenter: userLocation.coordinate,
                            fromDistance: 1800,
                            pitch: 0,                     // Optional: adds 3D angle for better nav view
                            heading: userLocation.course   // ← The magic: user's current direction in degrees
                        )
                        mapView.setCamera(camera, animated: true)
                        hasChangedAngle = true
                    }
                    guard let polyline = navigatingOverlay else {
                        self.mapView.clearAllOverlays()
                        return
                    }
                    self.mapView.showPolyline(polyline)
                    self.container.isHidden = false
                    
                    guard let instructions = self.viewStore.state.instructions,
                          !instructions.isEmpty else { return }
                    
                    let currentInstruction = instructions[0].instructions
                    print("Instructions Count : \(instructions.count)")
                    if instructions.count == 1,
                       let userLoc = self.viewStore.state.userLocation,
                       let dest = self.viewStore.state.destination {
                        
                        let userCL = CLLocation(latitude: userLoc.coordinate.latitude,
                                                longitude: userLoc.coordinate.longitude)
                        let destCL = CLLocation(latitude: dest.placemark.coordinate.latitude,
                                                longitude: dest.placemark.coordinate.longitude)
                        let distance = userCL.distance(from: destCL)
                        print("Distance is  : \(distance)")
                        
                        if distance <= 60 {
                            // send stop navigation action
                            self.viewStore.send(.stopNavigation)
                            
                            // after sheet dismisses, show alert
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                let alert = UIAlertController(
                                    title: "Destination Reached",
                                    message: "You’ve arrived at your destination.",
                                    preferredStyle: .alert
                                )
                                alert.addAction(UIAlertAction(title: "OK", style: .default))
                                self.present(alert, animated: true)
                            }
                        }
                    } else {
                        // Render current step instruction
                        if !currentInstruction.isEmpty {
                            self.instruction.arrangedSubviews.forEach { $0.removeFromSuperview() }
                            
                            if let stepInfo = instructions.first {
                                let instructionView = InstructionView()
                                instructionView.configure(with: stepInfo) // ✅ Configure using StepInfo
                                self.instruction.addArrangedSubview(instructionView)
                            }
                        }
                    }
                } else {
                    self.container.isHidden = true
                    self.mapView.clearAllOverlays()
                }
            }
            .store(in: &cancellables)

    }
    
    func configureSheet(presentingVC: UIViewController, destination: MKMapItem) {
        
        let searchVC = RoutesViewController(destination: destination, newMapVC: self, viewStore: self.viewStore)
        let navVC = UINavigationController(rootViewController: searchVC)
        navVC.isModalInPresentation = true
        
        // Sheet config
        if let sheet = navVC.sheetPresentationController {
            sheet.preferredCornerRadius = 20
            sheet.detents = [
                .custom(identifier: .init("customDetent"), resolver: { context in
                    return 100
                }),
                .medium(),
                .large()
            ]
            sheet.largestUndimmedDetentIdentifier = .large
            sheet.prefersGrabberVisible = true
            sheet.selectedDetentIdentifier = .medium
        }
        presentingVC.present(navVC, animated: true)
    }
    
    func dismissSheet() {
        dismiss(animated: true) {
        }
    }
    
    func setupMapView() {
        view.addSubview(mapView)
        mapView.delegate = self
        mapView.mapVC = self
        mapView.translatesAutoresizingMaskIntoConstraints = false
        mapView.enablePolylineSelection(vstore: store)
        NSLayoutConstraint.activate([
            mapView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            mapView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            mapView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            mapView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }
    
    func startLocationServices() {
        locationManager.delegate = self
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
    }
    
    func setupSearchBar() {
        navigationController?.navigationBar.backgroundColor = .black
        self.navigationItem.titleView = searchBar
        searchBar.delegate = self
        searchBar.placeholder = "Search Location"
        searchBar.searchTextField.textColor = .white
        searchBar.tintColor = .systemBlue
    }
    
    func setupTableView() {
        view.addSubview(tableView)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
}

extension MapViewController {
    
    func addPolylineTapRecognizer() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleMapTap(_:)))
        tap.cancelsTouchesInView = false
        mapView.addGestureRecognizer(tap)
    }
    
    @objc private func handleMapTap(_ gesture: UITapGestureRecognizer) {
        let touchPt = gesture.location(in: mapView)
        let coord = mapView.convert(touchPt, toCoordinateFrom: mapView)
        let tapPoint = MKMapPoint(coord)
        
        let maxMeters = meters(fromPixels: 22, at: touchPt)
        var nearestDistance = Double.greatestFiniteMagnitude
        var nearestPolyline: MKPolyline?
        
        for overlay in mapView.overlays {
            guard let poly = overlay as? MKPolyline else { continue }
            let distance = distance(from: tapPoint, to: poly)
            
            if distance < nearestDistance {
                nearestDistance = distance
                nearestPolyline = poly
            }
        }
        
        if let selected = nearestPolyline, nearestDistance <= maxMeters {
            print("Tapped polyline: \(selected), distance: \(nearestDistance)")
            highlightPolyline(selected)
        }
    }
    
    private func meters(fromPixels px: CGFloat, at point: CGPoint) -> CLLocationDistance {
        let ptB = CGPoint(x: point.x + px, y: point.y)
        let coordA = mapView.convert(point, toCoordinateFrom: mapView)
        let coordB = mapView.convert(ptB, toCoordinateFrom: mapView)
        return MKMapPoint(coordA).distance(to: MKMapPoint(coordB))
    }
    
    private func distance(from pt: MKMapPoint, to poly: MKPolyline) -> CLLocationDistance {
        var minDistance = Double.greatestFiniteMagnitude
        
        let points = poly.points()
        for i in 0 ..< poly.pointCount - 1 {
            let ptA = points[i]
            let ptB = points[i+1]
            
            let dx = ptB.x - ptA.x
            let dy = ptB.y - ptA.y
            
            if dx == 0.0 && dy == 0.0 { continue }
            
            let u = ((pt.x - ptA.x) * dx + (pt.y - ptA.y) * dy) / (dx * dx + dy * dy)
            
            let closest: MKMapPoint
            if u < 0.0 {
                closest = ptA
            } else if u > 1.0 {
                closest = ptB
            } else {
                closest = MKMapPoint(x: ptA.x + u * dx, y: ptA.y + u * dy)
            }
            
            let distance = closest.distance(to: pt)
            minDistance = min(minDistance, distance)
        }
        
        return minDistance
    }
    
    private func highlightPolyline(_ selected: MKPolyline) {
        for overlay in mapView.overlays {
            guard let polyline = overlay as? MKPolyline else { continue }
            polyline.title = (polyline == selected) ? "selected" : "unselected"
        }
        
        // force redraw
        mapView.removeOverlays(mapView.overlays)
        mapView.addOverlays(mapView.overlays)
    }
}



class InstructionView: UIView {
    private let iconView = UIImageView()
    private let instructionLabel = UILabel()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
    
    private func setupUI() {
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .systemBlue
        
        instructionLabel.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        instructionLabel.textColor = .white
        instructionLabel.numberOfLines = 0
        
        let stack = UIStackView(arrangedSubviews: [iconView, instructionLabel])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.alignment = .center
        
        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28)
        ])
    }
    
        func configure(with step: MKRoute.Step) {
            instructionLabel.text = step.instructions
            iconView.image = UIImage(systemName: iconName(for: step))
        }
//    func configure(with step: StepInfo) {
//        instructionLabel.text = "\(step.distanceText) • \(step.instruction)"
//        iconView.image = UIImage(systemName: iconName(for: step.step))
//    }
    
}

func iconName(for step: MKRoute.Step) -> String {
    let instruction = step.instructions.lowercased()
    
    if instruction.contains("left") && instruction.contains("u-turn") {
        return "arrow.uturn.left"
    } else if instruction.contains("u-turn") {
        return "arrow.uturn.right"
    } else if instruction.contains("slight left") {
        return "arrow.up.left"
    } else if instruction.contains("slight right") {
        return "arrow.up.right"
    } else if instruction.contains("turn left") {
        return "arrow.turn.down.left"
    } else if instruction.contains("turn right") {
        return "arrow.turn.down.right"
    } else if instruction.contains("roundabout") {
        return "arrow.clockwise"
    } else if instruction.contains("merge") || instruction.contains("exit") {
        return "arrow.merge"
    } else if instruction.contains("continue") {
        return "arrow.up"
    } else if instruction.contains("destination") {
        return "mappin.circle"
    }
    
    return "arrow.up" // fallback
}
