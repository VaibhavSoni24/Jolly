use once_cell::sync::OnceCell;
use rusqlite::{params, Connection};
use serde::{Deserialize, Serialize};
use std::sync::Mutex;

static DB: OnceCell<Mutex<Connection>> = OnceCell::new();

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrackRecord {
    pub id: i64,
    pub path: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub format: String,
    pub duration_ms: i64,
    pub size_bytes: i64,
    pub date_added: i64,
    pub art_path: Option<String>,
    pub source_label: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlaylistRecord {
    pub id: i64,
    pub name: String,
    pub cover_path: Option<String>,
    pub created_at: i64,
    pub track_count: i64,
    pub total_duration_ms: i64,
}

pub fn init_db(db_path: &str) -> Result<(), String> {
    if DB.get().is_some() {
        return Ok(());
    }
    let conn = Connection::open(db_path).map_err(|e| format!("Failed to open SQLite: {e}"))?;
    conn.execute_batch(
        "
        PRAGMA journal_mode = WAL;
        PRAGMA foreign_keys = ON;

        CREATE TABLE IF NOT EXISTS tracks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            path TEXT NOT NULL UNIQUE,
            title TEXT NOT NULL,
            artist TEXT NOT NULL DEFAULT 'Unknown Artist',
            album TEXT NOT NULL DEFAULT '',
            format TEXT NOT NULL DEFAULT '.m4a',
            duration_ms INTEGER NOT NULL DEFAULT 0,
            size_bytes INTEGER NOT NULL DEFAULT 0,
            date_added INTEGER NOT NULL DEFAULT 0,
            art_path TEXT,
            source_label TEXT NOT NULL DEFAULT 'Local Audio'
        );

        CREATE TABLE IF NOT EXISTS ignored_tracks (
            path TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            source_label TEXT NOT NULL DEFAULT 'Audio File',
            duration_ms INTEGER NOT NULL DEFAULT 0,
            size_bytes INTEGER NOT NULL DEFAULT 0,
            ignored_at INTEGER NOT NULL
        );

        CREATE TABLE IF NOT EXISTS playlists (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            cover_path TEXT,
            created_at INTEGER NOT NULL
        );

        CREATE TABLE IF NOT EXISTS playlist_tracks (
            playlist_id INTEGER NOT NULL,
            track_id INTEGER NOT NULL,
            position INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (playlist_id, track_id),
            FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
            FOREIGN KEY (track_id) REFERENCES tracks(id) ON DELETE CASCADE
        );
        ",
    )
    .map_err(|e| format!("Failed to initialize schema: {e}"))?;

    let _ = DB.set(Mutex::new(conn));
    Ok(())
}

fn with_db<F, T>(f: F) -> Result<T, String>
where
    F: FnOnce(&mut Connection) -> Result<T, String>,
{
    let mutex = DB
        .get()
        .ok_or_else(|| "Database not initialized. Call init_database first.".to_string())?;
    let mut guard = mutex
        .lock()
        .map_err(|e| format!("Database mutex poisoned: {e}"))?;
    f(&mut guard)
}

pub fn upsert_tracks(tracks: &[TrackRecord]) -> Result<usize, String> {
    with_db(|conn| {
        let tx = conn
            .transaction()
            .map_err(|e| format!("Transaction error: {e}"))?;
        let mut count = 0usize;
        {
            let mut stmt = tx
                .prepare(
                    "
                    INSERT INTO tracks (path, title, artist, album, format, duration_ms, size_bytes, date_added, art_path, source_label)
                    VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
                    ON CONFLICT(path) DO UPDATE SET
                        title = excluded.title,
                        artist = excluded.artist,
                        album = excluded.album,
                        format = excluded.format,
                        duration_ms = excluded.duration_ms,
                        size_bytes = excluded.size_bytes,
                        date_added = excluded.date_added,
                        art_path = COALESCE(excluded.art_path, tracks.art_path),
                        source_label = excluded.source_label
                    ",
                )
                .map_err(|e| format!("Prepare error: {e}"))?;
            for t in tracks {
                stmt.execute(params![
                    t.path,
                    t.title,
                    t.artist,
                    t.album,
                    t.format,
                    t.duration_ms,
                    t.size_bytes,
                    t.date_added,
                    t.art_path,
                    t.source_label,
                ])
                .map_err(|e| format!("Upsert track error: {e}"))?;
                count += 1;
            }
        }
        tx.commit().map_err(|e| format!("Commit error: {e}"))?;
        Ok(count)
    })
}

