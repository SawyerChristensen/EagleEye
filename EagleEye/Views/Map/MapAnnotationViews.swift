//
//  MapAnnotationViews.swift
//  EagleEye
//
//  The MapKit annotation models and their `MKAnnotationView` subclasses used by
//  `DistrictMapRepresentable`: representative portrait pins and country-leader
//  pins. Extracted from `DistrictMapView.swift` with no behavior change.
//

import SwiftUI
import MapKit
#if canImport(UIKit)
import UIKit

/// A pin for one of the user's House representatives.
final class RepresentativeAnnotation: NSObject, MKAnnotation {
    let representative: Representative
    let coordinate: CLLocationCoordinate2D
    var title: String? { representative.name }

    init(representative: Representative, coordinate: CLLocationCoordinate2D) {
        self.representative = representative
        self.coordinate = coordinate
    }
}

/// The annotation view for a representative or governor pin: a circular
/// portrait with a party-colored ring, falling back to colored initials until
/// (or unless) the photo loads.
///
/// This deliberately renders the portrait with a plain `UIImageView` and loads
/// it directly through `ImageCache`, rather than hosting a SwiftUI
/// `RepresentativePortrait` in a `UIHostingController`. A per-pin hosting
/// controller that's only added as a subview (never parented as a child view
/// controller) has an unreliable SwiftUI lifecycle inside a recycled
/// `MKAnnotationView` — its `.task` may never fire — so the on-demand photo
/// fetch silently never started. Driving the load ourselves sidesteps that and
/// is far lighter across hundreds of pins.
@MainActor
final class RepresentativePortraitAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "RepresentativePortrait"
    private static let diameter: CGFloat = 40

    private let placeholderView = UIView()
    private let initialsLabel = UILabel()
    private let imageView = UIImageView()

    /// The portrait to fetch when this pin becomes visible; set by `configure`,
    /// loaded lazily by `loadImageIfNeeded`.
    private var portraitURL: URL?
    /// The in-flight portrait load, cancelled when the view is reused for a
    /// different subject so a slow, stale fetch can't land on the wrong pin.
    private var loadTask: Task<Void, Never>?
    /// The URL a load is currently in flight for, so we don't start a second.
    private var loadingURL: URL?
    /// The URL the current image was loaded for, so a reuse for the same subject
    /// keeps the photo instead of flashing back to the placeholder.
    private var loadedURL: URL?

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        let bounds = CGRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter)
        frame = bounds
        backgroundColor = .clear
        centerOffset = .zero
        isAccessibilityElement = true
        accessibilityTraits = .button

        // Placeholder: a party-colored circle with white initials.
        placeholderView.frame = bounds
        placeholderView.layer.cornerRadius = Self.diameter / 2
        placeholderView.clipsToBounds = true
        placeholderView.layer.borderWidth = 3
        addSubview(placeholderView)

        initialsLabel.frame = bounds
        initialsLabel.textAlignment = .center
        initialsLabel.textColor = .white
        initialsLabel.font = .systemFont(ofSize: Self.diameter * 0.34, weight: .semibold)
        placeholderView.addSubview(initialsLabel)

        // Portrait, clipped to a circle with the same party-colored ring.
        imageView.frame = bounds
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = Self.diameter / 2
        imageView.layer.borderWidth = 3
        imageView.isHidden = true
        addSubview(imageView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Points the view at `representative`: applies its party color/initials and
    /// records the portrait to load. The photo itself is fetched lazily by
    /// `loadImageIfNeeded` once the pin is actually visible, so panning across a
    /// zoomed-out map (where hundreds of pins exist but are hidden) doesn't fire
    /// hundreds of simultaneous downloads and starve the shared URL session.
    /// Safe to call on a recycled view.
    func configure(with representative: Representative) {
        apply(
            name: representative.name,
            party: representative.party,
            portraitURL: representative.portraitURL,
            accessibilityLabel: "\(representative.name), \(representative.roleDescription)"
        )
    }

    /// Points the view at `governor`: the same portrait treatment as a
    /// representative pin, used for the governor pins shown at state zoom.
    func configure(with governor: Governor) {
        apply(
            name: governor.name,
            party: governor.party,
            portraitURL: governor.portraitURL,
            accessibilityLabel: "\(governor.name), \(governor.roleDescription)"
        )
    }

    /// Shared body of the `configure` overloads: applies the party
    /// color/initials, sets the VoiceOver label, and records the portrait to
    /// fetch lazily. Safe to call on a recycled view.
    private func apply(name: String, party: Party, portraitURL url: URL?, accessibilityLabel label: String) {
        let ringColor = UIColor(party.color).withAlphaComponent(0.6).cgColor
        placeholderView.backgroundColor = UIColor(party.color)
        placeholderView.layer.borderColor = ringColor
        imageView.layer.borderColor = ringColor
        initialsLabel.text = Self.initials(for: name)
        accessibilityLabel = label

        // Reused for the same subject — keep whatever's loaded or in flight.
        if url == portraitURL { return }

        // Different subject: reset and wait for the next `loadImageIfNeeded`.
        loadTask?.cancel()
        loadTask = nil
        portraitURL = url
        loadingURL = nil
        loadedURL = nil
        imageView.image = nil
        showPlaceholder()
    }

    /// Starts the portrait fetch if the pin has a portrait it hasn't already
    /// loaded or begun loading. Called when the pin becomes visible.
    func loadImageIfNeeded() {
        guard let url = portraitURL, loadedURL != url, loadingURL != url else { return }
        loadingURL = url
        loadTask = Task { [weak self] in
            let image = await ImageCache.shared.image(for: url)
            guard let self, !Task.isCancelled, self.portraitURL == url else { return }
            if let image {
                self.imageView.image = image
                self.loadedURL = url
                self.showImage()
            }
            if self.loadingURL == url { self.loadingURL = nil }
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        loadTask?.cancel()
        loadTask = nil
        portraitURL = nil
        loadingURL = nil
        loadedURL = nil
        imageView.image = nil
        showPlaceholder()
    }

    private func showImage() {
        imageView.isHidden = false
        placeholderView.isHidden = true
    }

    private func showPlaceholder() {
        imageView.isHidden = true
        placeholderView.isHidden = false
    }

    /// The first letter of up to the first two words of `name`, e.g. "JD".
    private static func initials(for name: String) -> String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
    }
}

