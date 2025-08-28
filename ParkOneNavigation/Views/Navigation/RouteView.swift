//
//  RouteView.swift
//  ParkOne
//
//  Created by Gajinder Singh on 25/06/25.
//

import UIKit
import ComposableArchitecture
class RouteView: UIView {

    private let arrivalLabel = RouteInfo()
    private let durationLabel = RouteInfo()
    private let distanceLabel = RouteInfo()
    private let endButton = UIButton()
    weak var customDelegate: RouteViewDelegate?
    
    private let stackView: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.distribution = .equalSpacing
        sv.alignment = .center
        sv.spacing = 24
        return sv
    }()
    
    weak var mapVC: MapViewController?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .white
        layer.cornerRadius = 10

        stackView.addArrangedSubview(arrivalLabel)
        stackView.addArrangedSubview(durationLabel)
        stackView.addArrangedSubview(distanceLabel)
        stackView.addArrangedSubview(endButton)

        endButton.translatesAutoresizingMaskIntoConstraints = false
        endButton.setTitle("End", for: .normal)
        endButton.layer.cornerRadius = 20
        endButton.addTarget(self, action: #selector(didTapEndBtn), for: .touchUpInside)
        endButton.backgroundColor = .red

        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            
            endButton.heightAnchor.constraint(equalToConstant: 50),
            endButton.widthAnchor.constraint(equalToConstant: 80)
        ])
    }

    @objc private func didTapEndBtn() {
        customDelegate?.didTapEndButton()
//        mapVC?.dismissSheet()
//        mapVC?.viewStore.send(.stopNavigation)
    }
    
    func configure(arrival: String, duration: String, distance: String) {
        arrivalLabel.configure(top: arrival, bottom: "arrival")
        durationLabel.configure(top: duration, bottom: "min")
        distanceLabel.configure(top: distance, bottom: "km")
    }
}


// MARK: - Reusable Column View
class RouteInfo: UIStackView {

    private let topLabel = UILabel()
    private let bottomLabel = UILabel()

    init() {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 4
        alignment = .center

        topLabel.font = .boldSystemFont(ofSize: 24)
        topLabel.textColor = .black

        bottomLabel.font = .systemFont(ofSize: 16)
        bottomLabel.textColor = .gray

        addArrangedSubview(topLabel)
        addArrangedSubview(bottomLabel)
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(top: String, bottom: String) {
        topLabel.text = top
        bottomLabel.text = bottom
    }
}

protocol RouteViewDelegate: AnyObject {
    func didTapEndButton()
}

#Preview{
    RouteView()
}