pub fn get_active_tracks(sort_by: &str, ascending: bool) -> Result<Vec<TrackRecord>, String> {
    with_db(|conn| {
        let order_col = match sort_by {
            "date_added" => "t.date_added",
            "size" => "t.size_bytes",
            _ => "LOWER(t.title)",
        };
        let dir = if ascending { "ASC" } else { "DESC" };
        let sql = format!(
            "
            SELECT t.id, t.path, t.title, t.artist, t.album, t.format,
                   t.duration_ms, t.size_bytes, t.date_added, t.art_path, t.source_label
            FROM tracks t
            WHERE NOT EXISTS (
                SELECT 1 FROM ignored_tracks i WHERE i.path = t.path
            )
            ORDER BY {order_col} {dir}
            "
        );
        let mut stmt = conn.prepare(&sql).map_err(|e| format!("Query error: {e}"))?;
        let rows = stmt
            .query_map([], |row| {
                Ok(TrackRecord {
                    id: row.get(0)?,
                    path: row.get(1)?,
                    title: row.get(2)?,
                    artist: row.get(3)?,
                    album: row.get(4)?,
                    format: row.get(5)?,
                    duration_ms: row.get(6)?,
                    size_bytes: row.get(7)?,
                    date_added: row.get(8)?,
                    art_path: row.get(9)?,
                    source_label: row.get(10)?,
                })
            })
            .map_err(|e| format!("Map error: {e}"))?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r.map_err(|e| format!("Row error: {e}"))?);
        }
        Ok(out)
    })
}

pub fn ignore_track(track_path: &str, now_ts: i64) -> Result<(), String> {
    with_db(|conn| {
        let mut stmt = conn
            .prepare("SELECT title, source_label, duration_ms, size_bytes FROM tracks WHERE path = ?1")
            .map_err(|e| format!("Prepare error: {e}"))?;
        let meta = stmt
            .query_row(params![track_path], |row| {
                Ok((
                    row.get::<_, String>(0)?,
                    row.get::<_, String>(1)?,
                    row.get::<_, i64>(2)?,
                    row.get::<_, i64>(3)?,
                ))
            })
            .unwrap_or_else(|_| (track_path.to_string(), "Audio File".to_string(), 0, 0));

        conn.execute(
            "
            INSERT INTO ignored_tracks (path, title, source_label, duration_ms, size_bytes, ignored_at)
            VALUES (?1, ?2, ?3, ?4, ?5, ?6)
            ON CONFLICT(path) DO UPDATE SET ignored_at = excluded.ignored_at
            ",
            params![track_path, meta.0, meta.1, meta.2, meta.3, now_ts],
        )
        .map_err(|e| format!("Ignore insert error: {e}"))?;
        Ok(())
    })
}

pub fn restore_track(track_path: &str) -> Result<(), String> {
    with_db(|conn| {
        conn.execute(
            "DELETE FROM ignored_tracks WHERE path = ?1",
            params![track_path],
        )
        .map_err(|e| format!("Restore error: {e}"))?;
        Ok(())
    })
}

pub fn rename_track(track_path: &str, new_title: &str) -> Result<(), String> {
    with_db(|conn| {
        conn.execute(
            "UPDATE tracks SET title = ?1 WHERE path = ?2",
            params![new_title, track_path],
        )
        .map_err(|e| format!("Rename error: {e}"))?;
        Ok(())
    })
}

pub fn delete_track(track_path: &str) -> Result<(), String> {
    with_db(|conn| {
        conn.execute("DELETE FROM tracks WHERE path = ?1", params![track_path])
            .map_err(|e| format!("Delete track error: {e}"))?;
        conn.execute(
            "DELETE FROM ignored_tracks WHERE path = ?1",
            params![track_path],
        )
        .map_err(|e| format!("Delete ignored error: {e}"))?;
        Ok(())
    })
}

