//
//  MapViewController+extentions.swift
//  ParkOneNavigation
//
//  Created by Gajinder Singh on 20/08/25.
//

import Foundation
import UIKit
import MapKit
import CoreLocation

extension MapViewController: CLLocationManagerDelegate{
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        //Updating User Location
        guard let userLocation = locations.last else { return }
        viewStore.send(.setUserLocation(userLocation))
        if viewStore.state.isNavigating {
            viewStore.send(.updateRoute)
        }
//        // Center the map (simulate .follow)
//        let region = MKCoordinateRegion(
//            center: userLocation.coordinate,
//            latitudinalMeters: 500,
//            longitudinalMeters: 500
//        )
//        mapView.setRegion(region, animated: true)
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let direction = compassDirection(from: newHeading.trueHeading)
                
                guard direction != lastDirection else { return } // Only update if changed
                lastDirection = direction
                
                // Rotate map to match new heading
                let camera = mapView.camera
                camera.heading = newHeading.trueHeading
                mapView.setCamera(camera, animated: true)
    }
    
    func compassDirection(from heading: CLLocationDirection) -> String {
           switch heading {
           case 45..<135:   return "E"
           case 135..<225:  return "S"
           case 225..<315:  return "W"
           default:         return "N"
           }
       }
}

//MARK: MapView Delegates
extension MapViewController: MKMapViewDelegate {
    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let polyline = overlay as? MKPolyline {
            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = .systemBlue
//            renderer.lineWidth = (polyline.title == "selected") ? 6 : 4
            renderer.alpha = (polyline.title == "selected") ? 1.0 : 0.3
            return renderer
        }
        return MKOverlayRenderer(overlay: overlay)
    }

}

//MARK: SearchBar Delegates
extension MapViewController: UISearchBarDelegate {
    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
        searchBar.showsCancelButton = true
    }
    
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        if searchText.isEmpty {
            viewStore.send(.resetSearchResults)
        }
        viewStore.send(.updateQuery(searchText))
    }
    
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        searchBar.showsCancelButton = false
        searchBar.text = ""
        viewStore.send(.resetSearchResults)
    }
}

//MARK: TableView Delegates
extension MapViewController: UITableViewDelegate, UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if let results = viewStore.searchResults {
            return results.count
        }
        return 0
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let reuseID = "SearchCell"
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseID)
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: reuseID)

        if let results = viewStore.searchResults {
            let item = results[indexPath.row]
            cell.textLabel?.text = item.name
            cell.detailTextLabel?.text = item.placemark.title
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        searchBar.text = ""
        searchBar.resignFirstResponder()
        searchBar.showsCancelButton = false
        
        // First safely unwrap the results
        guard let results = viewStore.state.searchResults else { return }
        let destination = results[indexPath.row]
        viewStore.send(.setDestination(destination))
        viewStore.send(.resetSearchResults)
    }
    
}
