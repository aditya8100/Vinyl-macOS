import AppKit
import Foundation

func stableHash(_ s: String) -> String {
    var h: UInt64 = 1469598103934665603
    for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
    return String(h, radix: 16)
}

func cacheDirectory(_ name: String) -> URL {
    let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSTemporaryDirectory())
    let dir = base.appendingPathComponent("Vinyl/\(name)", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

func decodeImage(_ data: Data, maxPixel: Int = 1200) -> CGImage? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let opts: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        kCGImageSourceCreateThumbnailWithTransform: true,
    ]
    return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
}

/// Cover art, from wherever the player will give it up.
///
/// Spotify hands over a URL. Apple Music usually gives the bytes directly,
/// but streamed tracks sometimes arrive without local artwork, so there's a
/// fallback to Apple's public catalogue search — no account, and it only
/// runs when the player itself had nothing.
final class ArtworkProvider {
    private let session: URLSession
    private var memory: [String: CGImage] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)
    }

    /// `musicBytes` is called only if we actually need Apple Music's own art,
    /// since asking for it costs an Apple Event.
    func artwork(for track: Track, musicBytes: @escaping () -> Data?,
                 completion: @escaping (CGImage?) -> Void) {
        let cacheKey = "\(track.source.rawValue)|\(track.albumArtist)|\(track.artist)|\(track.album)"
        if let hit = memory[cacheKey] { completion(hit); return }
        let file = cacheDirectory("Artwork").appendingPathComponent(stableHash(cacheKey) + ".img")
        if let data = try? Data(contentsOf: file), let image = decodeImage(data) {
            memory[cacheKey] = image; completion(image); return
        }
        func finish(_ data: Data?) {
            guard let data, let image = decodeImage(data) else {
                DispatchQueue.main.async { completion(nil) }; return
            }
            try? data.write(to: file, options: .atomic)
            if self.memory.count > 6 { self.memory.removeAll() }
            self.memory[cacheKey] = image
            DispatchQueue.main.async { completion(image) }
        }
        if track.source == .music, let bytes = musicBytes(), decodeImage(bytes) != nil {
            finish(bytes); return
        }
        if let url = track.artworkURL {
            session.dataTask(with: url) { data, _, _ in
                if let data, decodeImage(data) != nil { finish(data) }
                else { self.catalogueArtwork(for: track, finish) }
            }.resume()
            return
        }
        catalogueArtwork(for: track, finish)
    }

    private func catalogueArtwork(for track: Track, _ finish: @escaping (Data?) -> Void) {
        let artist = track.albumArtist.isEmpty ? track.artist : track.albumArtist
        // Searching by song finds the right record far more often than searching
        // by album does — the catalogue's album ranking is frankly odd.
        let term = "\(artist) \(cleanTitle(track.title))"
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "25"),
        ]
        guard let url = comps.url else { finish(nil); return }
        session.dataTask(with: url) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]], !results.isEmpty
            else { finish(nil); return }
            func norm(_ x: String) -> String {
                x.lowercased().filter { $0.isLetter || $0.isNumber }
            }
            let scored = results.map { r -> ([String: Any], Int) in
                var score = 0
                let album = norm(r["collectionName"] as? String ?? "")
                let who = norm(r["artistName"] as? String ?? "")
                let song = norm(r["trackName"] as? String ?? "")
                if album == norm(track.album), !album.isEmpty { score += 8 }
                else if album.hasPrefix(norm(track.album)), !track.album.isEmpty { score += 4 }
                if who == norm(artist) || who == norm(track.artist) { score += 5 }
                if song == norm(track.title) { score += 4 }
                else if song.hasPrefix(norm(cleanTitle(track.title))) { score += 2 }
                return (r, score)
            }
            // A wrong cover is worse than the house sleeve.
            guard let winner = scored.max(by: { $0.1 < $1.1 }), winner.1 >= 5 else { finish(nil); return }
            let best = winner.0
            guard let small = best["artworkUrl100"] as? String,
                  let artURL = URL(string: small.replacingOccurrences(of: "100x100bb", with: "1200x1200bb"))
            else { finish(nil); return }
            self.session.dataTask(with: artURL) { data, _, _ in finish(data) }.resume()
        }.resume()
    }
}
