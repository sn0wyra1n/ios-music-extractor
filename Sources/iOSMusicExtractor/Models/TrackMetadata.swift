import Foundation

struct TrackMetadata: Identifiable, Hashable {
    let id: UUID
    var artist: String
    var albumArtist: String?
    var album: String
    var title: String
    var trackNumber: Int?
    var discNumber: Int?
    var genre: String?
    var year: Int?
    var composer: String?
    var comments: String?
    var duration: TimeInterval?
    var bitrate: Int?
    var fileExtension: String
    var sourceURL: URL
    var artworkData: Data?

    init(
        id: UUID = UUID(),
        artist: String?,
        albumArtist: String? = nil,
        album: String?,
        title: String?,
        trackNumber: Int? = nil,
        discNumber: Int? = nil,
        genre: String? = nil,
        year: Int? = nil,
        composer: String? = nil,
        comments: String? = nil,
        duration: TimeInterval? = nil,
        bitrate: Int? = nil,
        fileExtension: String,
        sourceURL: URL,
        artworkData: Data? = nil
    ) {
        self.id = id
        self.artist = Self.fallback(artist, defaultValue: "Unknown Artist")
        self.albumArtist = Self.cleanOptional(albumArtist)
        self.album = Self.fallback(album, defaultValue: "Unknown Album")
        self.title = Self.fallback(title, defaultValue: sourceURL.deletingPathExtension().lastPathComponent.isEmpty ? "Unknown Track" : sourceURL.deletingPathExtension().lastPathComponent)
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.genre = Self.normalizeGenre(genre)
        self.year = year
        self.composer = Self.cleanOptional(composer)
        self.comments = Self.cleanOptional(comments)
        self.duration = duration
        self.bitrate = bitrate
        self.fileExtension = fileExtension.lowercased()
        self.sourceURL = sourceURL
        self.artworkData = artworkData
    }

    var normalizedArtist: String { artist.isEmpty ? "Unknown Artist" : artist }
    var normalizedAlbum: String { album.isEmpty ? "Unknown Album" : album }
    var normalizedTitle: String { title.isEmpty ? "Unknown Track" : title }
    var sourceBaseName: String { sourceURL.deletingPathExtension().lastPathComponent }
    var hasFallbackOnlyMetadata: Bool {
        normalizedArtist == "Unknown Artist"
            || normalizedAlbum == "Unknown Album"
            || normalizedTitle == sourceBaseName
    }

    var durationDisplay: String {
        guard let duration else { return "--:--" }
        let total = Int(duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var bitrateDisplay: String {
        guard let bitrate else { return "-" }
        return "\(bitrate) kbps"
    }

    private static func fallback(_ value: String?, defaultValue: String) -> String {
        guard let cleaned = cleanOptional(value), !cleaned.isEmpty else {
            return defaultValue
        }
        return cleaned
    }

    private static func normalizeGenre(_ value: String?) -> String? {
        guard let cleaned = cleanOptional(value) else { return nil }
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        let numericCandidate: String?
        if trimmed.allSatisfy({ $0.isNumber }) {
            numericCandidate = trimmed
        } else if trimmed.first == "(", trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast())
            numericCandidate = inner.allSatisfy({ $0.isNumber }) ? inner : nil
        } else {
            numericCandidate = nil
        }

        if let numericCandidate, let index = Int(numericCandidate), let mapped = id3GenreName(for: index) {
            return mapped
        }

        return trimmed
    }

    private static func id3GenreName(for index: Int) -> String? {
        let genres = [
            "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop", "Jazz", "Metal",
            "New Age", "Oldies", "Other", "Pop", "R&B", "Rap", "Reggae", "Rock", "Techno", "Industrial",
            "Alternative", "Ska", "Death Metal", "Pranks", "Soundtrack", "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk",
            "Fusion", "Trance", "Classical", "Instrumental", "Acid", "House", "Game", "Sound Clip", "Gospel", "Noise",
            "AlternRock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop", "Instrumental Rock", "Ethnic", "Gothic",
            "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk", "Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta",
            "Top 40", "Christian Rap", "Pop/Funk", "Jungle", "Native US", "Cabaret", "New Wave", "Psychadelic", "Rave", "Showtunes",
            "Trailer", "Lo-Fi", "Tribal", "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock",
            "Folk", "Folk-Rock", "National Folk", "Swing", "Fast Fusion", "Bebob", "Latin", "Revival", "Celtic", "Bluegrass",
            "Avantgarde", "Gothic Rock", "Progressive Rock", "Psychedelic Rock", "Symphonic Rock", "Slow Rock", "Big Band", "Chorus", "Easy Listening", "Acoustic",
            "Humour", "Speech", "Chanson", "Opera", "Chamber Music", "Sonata", "Symphony", "Booty Bass", "Primus", "Porn Groove",
            "Satire", "Slow Jam", "Club", "Tango", "Samba", "Folklore", "Ballad", "Power Ballad", "Rhythmic Soul", "Freestyle",
            "Duet", "Punk Rock", "Drum Solo", "Acapella", "Euro-House", "Dance Hall", "Goa", "Drum & Bass", "Club-House", "Hardcore",
            "Terror", "Indie", "BritPop", "Negerpunk", "Polsk Punk", "Beat", "Christian Gangsta Rap", "Heavy Metal", "Black Metal", "Crossover",
            "Contemporary Christian", "Christian Rock", "Merengue", "Salsa", "Thrash Metal", "Anime", "JPop", "Synthpop"
        ]
        guard genres.indices.contains(index) else { return nil }
        return genres[index]
    }

    private static func cleanOptional(_ value: String?) -> String? {
        guard let value else { return nil }
        let filteredScalars = value.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        let cleaned = String(String.UnicodeScalarView(filteredScalars)).trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}
