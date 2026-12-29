import Foundation

/// Synced lyrics from LRCLIB, which is free and doesn't ask for a key.
///
/// A track with no synced lyrics, an instrumental, or no network all end the
/// same way: the scene simply doesn't show any words. Nothing here should
/// ever put an error on someone's wallpaper.
final class LyricsProvider {
    private let session: URLSession
    private var memory: [String: [LyricLine]] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.httpAdditionalHeaders = ["User-Agent": "Vinyl (macOS desktop app)"]
        session = URLSession(configuration: config)
    }

    func lyrics(for track: Track, completion: @escaping ([LyricLine]) -> Void) {
        let key = "\(track.artist)|\(track.title)|\(Int(track.duration))"
        if let hit = memory[key] { completion(hit); return }
        let file = cacheDirectory("Lyrics").appendingPathComponent(stableHash(key) + ".lrc")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            let lines = parseLRC(text)
            memory[key] = lines; completion(lines); return
        }
        func finish(_ lrc: String?) {
            let lines = lrc.map(parseLRC) ?? []
            // Only real hits go to disk. A miss might be a flaky network or a
            // song nobody has transcribed yet, and neither should be permanent.
            if let lrc, !lines.isEmpty { try? lrc.write(to: file, atomically: true, encoding: .utf8) }
            if self.memory.count > 12 { self.memory.removeAll() }
            self.memory[key] = lines
            DispatchQueue.main.async { completion(lines) }
        }
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            URLQueryItem(name: "artist_name", value: primaryArtist(track.artist)),
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))),
        ]
        guard let url = comps.url else { finish(nil); return }
        session.dataTask(with: url) { data, response, _ in
            if let data, (response as? HTTPURLResponse)?.statusCode == 200,
               let lrc = self.syncedLyrics(from: data) {
                finish(lrc); return
            }
            self.search(track, finish)
        }.resume()
    }

    /// The exact-match endpoint is fussy about album names ("Graduation" vs
    /// "Graduation (Deluxe)"), so a miss falls through to search and we pick
    /// the closest duration ourselves.
    private func search(_ track: Track, _ finish: @escaping (String?) -> Void) {
        var comps = URLComponents(string: "https://lrclib.net/api/search")!
        comps.queryItems = [
            URLQueryItem(name: "track_name", value: cleanTitle(track.title)),
            URLQueryItem(name: "artist_name", value: primaryArtist(track.artist)),
        ]
        guard let url = comps.url else { finish(nil); return }
        session.dataTask(with: url) { data, _, _ in
            guard let data,
                  let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
            else { finish(nil); return }
            let candidates = results.compactMap { r -> (String, Double)? in
                guard let lrc = r["syncedLyrics"] as? String, !lrc.isEmpty,
                      (r["instrumental"] as? Bool) != true else { return nil }
                let d = (r["duration"] as? NSNumber)?.doubleValue ?? 0
                return (lrc, abs(d - track.duration))
            }
            // A different edit of the song will drift out of sync within a
            // verse, which looks worse than showing nothing.
            guard let best = candidates.min(by: { $0.1 < $1.1 }), best.1 <= 8 else {
                finish(nil); return
            }
            finish(best.0)
        }.resume()
    }

    private func syncedLyrics(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["instrumental"] as? Bool) != true,
              let lrc = json["syncedLyrics"] as? String, !lrc.isEmpty else { return nil }
        return lrc
    }
}

func primaryArtist(_ artist: String) -> String {
    artist.components(separatedBy: ", ").first?
        .components(separatedBy: " & ").first ?? artist
}

/// Strips the suffixes catalogue names carry and lyric databases don't.
func cleanTitle(_ title: String) -> String {
    var t = title
    for marker in [" (feat.", " (featuring", " [feat.", " - Remaster", " (Remaster",
                   " - Single Version", " - Album Version", " (Deluxe", " - Live"] {
        if let r = t.range(of: marker, options: .caseInsensitive) {
            t = String(t[..<r.lowerBound])
        }
    }
    return t.trimmingCharacters(in: .whitespaces)
}

/// LRC, including repeated timestamps on one line and centisecond fractions
/// written either way. Blank lines are kept as gaps, because an instrumental
/// break should clear the wall rather than leave the last line hanging.
func parseLRC(_ text: String) -> [LyricLine] {
    var offset: TimeInterval = 0
    var lines: [LyricLine] = []
    let stamp = try? NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]")
    for raw in text.components(separatedBy: .newlines) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.lowercased().hasPrefix("[offset:") {
            let value = line.dropFirst(8).dropLast()
            offset = (Double(value) ?? 0) / 1000
            continue
        }
        guard let stamp else { continue }
        let ns = line as NSString
        let matches = stamp.matches(in: line, range: NSRange(location: 0, length: ns.length))
        guard let last = matches.last else { continue }
        let words = ns.substring(from: last.range.location + last.range.length)
            .trimmingCharacters(in: .whitespaces)
        for m in matches {
            let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let seconds = Double(ns.substring(with: m.range(at: 2))) ?? 0
            var fraction: Double = 0
            if m.range(at: 3).location != NSNotFound {
                let digits = ns.substring(with: m.range(at: 3))
                fraction = (Double(digits) ?? 0) / pow(10, Double(digits.count))
            }
            lines.append(LyricLine(time: minutes * 60 + seconds + fraction + offset, text: words))
        }
    }
    lines.sort { $0.time < $1.time }
    // Consecutive duplicates are common in choruses written out longhand.
    var out: [LyricLine] = []
    for l in lines {
        if let prev = out.last, abs(prev.time - l.time) < 0.05 { continue }
        out.append(l)
    }
    return out.contains { !$0.text.isEmpty } ? out : []
}
