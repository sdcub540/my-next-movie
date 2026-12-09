import SwiftUI

private let maxCastMembersShown = 15
private let castPhotoSize: CGFloat = 80
private let castTextMaxLines = 2
private let providerLogoSize: CGFloat = 50
private let providerLogoCornerRadius: CGFloat = 10
private let providerNameMaxLines = 2
private let recommendedCardWidth: CGFloat = 130

/// Trailer, cast, streaming services and similar movies under the overview.
/// Every section shows up only when it has data.
struct MovieDetailSections: View {
    let details: MovieDetails

    var body: some View {
        VStack(alignment: .leading, spacing: spacingExtraLarge) {
            if let trailerAddress = trailerURL(details) {
                TrailerButton(trailerAddress: trailerAddress)
            }
            if !details.credits.cast.isEmpty {
                CastSection(cast: Array(details.credits.cast.prefix(maxCastMembersShown)))
            }
            if hasWatchProviders(regionProviders) {
                WhereToWatchSection(providers: regionProviders)
            }
            if !details.recommendations.results.isEmpty {
                MoreLikeThisSection(movies: details.recommendations.results)
            }
        }
        .padding(.horizontal)
    }

    private var regionProviders: CountryWatchProviders {
        return watchProviders(details, regionCode: watchRegionCode)
    }
}

private struct SectionTitle: View {
    let title: String

    var body: some View {
        Text(title).font(.title3.bold())
    }
}

/// Opens the trailer on YouTube.
private struct TrailerButton: View {
    let trailerAddress: URL

    var body: some View {
        Link(destination: trailerAddress) {
            Label("Watch Trailer", systemImage: symbolNamePlay)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

private struct CastSection: View {
    let cast: [CastMember]

    var body: some View {
        VStack(alignment: .leading, spacing: spacingMedium) {
            SectionTitle(title: "Cast")
            castRow
        }
    }

    private var castRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: spacingLarge) {
                ForEach(cast) { castMember in CastMemberView(castMember: castMember) }
            }
        }
        .scrollClipDisabled()
    }
}

/// Round photo, the actor's name and the character under it.
private struct CastMemberView: View {
    let castMember: CastMember

    var body: some View {
        VStack(spacing: spacingExtraSmall) {
            photo
            Text(castMember.name)
                .font(.caption.weight(.semibold))
                .lineLimit(castTextMaxLines)
            Text(castMember.character)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(castTextMaxLines)
        }
        .multilineTextAlignment(.center)
        .frame(width: castPhotoSize)
    }

    /// `AsyncImage` shows the placeholder also when the actor has no photo.
    private var photo: some View {
        AsyncImage(url: profileURL(castMember)) { loadedImage in
            loadedImage.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: symbolNamePerson)
                .font(.title)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
        .frame(width: castPhotoSize, height: castPhotoSize)
        .clipShape(Circle())
    }
}

private struct WhereToWatchSection: View {
    let providers: CountryWatchProviders

    var body: some View {
        VStack(alignment: .leading, spacing: spacingMedium) {
            SectionTitle(title: "Where to Watch")
            ProviderGroup(title: "Stream", providers: providers.flatrate ?? [])
            ProviderGroup(title: "Rent", providers: providers.rent ?? [])
            ProviderGroup(title: "Buy", providers: providers.buy ?? [])
            // TMDB terms of use require this credit.
            Text("Streaming data from JustWatch")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

/// One kind of service, e.g. "Stream", as a row that scrolls sideways.
private struct ProviderGroup: View {
    let title: String
    let providers: [WatchProvider]

    @ViewBuilder
    var body: some View {
        if !providers.isEmpty {
            VStack(alignment: .leading, spacing: spacingSmall) {
                groupTitle
                providerRow
            }
        }
    }

    private var groupTitle: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private var providerRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: spacingMedium) {
                ForEach(providers) { provider in ProviderView(provider: provider) }
            }
        }
        .scrollClipDisabled()
    }
}

private struct ProviderView: View {
    let provider: WatchProvider

    var body: some View {
        VStack(spacing: spacingExtraSmall) {
            logo
            Text(provider.providerName)
                .font(.caption2)
                .lineLimit(providerNameMaxLines)
                .multilineTextAlignment(.center)
        }
        .frame(width: providerLogoSize + spacingLarge)
    }

    private var logo: some View {
        AsyncImage(url: logoURL(provider)) { loadedImage in
            loadedImage.resizable().scaledToFit()
        } placeholder: {
            Rectangle().fill(.quaternary)
        }
        .frame(width: providerLogoSize, height: providerLogoSize)
        .clipShape(RoundedRectangle(cornerRadius: providerLogoCornerRadius, style: .continuous))
    }
}

/// Recommended movies. Tapping one opens its details, like a card in the grid.
private struct MoreLikeThisSection: View {
    let movies: [Movie]

    var body: some View {
        VStack(alignment: .leading, spacing: spacingMedium) {
            SectionTitle(title: "More Like This")
            movieRow
        }
    }

    private var movieRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: spacingLarge) {
                ForEach(movies) { MovieGridItem(movie: $0).frame(width: recommendedCardWidth) }
            }
        }
        .scrollClipDisabled()
    }
}
