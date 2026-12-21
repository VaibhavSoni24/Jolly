use crate::db::{PlaylistRecord, TrackRecord};
use strsim::jaro_winkler;

fn normalize(s: &str) -> String {
    s.to_lowercase()
        .chars()
        .map(|c| if c.is_alphanumeric() || c.is_whitespace() { c } else { ' ' })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

pub fn fuzzy_score(query: &str, candidate: &str) -> f64 {
    let q = normalize(query);
    let c = normalize(candidate);
    if q.is_empty() || c.is_empty() {
        return 0.0;
    }
    if c == q {
        return 1.0;
    }
    if c.contains(&q) {
        let len_ratio = (q.len() as f64) / (c.len() as f64);
        return 0.85 + 0.14 * len_ratio;
    }
    let jw = jaro_winkler(&q, &c);
    let q_tokens: Vec<&str> = q.split_whitespace().collect();
    let c_tokens: Vec<&str> = c.split_whitespace().collect();
    let mut hits = 0usize;
    for qt in &q_tokens {
        if c_tokens.iter().any(|ct| ct.contains(qt) || jaro_winkler(qt, ct) > 0.86) {
            hits += 1;
        }
    }
    let token_score = (hits as f64) / (q_tokens.len().max(1) as f64);
    (jw * 0.55 + token_score * 0.45).min(0.99)
}

pub fn search_tracks(query: &str, tracks: &[TrackRecord], limit: usize) -> Vec<TrackRecord> {
    let q = normalize(query);
    if q.is_empty() {
        return tracks.iter().take(limit).cloned().collect();
    }
    let mut scored: Vec<(f64, &TrackRecord)> = tracks
        .iter()
        .filter_map(|t| {
            let title_score = fuzzy_score(&q, &t.title);
            let artist_score = fuzzy_score(&q, &t.artist) * 0.85;
            let combined = fuzzy_score(&q, &format!("{} {}", t.title, t.artist));
            let best = title_score.max(artist_score).max(combined);
            if best >= 0.52 {
                Some((best, t))
            } else {
                None
            }
        })
        .collect();
    scored.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal));
    scored.into_iter().take(limit).map(|(_, t)| t.clone()).collect()
}

pub fn search_playlists(query: &str, playlists: &[PlaylistRecord], limit: usize) -> Vec<PlaylistRecord> {
    let q = normalize(query);
    if q.is_empty() {
        return playlists.iter().take(limit).cloned().collect();
    }
    let mut scored: Vec<(f64, &PlaylistRecord)> = playlists
        .iter()
        .filter_map(|p| {
            let s = fuzzy_score(&q, &p.name);
            if s >= 0.55 {
                Some((s, p))
            } else {
                None
            }
        })
        .collect();
    scored.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal));
    scored.into_iter().take(limit).map(|(_, p)| p.clone()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_track(id: i64, title: &str, artist: &str) -> TrackRecord {
        TrackRecord {
            id,
            path: format!("/music/{id}.m4a"),
            title: title.to_string(),
            artist: artist.to_string(),
            album: String::new(),
            format: ".m4a".to_string(),
            duration_ms: 210_000,
            size_bytes: 4_000_000,
            date_added: 1_700_000_000,
            art_path: None,
            source_label: "Local".to_string(),
        }
    }

    #[test]
    fn fuzzy_finds_typo_and_partial() {
        let tracks = vec![
            sample_track(1, "Flower in a Hurricane", "Blame the Youth"),
            sample_track(2, "Golden Hour", "JVKE"),
            sample_track(3, "Midnight City", "M83"),
        ];
        let res = search_tracks("flwer huricane", &tracks, 5);
        assert!(!res.is_empty());
        assert_eq!(res[0].id, 1);
    }
}
