import Foundation

/// What the language model understood from one sentence. TMDB finds the movies.
/// Field names match the JSON of the movie-filters function.
struct MovieFilters: Codable, Equatable {
    let genreIds: [Int]
    let fromYear: Int  // noYear when there is no lower limit
    let toYear: Int  // noYear when there is no upper limit
    let people: [String]
    let keywords: [String]
    let title: String
}

/// Stands for "no year limit".
let noYear = 0
/// The first movies are from the 1880s. An earlier year is a mistake of the model.
let earliestMovieYear = 1880
/// TMDB lists movies announced a few years ahead.
let yearsAheadOfToday = 5
/// At most this many genres, people and keywords. More filters find nothing.
let maxFilterValues = 3

private let yearRangeDash = "\u{2013}"
private let filtersSeparator = " \u{00B7} "

let noMovieFilters = MovieFilters(
    genreIds: [],
    fromYear: noYear,
    toYear: noYear,
    people: [],
    keywords: [],
    title: ""
)

/// The answer of the model made safe: only genres from `genreTable`, years in range
/// and in order, names trimmed without repeats, at most `maxFilterValues` of each.
func validatedFilters(_ filters: MovieFilters, currentYear: Int) -> MovieFilters {
    let latestYear = currentYear + yearsAheadOfToday
    var fromYear = yearInRange(filters.fromYear, latestYear: latestYear)
    var toYear = yearInRange(filters.toYear, latestYear: latestYear)
    if fromYear != noYear && toYear != noYear && fromYear > toYear {
        swap(&fromYear, &toYear)
    }
    return MovieFilters(
        genreIds: knownGenreIds(filters.genreIds),
        fromYear: fromYear,
        toYear: toYear,
        people: cleanedNames(filters.people),
        keywords: cleanedNames(filters.keywords),
        title: filters.title.trimmingCharacters(in: .whitespacesAndNewlines)
    )
}

func hasAnyFilter(_ filters: MovieFilters) -> Bool {
    if !filters.genreIds.isEmpty || !filters.people.isEmpty || !filters.keywords.isEmpty {
        return true
    }
    if filters.fromYear != noYear || filters.toYear != noYear {
        return true
    }
    return !filters.title.isEmpty
}

/// Movies with any of the genres and a release year in the range.
/// Without genres every genre matches, without years every year.
func moviesMatchingFilters(_ movies: [Movie], _ filters: MovieFilters) -> [Movie] {
    var matchingMovies: [Movie] = []
    for movie in movies {
        if matchesGenres(movie, filters.genreIds) && matchesYears(movie, filters) {
            matchingMovies.append(movie)
        }
    }
    return matchingMovies
}

/// "Comedy · 1990–1999 · Keanu Reeves", every filter there is.
func filtersSummary(_ filters: MovieFilters) -> String {
    var parts: [String] = []
    for genreId in filters.genreIds {
        parts.append(genreName(genreId))
    }
    let years = yearRangeText(fromYear: filters.fromYear, toYear: filters.toYear)
    if !years.isEmpty {
        parts.append(years)
    }
    parts += filters.people
    parts += filters.keywords
    if !filters.title.isEmpty {
        parts.append(filters.title)
    }
    return parts.joined(separator: filtersSeparator)
}

/// "1990–1999", "1990 or later", "up to 1999", "1994" or empty without years.
func yearRangeText(fromYear: Int, toYear: Int) -> String {
    if fromYear == noYear && toYear == noYear {
        return ""
    }
    if toYear == noYear {
        return "\(fromYear) or later"
    }
    if fromYear == noYear {
        return "up to \(toYear)"
    }
    if fromYear == toYear {
        return String(fromYear)
    }
    return String(fromYear) + yearRangeDash + String(toYear)
}

private func yearInRange(_ year: Int, latestYear: Int) -> Int {
    if year < earliestMovieYear || year > latestYear {
        return noYear
    }
    return year
}

private func knownGenreIds(_ genreIds: [Int]) -> [Int] {
    var knownIds: [Int] = []
    for genreId in genreIds {
        let isKnown = genreTable.contains { genre in genre.id == genreId }
        if isKnown && !knownIds.contains(genreId) && knownIds.count < maxFilterValues {
            knownIds.append(genreId)
        }
    }
    return knownIds
}

/// Trimmed names without empty ones and without repeats that differ only in letter case.
private func cleanedNames(_ names: [String]) -> [String] {
    var cleaned: [String] = []
    for name in names {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let isRepeated = cleaned.contains { $0.lowercased() == trimmedName.lowercased() }
        if !trimmedName.isEmpty && !isRepeated && cleaned.count < maxFilterValues {
            cleaned.append(trimmedName)
        }
    }
    return cleaned
}

private func matchesGenres(_ movie: Movie, _ genreIds: [Int]) -> Bool {
    if genreIds.isEmpty {
        return true
    }
    return movie.genreIds.contains { genreId in genreIds.contains(genreId) }
}

/// A movie without a known year matches only when there are no years.
private func matchesYears(_ movie: Movie, _ filters: MovieFilters) -> Bool {
    if filters.fromYear == noYear && filters.toYear == noYear {
        return true
    }
    guard let year = Int(releaseYear(movie)) else {
        return false
    }
    if filters.fromYear != noYear && year < filters.fromYear {
        return false
    }
    if filters.toYear != noYear && year > filters.toYear {
        return false
    }
    return true
}

/// The current year in the calendar of the device.
func yearOfToday() -> Int {
    return Calendar.current.component(.year, from: Date.now)
}
