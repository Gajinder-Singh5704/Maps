//
//  RoutesViewController.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 20/08/25.
//

import UIKit
import MapKit
import ComposableArchitecture
import Combine

class RoutesViewController: UIViewController {
    
    let vstore: ViewStoreOf<MapFeature>
    var cancellables: Set<AnyCancellable> = []
    
    // MARK: - UI Elements
    private var carButton: UIButton!
    private var walkButton: UIButton!
    private var transitButton: UIButton!
    private var modeButtons: [UIButton] = []
    private let stackView = UIStackView()
    private let stackHeader = UIView()
    private let name: UILabel = {
        let label = UILabel()
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    private let address = UILabel()
    private let phoneNo: UILabel = {
        let label = UILabel()
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    private let closeButton = UIButton(type: .system)
    private let routesTableView = UITableView()
    private let noRoutesLabel = UILabel()
    
    // MARK: - State
    private let destination: MKMapItem
    private var routes: [MKRoute] = []
    private var transportType: MKDirectionsTransportType = .automobile
    private var locationCancellable: AnyCancellable?
    private var refreshTimer: Timer?
    
    // MARK: - Dependencies
    weak var newMapVC: MapViewController?
    
    // MARK: - Init
    init(destination: MKMapItem, newMapVC: MapViewController, viewStore:ViewStoreOf<MapFeature>) {
        self.destination = destination
        self.newMapVC = newMapVC
        self.vstore = viewStore
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.isNavigationBarHidden = true
        setupUI()
        bindState()
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = .white
        overrideUserInterfaceStyle = .light
        setupCloseButton()
        setupStackView()
        setupStackHeader()
        setupLabels()
        setupTransportModeButtons()
        setupRoutesTableView()
        setupPlaceholder()
    }
    
    private func setupStackView() {
        view.addSubview(stackView)
        stackView.axis = .vertical
        stackView.spacing = 10
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10)
        ])
    }
    
    private func setupCloseButton() {
        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.tintColor = .gray
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
        stackHeader.addSubview(closeButton)
        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: stackHeader.topAnchor),
            closeButton.trailingAnchor.constraint(equalTo: stackHeader.trailingAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 30),
            closeButton.heightAnchor.constraint(equalToConstant: 30)
        ])
    }
    
    private func setupStackHeader() {
        stackView.addArrangedSubview(stackHeader)
        stackHeader.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackHeader.heightAnchor.constraint(equalToConstant: 30)
        ])
    }
    
    private func setupLabels() {
        name.text = destination.name
        name.font = UIFont.boldSystemFont(ofSize: 35)
        stackView.addArrangedSubview(name)
        
        address.text = destination.placemark.title
        address.textColor = .gray
        address.numberOfLines = 2
        stackView.addArrangedSubview(address)
        
        phoneNo.text = destination.phoneNumber
        stackView.addArrangedSubview(phoneNo)
    }
    private func setupTransportModeButtons() {
        let modesStack = UIStackView()
        modesStack.axis = .horizontal
        modesStack.spacing = 10
        modesStack.distribution = .fillEqually
        
        carButton = createModeButton(icon: "car.fill", tag: 0)
        walkButton = createModeButton(icon: "figure.walk", tag: 1)
        transitButton = createModeButton(icon: "bus", tag: 2)
        
        modeButtons = [carButton, walkButton, transitButton]
        
        modeButtons.forEach { modesStack.addArrangedSubview($0) }
        stackView.addArrangedSubview(modesStack)
        
        // Default selection = Car
        updateModeSelection(selectedButton: carButton)
        vstore.send(.getRoutes(transportType: .automobile))
    }
    
    private func createModeButton(icon: String, tag: Int) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: icon), for: .normal)
        button.tintColor = .systemGray
        button.backgroundColor = .lightGray
        button.layer.cornerRadius = 10
        button.tag = tag
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addTarget(self, action: #selector(didSelectTransportMode(_:)), for: .touchUpInside)
        return button
    }
    
    private func updateModeSelection(selectedButton: UIButton) {
        for button in modeButtons {
            if button == selectedButton {
                button.tintColor = .white
                button.backgroundColor = .systemBlue
            } else {
                button.tintColor = .systemGray
                button.backgroundColor = .lightGray
            }
        }
    }
    
    // MARK: - Transport Mode Handling
    @objc private func didSelectTransportMode(_ sender: UIButton) {
        updateModeSelection(selectedButton: sender)
        
        switch sender.tag {
        case 0: vstore.send(.getRoutes(transportType: .automobile))
        case 1: vstore.send(.getRoutes(transportType: .walking))
        case 2: vstore.send(.getRoutes(transportType: .transit))
        default: break
        }
    }
    
    private func setupRoutesTableView() {
        stackView.addArrangedSubview(routesTableView)
        routesTableView.translatesAutoresizingMaskIntoConstraints = false
        routesTableView.dataSource = self
        routesTableView.delegate = self
        routesTableView.register(RouteCell.self, forCellReuseIdentifier: "RouteCell")
        routesTableView.isScrollEnabled = false
    }
    
    private func setupPlaceholder() {
        noRoutesLabel.text = "No routes available for this mode."
        noRoutesLabel.textColor = .darkGray
        noRoutesLabel.textAlignment = .center
        noRoutesLabel.isHidden = true
        view.addSubview(noRoutesLabel)
        noRoutesLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            noRoutesLabel.topAnchor.constraint(equalTo: stackView.bottomAnchor, constant: 10),
            noRoutesLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            noRoutesLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
    }
    
    // MARK: - State Binding
    private func bindState() {
        vstore.publisher.routeInfos
            .receive(on: DispatchQueue.main)
            .sink { [weak self] infos in
                guard let self = self else { return }
                if infos.isEmpty {
                    self.routesTableView.isHidden = true
                    self.noRoutesLabel.isHidden = false
                } else {
                    self.routesTableView.isHidden = false
                    self.noRoutesLabel.isHidden = true
                    let rowHeight: CGFloat = 80
                    let totalHeight = rowHeight * CGFloat(vstore.state.routeInfos.count)
                    
                    self.routesTableView.heightAnchor.constraint(equalToConstant: totalHeight)
                        .isActive = true
                    self.routesTableView.reloadData()
                }
            }
            .store(in: &cancellables)
        
        vstore.publisher.routeCellIndex
            .removeDuplicates()
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] index in
                guard let self = self else { return }
                let indexPath = IndexPath(row: index, section: 0)

                // Select visually
                self.routesTableView.selectRow(at: indexPath, animated: true, scrollPosition: .none)

                // Trigger didSelectRowAt logic if you want it to behave like a tap
                self.tableView(self.routesTableView, didSelectRowAt: indexPath)
                
                if let sheet = self.navigationController?.sheetPresentationController {
                    sheet.animateChanges {
                        sheet.selectedDetentIdentifier = .init(.medium)
                    }
                }
            }
            .store(in: &cancellables)

    }
    
    // MARK: - Actions
    @objc private func didTapClose() {
        vstore.send(.clearRoutes)
    }
}

