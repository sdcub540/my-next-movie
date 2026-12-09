import Foundation

private let minutesPerHour = 60
private let directorJob = "Director"
private let youTubeSite = "YouTube"
private let trailerVideoType = "Trailer"
private let youTubeWatchBaseURL = "https://www.youtube.com/watch?v="
private let tmdbProfileBaseURL = "https://image.tmdb.org/t/p/w185"
private let tmdbLogoBaseURL = "https://image.tmdb.org/t/p/w92"
private let defaultWatchRegionCode = "PL"
private let namesSeparator = ", "

/// Movie details from `/3/movie/{id}` with `append_to_response`.
struct MovieDetails: Decodable {
    let id: Int
    let tagline: String
    let runtime: Int?  // minutes, nil for announced movies
    let credits: Credits
    let videos: VideoList
    let releaseDates: ReleaseDateList
    let watchProviders: WatchProviderList
    let recommendations: TMDBMoviePage

    /// The JSON key "watch/providers" has a slash, so it cannot be a Swift field name.
    enum CodingKeys: String, CodingKey {
        case id
        case tagline
        case runtime
        case credits
        case videos
        case releaseDates
        case watchProviders = "watch/providers"
        case recommendations
    }
}

struct Credits: Decodable {
    let cast: [CastMember]
    let crew: [CrewMember]
}

struct CastMember: Decodable, Identifiable {
    let id: Int
    let name: String
    let character: String
    let profilePath: String?
}

struct CrewMember: Decodable {
    let id: Int
    let name: String
    let job: String
}

struct VideoList: Decodable {
    let results: [Video]
}

struct Video: Decodable {
    let key: String
    let site: String
    let type: String
    let official: Bool
}

struct ReleaseDateList: Decodable {
    let results: [CountryReleaseDates]
}

struct CountryReleaseDates: Decodable {
    let countryCode: String
    let releaseDates: [ReleaseDate]

    /// "iso_3166_1" turns into "iso31661" with `convertFromSnakeCase`.
    enum CodingKeys: String, CodingKey {
        case countryCode = "iso31661"
        case releaseDates
    }
}

struct ReleaseDate: Decodable {
    let certification: String
    let releaseDate: String  // "2026-10-17T00:00:00.000Z"
    let type: Int  // 2 and 3 are a cinema premiere
}

let releaseTypeTheatricalLimited = 2
let releaseTypeTheatrical = 3
let typicalCinemaRunInDays = 42
private let releaseDayLength = 10
private let notReleasedYet = -1

struct WatchProviderList: Decodable {
    let results: [String: CountryWatchProviders]  // key is a country code, e.g. "PL"
}

/// Lists are nil when TMDB has no service of that kind in the country.
struct CountryWatchProviders: Decodable {
    let link: String
    let flatrate: [WatchProvider]?
    let rent: [WatchProvider]?
    let buy: [WatchProvider]?
}

struct WatchProvider: Decodable, Identifiable {
    let providerId: Int
    let providerName: String
    let logoPath: String?

    var id: Int {
        return providerId
    }
}

/// Shown until the real details arrive.
let emptyMovieDetails = MovieDetails(
    id: 0,
    tagline: "",
    runtime: nil,
    credits: Credits(cast: [], crew: []),
    videos: VideoList(results: []),
    releaseDates: ReleaseDateList(results: []),
    watchProviders: WatchProviderList(results: [:]),
    recommendations: TMDBMoviePage(results: [])
)

let noWatchProviders = CountryWatchProviders(link: "", flatrate: nil, rent: nil, buy: nil)

/// Country from the phone settings, "PL" when there is none.
let watchRegionCode = Locale.current.region?.identifier ?? defaultWatchRegionCode

/// 136 -> "2h 16m", 45 -> "45m", unknown or 0 -> "".
func formattedRuntime(_ details: MovieDetails) -> String {
    let runtime = details.runtime ?? 0
    if runtime <= 0 {
        return ""
    }
    let hours = runtime / minutesPerHour
    let minutes = runtime % minutesPerHour
    if hours == 0 {
        return "\(minutes)m"
    }
    return "\(hours)h \(minutes)m"
}

/// Directors, each once, joined with ", ".
func directorNames(_ details: MovieDetails) -> String {
    var names: [String] = []
    for crewMember in details.credits.crew {
        if crewMember.job == directorJob && !names.contains(crewMember.name) {
            names.append(crewMember.name)
        }
    }
    return names.joined(separator: namesSeparator)
}

