import SwiftUI
import MapKit

// The detail map keeps its overlays while the chart cursor moves. Only the cursor
// annotation changes; panning does not rebuild the SwiftUI map content.
struct RideMapView: NSViewRepresentable {
    let ride: Ride
    var selectedTrackIndex: Int? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> DetailMapView {
        let map = DetailMapView()
        map.delegate = context.coordinator
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = true
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        return map
    }

    func updateNSView(_ map: DetailMapView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.ride?.id != ride.id || coordinator.ride?.trackPoints != ride.trackPoints ||
            coordinator.ride?.loopSegment != ride.loopSegment {
            coordinator.ride = ride
            coordinator.coords = ride.trackPoints.map {
                wgs84ToGcj02(CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng))
            }
            map.removeOverlays(map.overlays)
            map.removeAnnotations(map.annotations)
            coordinator.cursor = nil
            let coords = coordinator.coords
            if !coords.isEmpty {
                let halo = MKPolyline(coordinates: coords, count: coords.count)
                halo.title = "halo"
                map.addOverlay(halo)
                map.addOverlay(MKPolyline(coordinates: coords, count: coords.count))
                if let segment = ride.loopSegment,
                   segment.startIdx >= 0, segment.endIdx > segment.startIdx, segment.endIdx < coords.count {
                    let points = Array(coords[segment.startIdx...segment.endIdx])
                    let loop = MKPolyline(coordinates: points, count: points.count)
                    loop.title = "loop"
                    map.addOverlay(loop)
                }
                coordinator.addMarker(to: map, coordinate: coords[0], title: "起")
                if coords.count > 1 { coordinator.addMarker(to: map, coordinate: coords[coords.count - 1], title: "终") }
            }
            if let region = cameraPosition(for: coords).region { map.setRegion(region, animated: false) }
        }
        if let index = selectedTrackIndex, coordinator.coords.indices.contains(index) {
            if let cursor = coordinator.cursor {
                cursor.coordinate = coordinator.coords[index]
            } else {
                let cursor = MKPointAnnotation()
                cursor.title = "当前位置"
                cursor.coordinate = coordinator.coords[index]
                coordinator.cursor = cursor
                map.addAnnotation(cursor)
            }
        } else if let cursor = coordinator.cursor {
            map.removeAnnotation(cursor)
            coordinator.cursor = nil
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var ride: Ride?
        var coords: [CLLocationCoordinate2D] = []
        var cursor: MKPointAnnotation?

        func addMarker(to map: MKMapView, coordinate: CLLocationCoordinate2D, title: String) {
            let marker = MKPointAnnotation()
            marker.coordinate = coordinate
            marker.title = title
            map.addAnnotation(marker)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolylineRenderer(polyline: line)
            renderer.lineCap = .round
            renderer.lineJoin = .round
            switch line.title {
            case "halo": renderer.strokeColor = .white.withAlphaComponent(0.9); renderer.lineWidth = 9
            case "loop": renderer.strokeColor = NSColor(AppTheme.accentBlue); renderer.lineWidth = 7
            default: renderer.strokeColor = NSColor(AppTheme.primary); renderer.lineWidth = 5
            }
            return renderer
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            let title = annotation.title ?? nil
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: "ridePoint") ??
                MKAnnotationView(annotation: annotation, reuseIdentifier: "ridePoint")
            view.annotation = annotation
            view.canShowCallout = false
            let isCursor = title == "当前位置"
            let size: CGFloat = isCursor ? 20 : 14
            let color = isCursor ? AppTheme.primary : title == "起" ? AppTheme.secondary : AppTheme.danger
            view.image = NSImage(size: NSSize(width: size + 4, height: size + 4), flipped: false) { rect in
                NSColor.white.setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
                NSColor(color).setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 3)).fill()
                return true
            }
            view.displayPriority = isCursor ? .required : .defaultHigh
            view.zPriority = isCursor ? .max : .defaultUnselected
            view.setAccessibilityLabel(title)
            return view
        }
    }
}

final class DetailMapView: MKMapView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        // MapKit's internal views normally consume wheel events before they reach
        // the outer page. Route these events directly to this responder instead.
        let target = super.hitTest(point)
        if NSApp.currentEvent?.type == .scrollWheel, target != nil { return self }
        return target
    }

    override func scrollWheel(with event: NSEvent) {
        enclosingScrollView?.scrollWheel(with: event)
    }
}