extension RoutesViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return vstore.state.routeInfos.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "RouteCell", for: indexPath) as? RouteCell else {
            return UITableViewCell()
        }
        let info = vstore.state.routeInfos[indexPath.row]
        cell.configure(distance: info.distance,
                       eta: info.expectedTravelTime,
                       arrival: info.arrivalTime,
                       transport: info.transportType)
        cell.onGoTapped = { [weak self] in
            guard let self = self, let mapVC = newMapVC else { return }
            let navVC = StartNavigationViewController(viewStore: self.vstore, mapVC: mapVC)
            self.vstore.send(.startNavigation(indexPath.row))
            if let sheet = self.navigationController?.sheetPresentationController {
                sheet.animateChanges {
                    sheet.selectedDetentIdentifier = .init("customDetent")
                }
            }

            // Replace the current VC in the navigation stack
            if var viewControllers = self.navigationController?.viewControllers {
                viewControllers.removeLast()
                viewControllers.append(navVC)
                self.navigationController?.setViewControllers(viewControllers, animated: true)
            }
        }

        return cell
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        _ = vstore.state.routes
        if let sheet = self.navigationController?.sheetPresentationController {
            sheet.animateChanges {
                sheet.selectedDetentIdentifier = .init("customDetent")
            }
        }
        vstore.send(.selectRoute(indexPath.row))
    }
}

extension MKPolyline {
    var coordinates: [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pointCount)
        getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        return coords
    }
    
    var coordinatesArray: [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid,
                                              count: pointCount)
        getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        return coords
    }
}

func allRoutesCoordinates(from routes: [MKRoute]) -> [[CLLocationCoordinate2D]] {
    return routes.map { $0.polyline.coordinatesArray }
}