/// First non-empty age certification in the country, "" when there is none.
func ageCertification(_ details: MovieDetails, regionCode: String) -> String {
    for countryReleaseDates in details.releaseDates.results {
        if countryReleaseDates.countryCode == regionCode {
            return firstCertification(countryReleaseDates.releaseDates)
        }
    }
    return ""
}

private func firstCertification(_ releaseDates: [ReleaseDate]) -> String {
    for releaseDate in releaseDates {
        if !releaseDate.certification.isEmpty {
            return releaseDate.certification
        }
    }
    return ""
}

/// Key of a YouTube trailer. An official one wins, otherwise the first unofficial one.
func trailerKey(_ details: MovieDetails) -> String {
    var unofficialTrailerKey = ""
    for video in details.videos.results {
        if video.site != youTubeSite || video.type != trailerVideoType {
            continue
        }
        if video.official {
            return video.key
        }
        if unofficialTrailerKey.isEmpty {
            unofficialTrailerKey = video.key
        }
    }
    return unofficialTrailerKey
}

func trailerURL(_ details: MovieDetails) -> URL? {
    let key = trailerKey(details)
    if key.isEmpty {
        return nil
    }
    return URL(string: youTubeWatchBaseURL + key)
}

func hasTrailer(_ details: MovieDetails) -> Bool {
    return trailerURL(details) != nil
}

/// "1999 · ★ 8.2 · 2h 16m · 16", without the parts that are missing.
func movieFactsLine(_ movie: Movie, _ details: MovieDetails, regionCode: String) -> String {
    var parts = [yearAndRating(movie)]
    let runtime = formattedRuntime(details)
    if !runtime.isEmpty {
        parts.append(runtime)
    }
    let certification = ageCertification(details, regionCode: regionCode)
    if !certification.isEmpty {
        parts.append(certification)
    }
    return parts.joined(separator: textSeparator)
}

/// Services in the country, `noWatchProviders` when TMDB has none there.
func watchProviders(_ details: MovieDetails, regionCode: String) -> CountryWatchProviders {
    return details.watchProviders.results[regionCode] ?? noWatchProviders
}

func hasWatchProviders(_ countryProviders: CountryWatchProviders) -> Bool {
    let streamCount = countryProviders.flatrate?.count ?? 0
    let rentCount = countryProviders.rent?.count ?? 0
    let buyCount = countryProviders.buy?.count ?? 0
    return streamCount + rentCount + buyCount > 0
}

func profileURL(_ castMember: CastMember) -> URL? {
    return tmdbImageURL(baseURL: tmdbProfileBaseURL, imagePath: castMember.profilePath)
}

func logoURL(_ provider: WatchProvider) -> URL? {
    return tmdbImageURL(baseURL: tmdbLogoBaseURL, imagePath: provider.logoPath)
}

private func tmdbImageURL(baseURL: String, imagePath: String?) -> URL? {
    let path = imagePath ?? ""
    if path.isEmpty {
        return nil
    }
    return URL(string: baseURL + path)
}

/// A cinema premiere (type 2 or 3) in the country at most 42 days before today.
/// TMDB does not know showtimes, so a recent premiere means the movie is still on.
func isInCinemas(_ details: MovieDetails, regionCode: String, today: Date) -> Bool {
    for country in details.releaseDates.results where country.countryCode == regionCode {
        for release in country.releaseDates where isCinemaRelease(release) {
            let days = daysSinceReleaseDay(release.releaseDate, today: today)
            if days >= 0 && days <= typicalCinemaRunInDays {
                return true
            }
        }
    }
    return false
}

/// Days from the release day to today, -1 for an unreadable or future date.
/// The day is the first 10 characters, e.g. "2026-10-17".
func daysSinceReleaseDay(_ releaseDate: String, today: Date) -> Int {
    let releaseDay = String(releaseDate.prefix(releaseDayLength))
    let dayFormat = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    guard let releaseStart = try? dayFormat.parse(releaseDay) else {
        return notReleasedYet
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let todayStart = calendar.startOfDay(for: today)
    let days =
        calendar.dateComponents([.day], from: releaseStart, to: todayStart).day ?? notReleasedYet
    if days < 0 {
        return notReleasedYet
    }
    return days
}

private func isCinemaRelease(_ release: ReleaseDate) -> Bool {
    return release.type == releaseTypeTheatricalLimited || release.type == releaseTypeTheatrical
}
