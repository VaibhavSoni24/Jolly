use crate::db::{self, PlaylistRecord, TrackRecord};
use crate::intent::{self, ParsedIntent};
use crate::search;
use crate::whisper;

pub fn init_database(db_path: String) -> Result<(), String> {
    db::init_db(&db_path)
}

pub fn upsert_tracks(tracks: Vec<TrackRecord>) -> Result<usize, String> {
    db::upsert_tracks(&tracks)
}

pub fn get_active_tracks(sort_by: String, ascending: bool) -> Result<Vec<TrackRecord>, String> {
    db::get_active_tracks(&sort_by, ascending)
}

pub fn search_tracks(query: String, limit: u32) -> Result<Vec<TrackRecord>, String> {
    let all = db::get_active_tracks("title", true)?;
    Ok(search::search_tracks(&query, &all, limit as usize))
}

pub fn ignore_track(track_path: String, now_ts: i64) -> Result<(), String> {
    db::ignore_track(&track_path, now_ts)
}

pub fn restore_track(track_path: String) -> Result<(), String> {
    db::restore_track(&track_path)
}

pub fn rename_track(track_path: String, new_title: String) -> Result<(), String> {
    db::rename_track(&track_path, &new_title)
}

pub fn delete_track(track_path: String) -> Result<(), String> {
    db::delete_track(&track_path)
}

pub fn get_ignored_tracks() -> Result<Vec<TrackRecord>, String> {
    db::get_ignored_tracks()
}

pub fn create_playlist(
    name: String,
    cover_path: Option<String>,
    track_ids: Vec<i64>,
    created_at: i64,
) -> Result<i64, String> {
    db::create_playlist(&name, cover_path.as_deref(), &track_ids, created_at)
}

pub fn update_playlist(
    playlist_id: i64,
    name: String,
    cover_path: Option<String>,
    track_ids: Vec<i64>,
) -> Result<(), String> {
    db::update_playlist(playlist_id, &name, cover_path.as_deref(), &track_ids)
}

pub fn add_track_to_playlist(playlist_id: i64, track_id: i64) -> Result<(), String> {
    db::add_track_to_playlist(playlist_id, track_id)
}

pub fn remove_track_from_playlist(playlist_id: i64, track_id: i64) -> Result<(), String> {
    db::remove_track_from_playlist(playlist_id, track_id)
}

pub fn delete_playlist(playlist_id: i64) -> Result<(), String> {
    db::delete_playlist(playlist_id)
}

pub fn get_playlists(sort_by: String) -> Result<Vec<PlaylistRecord>, String> {
    db::get_playlists(&sort_by)
}

pub fn search_playlists(query: String, limit: u32) -> Result<Vec<PlaylistRecord>, String> {
    let all = db::get_playlists("name")?;
    Ok(search::search_playlists(&query, &all, limit as usize))
}

pub fn get_playlist_tracks(playlist_id: i64) -> Result<Vec<TrackRecord>, String> {
    db::get_playlist_tracks(playlist_id)
}

pub fn parse_command_intent(text: String) -> ParsedIntent {
    intent::parse_intent(&text)
}

pub fn configure_whisper_model(model_path: String) -> Result<(), String> {
    whisper::configure_whisper_model(&model_path)
}

pub fn transcribe_audio_pcm(samples: Vec<f32>) -> Result<String, String> {
    whisper::transcribe_pcm_f32(&samples)
}
