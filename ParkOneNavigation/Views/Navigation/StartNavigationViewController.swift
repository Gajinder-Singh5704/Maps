//
//  NavigationViewViewController.swift
//  ParkOne
//
//  Created by Gajinder Singh on 25/06/25.
//

import UIKit
import MapKit
import CoreLocation
import Combine
import ComposableArchitecture

class StartNavigationViewController: UIViewController {
    
    let vstore: ViewStoreOf<MapFeature>
    private var cancellables: Set<AnyCancellable> = []
    let mapVC: MapViewController
    // MARK: - Init
    init(viewStore: ViewStoreOf<MapFeature>, mapVC: MapViewController) {
        self.mapVC = mapVC
        self.vstore = viewStore
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - UI Elements
    private let instructionLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 22, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor.darkGray
        label.textAlignment = .center
        label.layer.cornerRadius = 10
        label.layer.masksToBounds = true
        label.numberOfLines = 0
        label.text = "Starting navigation..."
        return label
    }()
    private let routeView = RouteView()
    private let tableView = UITableView()
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        setupRouteView()
        setupTableView()
        setupBindings()
    }
    
    // MARK: - Bindings
    private func setupBindings() {
        // 🔹 Update header when route info changes
        vstore.publisher.navigatingRouteInfo
            .receive(on: DispatchQueue.main)
            .sink { [weak self] info in
                guard let self = self, let info = info else { return }
                self.updateRouteHeader(info: info)
            }
            .store(in: &cancellables)

        // 🔹 Update steps table when navigatingRoute changes
        vstore.publisher.navigatingRoute
            .receive(on: DispatchQueue.main)
            .sink { [weak self] route in
                guard let self = self else { return }
                self.tableView.reloadData()
                if let firstInstruction = route?.steps.first(where: { !$0.instructions.isEmpty }) {
                    self.instructionLabel.text = firstInstruction.instructions
                }
            }
            .store(in: &cancellables)
    }
    
    private func updateRouteHeader(info: MapFeature.RouteInfo) {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm"
        let arrivalTime = formatter.string(from: info.arrivalTime)
        
        routeView.configure(
            arrival: arrivalTime,
            duration: info.expectedTravelTime,
            distance: info.distance
        )
    }
    
    // MARK: - UI Setup
    private func setupRouteView() {
        view.addSubview(routeView)
        routeView.translatesAutoresizingMaskIntoConstraints = false
        routeView.mapVC = self.mapVC
        routeView.customDelegate = self
        NSLayoutConstraint.activate([
            routeView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            routeView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            routeView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }
    
    private func setupTableView() {
        view.addSubview(tableView)
        tableView.dataSource = self
        tableView.register(RouteStepCell.self, forCellReuseIdentifier: RouteStepCell.identifier)
        tableView.separatorStyle = .singleLine
        tableView.separatorColor = .lightGray
        tableView.isScrollEnabled = true
        tableView.backgroundColor = .black
        tableView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: routeView.bottomAnchor, constant: 20),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
}

// MARK: - TableView
extension StartNavigationViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return vstore.navigatingRoute?.steps.count ?? 0
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let step = vstore.navigatingRoute?.steps[indexPath.row],
              let cell = tableView.dequeueReusableCell(withIdentifier: RouteStepCell.identifier, for: indexPath) as? RouteStepCell else {
            return UITableViewCell()
        }
        
        let distance = String(format: "%.0f m", step.distance)
        cell.configure(distance: distance, instruction: step.instructions)
        return cell
    }
}

// MARK: - RouteView Delegate
extension StartNavigationViewController: RouteViewDelegate {
    func didTapEndButton() {
        vstore.send(.stopNavigation)
        if var viewControllers = self.navigationController?.viewControllers {
            viewControllers.removeLast()
        }
    }
}