pub fn get_ignored_tracks() -> Result<Vec<TrackRecord>, String> {
    with_db(|conn| {
        let mut stmt = conn
            .prepare(
                "
                SELECT COALESCE(t.id, 0), i.path, i.title,
                       COALESCE(t.artist, i.source_label),
                       COALESCE(t.album, ''),
                       COALESCE(t.format, '.m4a'),
                       i.duration_ms, i.size_bytes, i.ignored_at,
                       t.art_path, i.source_label
                FROM ignored_tracks i
                LEFT JOIN tracks t ON t.path = i.path
                ORDER BY i.ignored_at DESC
                ",
            )
            .map_err(|e| format!("Query error: {e}"))?;
        let rows = stmt
            .query_map([], |row| {
                Ok(TrackRecord {
                    id: row.get(0)?,
                    path: row.get(1)?,
                    title: row.get(2)?,
                    artist: row.get(3)?,
                    album: row.get(4)?,
                    format: row.get(5)?,
                    duration_ms: row.get(6)?,
                    size_bytes: row.get(7)?,
                    date_added: row.get(8)?,
                    art_path: row.get(9)?,
                    source_label: row.get(10)?,
                })
            })
            .map_err(|e| format!("Map error: {e}"))?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r.map_err(|e| format!("Row error: {e}"))?);
        }
        Ok(out)
    })
}

pub fn create_playlist(
    name: &str,
    cover_path: Option<&str>,
    track_ids: &[i64],
    created_at: i64,
) -> Result<i64, String> {
    with_db(|conn| {
        let tx = conn
            .transaction()
            .map_err(|e| format!("Transaction error: {e}"))?;
        tx.execute(
            "INSERT INTO playlists (name, cover_path, created_at) VALUES (?1, ?2, ?3)",
            params![name, cover_path, created_at],
        )
        .map_err(|e| format!("Insert playlist error: {e}"))?;
        let playlist_id = tx.last_insert_rowid();
        {
            let mut stmt = tx
                .prepare(
                    "INSERT OR IGNORE INTO playlist_tracks (playlist_id, track_id, position) VALUES (?1, ?2, ?3)",
                )
                .map_err(|e| format!("Prepare playlist_tracks error: {e}"))?;
            for (idx, tid) in track_ids.iter().enumerate() {
                stmt.execute(params![playlist_id, tid, idx as i64])
                    .map_err(|e| format!("Insert playlist_track error: {e}"))?;
            }
        }
        tx.commit().map_err(|e| format!("Commit error: {e}"))?;
        Ok(playlist_id)
    })
}

pub fn update_playlist(
    playlist_id: i64,
    name: &str,
    cover_path: Option<&str>,
    track_ids: &[i64],
) -> Result<(), String> {
    with_db(|conn| {
        let tx = conn
            .transaction()
            .map_err(|e| format!("Transaction error: {e}"))?;
        tx.execute(
            "UPDATE playlists SET name = ?1, cover_path = ?2 WHERE id = ?3",
            params![name, cover_path, playlist_id],
        )
        .map_err(|e| format!("Update playlist error: {e}"))?;
        tx.execute(
            "DELETE FROM playlist_tracks WHERE playlist_id = ?1",
            params![playlist_id],
        )
        .map_err(|e| format!("Clear playlist_tracks error: {e}"))?;
        {
            let mut stmt = tx
                .prepare(
                    "INSERT OR IGNORE INTO playlist_tracks (playlist_id, track_id, position) VALUES (?1, ?2, ?3)",
                )
                .map_err(|e| format!("Prepare playlist_tracks error: {e}"))?;
            for (idx, tid) in track_ids.iter().enumerate() {
                stmt.execute(params![playlist_id, tid, idx as i64])
                    .map_err(|e| format!("Insert playlist_track error: {e}"))?;
            }
        }
        tx.commit().map_err(|e| format!("Commit error: {e}"))?;
        Ok(())
    })
}

