////
////  RoutesCell.swift
////  ParkOneNavigation
////
////  Created by Gajinder Singh on 20/08/25.
////
//import UIKit
//import MapKit
//class RouteCell: UITableViewCell {
//
//    private let timeLabel = UILabel()
//    private let detailsLabel = UILabel()
//    private let noteLabel = UILabel()
//    private let goButton = UIButton(type: .system)
//    private let warningIcon = UIImageView()
//    var onGoTapped: (() -> Void)?
//
//    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
//        super.init(style: style, reuseIdentifier: reuseIdentifier)
//        setupUI()
//    }
//
//    required init?(coder: NSCoder) {
//        fatalError("init(coder:) has not been implemented")
//    }
//
//    private func setupUI() {
//        let stack = UIStackView(arrangedSubviews: [timeLabel, detailsLabel])
//        stack.axis = .vertical
//        stack.spacing = 4
//
//        goButton.setTitle("GO", for: .normal)
//        goButton.setTitleColor(.white, for: .normal)
//        goButton.backgroundColor = .systemGreen
//        goButton.layer.cornerRadius = 10
//        goButton.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
//        goButton.translatesAutoresizingMaskIntoConstraints = false
//        goButton.contentEdgeInsets = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
//        goButton.addTarget(self, action: #selector(handleGoTapped), for: .touchUpInside)
//        
//        contentView.addSubview(stack)
//        contentView.addSubview(goButton)
//
//        stack.translatesAutoresizingMaskIntoConstraints = false
//
//        NSLayoutConstraint.activate([
//            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
//            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
//            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
//            stack.trailingAnchor.constraint(equalTo: goButton.leadingAnchor, constant: -10),
//
//            goButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
//            goButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
//            goButton.widthAnchor.constraint(equalToConstant: 60),
//            goButton.heightAnchor.constraint(equalToConstant: 44),
//
//        ])
//
//        timeLabel.font = .boldSystemFont(ofSize: 24)
//        detailsLabel.font = .systemFont(ofSize: 14)
//        detailsLabel.textColor = .gray
//    }
//
//    @objc private func handleGoTapped() {
//            onGoTapped?()
//        }
//    
//    func configure(with route: MKRoute, arrivalTime: Date) {
//        let travelTime = Int(route.expectedTravelTime / 60)
//        let distance = Int(route.distance / 1000)
//        let formatter = DateFormatter()
//        formatter.timeStyle = .short
//        let eta = formatter.string(from: arrivalTime)
//
//        timeLabel.text = "\(travelTime) min"
//        detailsLabel.text = "\(eta) ETA · \(distance) km"
//    }
//}
//

//
//  RouteCell.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 20/08/25.
//

import UIKit
import MapKit

class RouteCell: UITableViewCell {

    private let timeLabel = UILabel()
    private let detailsLabel = UILabel()
    private let noteLabel = UILabel()
    private let warningIcon = UIImageView()
    private let goButton = UIButton(type: .system)

    var onGoTapped: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        // Time + details stacked vertically
        let textStack = UIStackView(arrangedSubviews: [timeLabel, detailsLabel, noteLabel])
        textStack.axis = .vertical
        textStack.spacing = 4
        textStack.translatesAutoresizingMaskIntoConstraints = false

        // Warning icon (optional, hidden by default)
        warningIcon.image = UIImage(systemName: "exclamationmark.triangle.fill")
        warningIcon.tintColor = .systemOrange
        warningIcon.isHidden = true
        warningIcon.translatesAutoresizingMaskIntoConstraints = false

        // GO Button
        goButton.setTitle("GO", for: .normal)
        goButton.setTitleColor(.white, for: .normal)
        goButton.backgroundColor = .systemGreen
        goButton.layer.cornerRadius = 10
        goButton.titleLabel?.font = UIFont.boldSystemFont(ofSize: 16)
        goButton.translatesAutoresizingMaskIntoConstraints = false
        goButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)
        goButton.addTarget(self, action: #selector(handleGoTapped), for: .touchUpInside)

        contentView.addSubview(textStack)
        contentView.addSubview(warningIcon)
        contentView.addSubview(goButton)

        NSLayoutConstraint.activate([
            warningIcon.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            warningIcon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            warningIcon.widthAnchor.constraint(equalToConstant: 20),
            warningIcon.heightAnchor.constraint(equalToConstant: 20),

            textStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            textStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            textStack.trailingAnchor.constraint(equalTo: goButton.leadingAnchor, constant: -10),

            goButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            goButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            goButton.widthAnchor.constraint(equalToConstant: 60),
            goButton.heightAnchor.constraint(equalToConstant: 36)
        ])

        // Label styling
        timeLabel.font = .boldSystemFont(ofSize: 20)
        detailsLabel.font = .systemFont(ofSize: 14)
        detailsLabel.textColor = .gray
        noteLabel.font = .systemFont(ofSize: 12)
        noteLabel.textColor = .systemRed
        noteLabel.isHidden = true
    }

    @objc private func handleGoTapped() {
        onGoTapped?()
    }

    func configure(distance: String, eta: String, arrival: Date, transport: MKDirectionsTransportType) {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        
        let arrivalString = formatter.string(from: arrival)
        
        timeLabel.text = eta
        detailsLabel.text = "\(arrivalString) ETA · \(distance)"
    }


}