/// A pin for a country's current head of state/government, shown at world
/// zoom level alongside the country outlines — see `CountryLeaderDirectory`.
final class CountryLeaderAnnotation: NSObject, MKAnnotation {
    let leader: CountryLeader
    let coordinate: CLLocationCoordinate2D
    var title: String? { leader.name }
    var subtitle: String? { leader.localizedTitle }

    init(leader: CountryLeader, coordinate: CLLocationCoordinate2D) {
        self.leader = leader
        self.coordinate = coordinate
    }
}

/// The annotation view for a country-leader pin: a generic person icon in a
/// neutral circle. Unlike the representative pins there's no portrait to
/// fetch, so the leader's name/title are shown via MapKit's own callout
/// (tapping the pin) instead of always-on labels, keeping the world map
/// legible with a pin in nearly every country.
@MainActor
final class LeaderAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "CountryLeader"
    private static let diameter: CGFloat = 26

    private let circleView = UIView()
    private let iconView = UIImageView()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        let bounds = CGRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter)
        frame = bounds
        backgroundColor = .clear
        centerOffset = .zero
        canShowCallout = true
        isAccessibilityElement = true
        accessibilityTraits = .button

        circleView.frame = bounds
        circleView.backgroundColor = .systemGray
        circleView.layer.cornerRadius = Self.diameter / 2
        circleView.layer.borderWidth = 2
        circleView.layer.borderColor = UIColor.white.withAlphaComponent(0.85).cgColor
        circleView.clipsToBounds = true
        addSubview(circleView)

        iconView.frame = bounds.insetBy(dx: Self.diameter * 0.22, dy: Self.diameter * 0.22)
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .white
        iconView.image = UIImage(systemName: "person.fill")
        circleView.addSubview(iconView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Points the view at `leader`: sets the VoiceOver label. The name/title
    /// callout text itself comes straight from `CountryLeaderAnnotation.title`/
    /// `.subtitle`, which MapKit reads automatically when `canShowCallout`.
    func configure(with leader: CountryLeader) {
        accessibilityLabel = "\(leader.name), \(leader.localizedTitle)"
    }
}
/// A pin for a state's governor, shown at state zoom alongside the state
/// outlines once the districts are too small to aim at — see `GovernorDirectory`.
final class GovernorAnnotation: NSObject, MKAnnotation {
    let governor: Governor
    let coordinate: CLLocationCoordinate2D
    var title: String? { governor.name }

    init(governor: Governor, coordinate: CLLocationCoordinate2D) {
        self.governor = governor
        self.coordinate = coordinate
    }
}

#endif
