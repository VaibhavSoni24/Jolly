use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum JollyIntentKind {
    PlayPause,
    Pause,
    Resume,
    Next,
    Previous,
    ShuffleOn,
    ShuffleOff,
    RepeatOff,
    RepeatAll,
    RepeatOne,
    VolumeUp,
    VolumeDown,
    VolumeSet,
    PlaySong,
    PlayPlaylist,
    IgnoreTrack,
    RestoreTrack,
    ConfirmYes,
    ConfirmNo,
    DownloadUrl,
    Unknown,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ParsedIntent {
    pub kind: JollyIntentKind,
    pub query: String,
    pub volume_percent: Option<u8>,
}

fn clean_input(raw: &str) -> String {
    let lower = raw.trim().to_lowercase();
    let stripped = lower
        .strip_prefix("hey jolly")
        .or_else(|| lower.strip_prefix("jolly"))
        .unwrap_or(&lower)
        .trim_start_matches(|c: char| c == ',' || c == ':' || c.is_whitespace())
        .trim_end_matches(|c: char| c == '.' || c == '!' || c == '?')
        .trim()
        .to_string();
    stripped
}

fn extract_youtube_url(raw: &str) -> Option<String> {
    for token in raw.split_whitespace() {
        let t = token.trim_matches(|c: char| c == '<' || c == '>' || c == '"' || c == '\'');
        if t.contains("youtube.com/") || t.contains("youtu.be/") || t.contains("music.youtube.com/") {
            return Some(t.to_string());
        }
    }
    None
}

fn extract_volume_number(text: &str) -> Option<u8> {
    for token in text.split_whitespace() {
        let digits: String = token.chars().filter(|c| c.is_ascii_digit()).collect();
        if let Ok(val) = digits.parse::<u16>() {
            return Some(val.min(100) as u8);
        }
    }
    None
}

pub fn parse_intent(raw_text: &str) -> ParsedIntent {
    if let Some(url) = extract_youtube_url(raw_text) {
        return ParsedIntent {
            kind: JollyIntentKind::DownloadUrl,
            query: url,
            volume_percent: None,
        };
    }

    let text = clean_input(raw_text);
    if text.is_empty() {
        return ParsedIntent {
            kind: JollyIntentKind::Unknown,
            query: String::new(),
            volume_percent: None,
        };
    }

    // Confirmations
    if matches!(
        text.as_str(),
        "yes" | "yeah" | "yep" | "yup" | "sure" | "ok" | "okay" | "confirm" | "download it" | "do it"
    ) {
        return ParsedIntent {
            kind: JollyIntentKind::ConfirmYes,
            query: text,
            volume_percent: None,
        };
    }
    if matches!(text.as_str(), "no" | "nope" | "nah" | "cancel" | "never mind" | "nevermind") {
        return ParsedIntent {
            kind: JollyIntentKind::ConfirmNo,
            query: text,
            volume_percent: None,
        };
    }

    // Playback transport
    if matches!(text.as_str(), "pause" | "stop" | "stop music" | "pause music" | "be quiet") {
        return ParsedIntent {
            kind: JollyIntentKind::Pause,
            query: String::new(),
            volume_percent: None,
        };
    }
    if matches!(text.as_str(), "resume" | "continue" | "unpause" | "play" | "play music") {
        return ParsedIntent {
            kind: JollyIntentKind::Resume,
            query: String::new(),
            volume_percent: None,
        };
    }
    if matches!(text.as_str(), "play pause" | "play/pause" | "toggle") {
        return ParsedIntent {
            kind: JollyIntentKind::PlayPause,
            query: String::new(),
            volume_percent: None,
        };
    }
    if matches!(
        text.as_str(),
        "next" | "skip" | "next song" | "next track" | "skip song" | "skip this"
    ) {
        return ParsedIntent {
            kind: JollyIntentKind::Next,
            query: String::new(),
            volume_percent: None,
        };
    }
    if matches!(
        text.as_str(),
        "previous" | "prev" | "back" | "go back" | "previous song" | "previous track" | "last song"
    ) {
        return ParsedIntent {
            kind: JollyIntentKind::Previous,
            query: String::new(),
            volume_percent: None,
        };
    }

    // Shuffle
    if text == "shuffle on" || text == "turn on shuffle" || text == "enable shuffle" || text == "shuffle" {
        return ParsedIntent {
            kind: JollyIntentKind::ShuffleOn,
            query: String::new(),
            volume_percent: None,
        };
    }
    if text == "shuffle off" || text == "turn off shuffle" || text == "disable shuffle" {
        return ParsedIntent {
            kind: JollyIntentKind::ShuffleOff,
            query: String::new(),
            volume_percent: None,
        };
    }

    // Repeat
    if text.contains("repeat one") || text.contains("loop one") || text.contains("repeat this song") {
        return ParsedIntent {
            kind: JollyIntentKind::RepeatOne,
            query: String::new(),
            volume_percent: None,
        };
    }
    if text.contains("repeat all") || text == "repeat on" || text == "turn on repeat" || text == "loop all" {
        return ParsedIntent {
            kind: JollyIntentKind::RepeatAll,
            query: String::new(),
            volume_percent: None,
        };
    }
    if text.contains("repeat off") || text == "turn off repeat" || text == "disable repeat" {
        return ParsedIntent {
            kind: JollyIntentKind::RepeatOff,
            query: String::new(),
            volume_percent: None,
        };
    }

    // Volume
    if text.contains("volume up") || text == "louder" || text == "turn it up" || text == "increase volume" {
        return ParsedIntent {
            kind: JollyIntentKind::VolumeUp,
            query: String::new(),
            volume_percent: None,
        };
    }
    if text.contains("volume down") || text == "quieter" || text == "softer" || text == "turn it down" || text == "decrease volume" {
        return ParsedIntent {
            kind: JollyIntentKind::VolumeDown,
            query: String::new(),
            volume_percent: None,
        };
    }
    if text.contains("volume") {
        if let Some(pct) = extract_volume_number(&text) {
            return ParsedIntent {
                kind: JollyIntentKind::VolumeSet,
                query: String::new(),
                volume_percent: Some(pct),
            };
        }
    }

    // Ignore / Restore
    for prefix in ["not a song ", "ignore ", "move to ignored ", "hide "] {
        if let Some(rest) = text.strip_prefix(prefix) {
            return ParsedIntent {
                kind: JollyIntentKind::IgnoreTrack,
                query: rest.trim().to_string(),
                volume_percent: None,
            };
        }
    }
    if text == "not a song" || text == "ignore this" || text == "ignore current song" {
        return ParsedIntent {
            kind: JollyIntentKind::IgnoreTrack,
            query: String::new(),
            volume_percent: None,
        };
    }
    if let Some(rest) = text.strip_prefix("restore ") {
        return ParsedIntent {
            kind: JollyIntentKind::RestoreTrack,
            query: rest.trim().to_string(),
            volume_percent: None,
        };
    }

    // Playlist playback
    for prefix in ["play playlist ", "play the playlist ", "start playlist "] {
        if let Some(rest) = text.strip_prefix(prefix) {
            return ParsedIntent {
                kind: JollyIntentKind::PlayPlaylist,
                query: rest.trim().to_string(),
                volume_percent: None,
            };
        }
    }
    if let Some(before) = text.strip_suffix(" playlist") {
        if let Some(name) = before.strip_prefix("play ") {
            return ParsedIntent {
                kind: JollyIntentKind::PlayPlaylist,
                query: name.trim().to_string(),
                volume_percent: None,
            };
        }
    }

    // Play specific song
    for prefix in ["play song ", "play track ", "play "] {
        if let Some(rest) = text.strip_prefix(prefix) {
            let q = rest.trim();
            if !q.is_empty() {
                return ParsedIntent {
                    kind: JollyIntentKind::PlaySong,
                    query: q.to_string(),
                    volume_percent: None,
                };
            }
        }
    }

    ParsedIntent {
        kind: JollyIntentKind::Unknown,
        query: text,
        volume_percent: None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_voice_and_chat_intents() {
        assert_eq!(parse_intent("Hey Jolly, pause").kind, JollyIntentKind::Pause);
        assert_eq!(parse_intent("skip this").kind, JollyIntentKind::Next);
        assert_eq!(parse_intent("shuffle on").kind, JollyIntentKind::ShuffleOn);
        assert_eq!(parse_intent("repeat one").kind, JollyIntentKind::RepeatOne);

        let vol = parse_intent("set volume to 65%");
        assert_eq!(vol.kind, JollyIntentKind::VolumeSet);
        assert_eq!(vol.volume_percent, Some(65));

        let song = parse_intent("Play Flower in a Hurricane");
        assert_eq!(song.kind, JollyIntentKind::PlaySong);
        assert_eq!(song.query, "flower in a hurricane");

        let pl = parse_intent("play playlist Marvel");
        assert_eq!(pl.kind, JollyIntentKind::PlayPlaylist);
        assert_eq!(pl.query, "marvel");

        assert_eq!(parse_intent("yes").kind, JollyIntentKind::ConfirmYes);
        assert_eq!(parse_intent("no").kind, JollyIntentKind::ConfirmNo);

        let dl = parse_intent("https://youtu.be/dQw4w9WgXcQ");
        assert_eq!(dl.kind, JollyIntentKind::DownloadUrl);
    }
}