pub fn add_track_to_playlist(playlist_id: i64, track_id: i64) -> Result<(), String> {
    with_db(|conn| {
        let next_pos: i64 = conn
            .query_row(
                "SELECT COALESCE(MAX(position), -1) + 1 FROM playlist_tracks WHERE playlist_id = ?1",
                params![playlist_id],
                |row| row.get(0),
            )
            .unwrap_or(0);
        conn.execute(
            "INSERT OR IGNORE INTO playlist_tracks (playlist_id, track_id, position) VALUES (?1, ?2, ?3)",
            params![playlist_id, track_id, next_pos],
        )
        .map_err(|e| format!("Add track to playlist error: {e}"))?;
        Ok(())
    })
}

pub fn remove_track_from_playlist(playlist_id: i64, track_id: i64) -> Result<(), String> {
    with_db(|conn| {
        conn.execute(
            "DELETE FROM playlist_tracks WHERE playlist_id = ?1 AND track_id = ?2",
            params![playlist_id, track_id],
        )
        .map_err(|e| format!("Remove track from playlist error: {e}"))?;
        Ok(())
    })
}

pub fn delete_playlist(playlist_id: i64) -> Result<(), String> {
    with_db(|conn| {
        conn.execute("DELETE FROM playlists WHERE id = ?1", params![playlist_id])
            .map_err(|e| format!("Delete playlist error: {e}"))?;
        Ok(())
    })
}

pub fn get_playlists(sort_by: &str) -> Result<Vec<PlaylistRecord>, String> {
    with_db(|conn| {
        let order = match sort_by {
            "recent" => "p.created_at DESC",
            _ => "LOWER(p.name) ASC",
        };
        let sql = format!(
            "
            SELECT p.id, p.name, p.cover_path, p.created_at,
                   COUNT(t.id) AS track_count,
                   COALESCE(SUM(t.duration_ms), 0) AS total_duration_ms
            FROM playlists p
            LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
            LEFT JOIN tracks t ON t.id = pt.track_id
                 AND NOT EXISTS (SELECT 1 FROM ignored_tracks i WHERE i.path = t.path)
            GROUP BY p.id
            ORDER BY {order}
            "
        );
        let mut stmt = conn.prepare(&sql).map_err(|e| format!("Query error: {e}"))?;
        let rows = stmt
            .query_map([], |row| {
                Ok(PlaylistRecord {
                    id: row.get(0)?,
                    name: row.get(1)?,
                    cover_path: row.get(2)?,
                    created_at: row.get(3)?,
                    track_count: row.get(4)?,
                    total_duration_ms: row.get(5)?,
                })
            })
            .map_err(|e| format!("Map error: {e}"))?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r.map_err(|e| format!("Row error: {e}"))?);
        }
        Ok(out)
    })
}

pub fn get_playlist_tracks(playlist_id: i64) -> Result<Vec<TrackRecord>, String> {
    with_db(|conn| {
        let mut stmt = conn
            .prepare(
                "
                SELECT t.id, t.path, t.title, t.artist, t.album, t.format,
                       t.duration_ms, t.size_bytes, t.date_added, t.art_path, t.source_label
                FROM playlist_tracks pt
                INNER JOIN tracks t ON t.id = pt.track_id
                WHERE pt.playlist_id = ?1
                  AND NOT EXISTS (SELECT 1 FROM ignored_tracks i WHERE i.path = t.path)
                ORDER BY pt.position ASC
                ",
            )
            .map_err(|e| format!("Query error: {e}"))?;
        let rows = stmt
            .query_map(params![playlist_id], |row| {
                Ok(TrackRecord {
                    id: row.get(0)?,
                    path: row.get(1)?,
                    title: row.get(2)?,
                    artist: row.get(3)?,
                    album: row.get(4)?,
                    format: row.get(5)?,
                    duration_ms: row.get(6)?,
                    size_bytes: row.get(7)?,
                    date_added: row.get(8)?,
                    art_path: row.get(9)?,
                    source_label: row.get(10)?,
                })
            })
            .map_err(|e| format!("Map error: {e}"))?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r.map_err(|e| format!("Row error: {e}"))?);
        }
        Ok(out)
    })
}
