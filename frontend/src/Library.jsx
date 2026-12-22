/* JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE). */
import { useEffect, useRef, useState } from 'react'
import { Pencil, Plus, LoaderCircle } from 'lucide-react'
import { actions, getJson, libraryActions } from './jukebox'
import { TrackRow } from './components'

const IS_REMOTE = window.location.pathname.startsWith('/remote')
const MAX_MB = 50   // wie MAX_MUSIC_BYTES im Server

// Lokale Musik: abspielen überall, hinzufügen und löschen nur über die Fernbedienung
export function LibraryView({ jb, enqueue, musicDir, notify }) {
  const [library, setLibrary] = useState(null)
  const [editing, setEditing] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(null)
  const [progress, setProgress] = useState(null)      // { done, total } während des Hochladens
  const fileInput = useRef(null)

  useEffect(() => { getJson('/api/library').then(data => data && setLibrary(data)) }, [jb.libraryRev])

  async function addFiles(event) {
    const files = [...(event.target.files || [])]
    event.target.value = ''
    if (!files.length) return
    let added = 0
    let existing = 0
    const failed = []
    for (const [index, file] of files.entries()) {
      setProgress({ done: index + 1, total: files.length })
      const result = file.size > MAX_MB * 1024 * 1024
        ? { error: `Höchstens ${MAX_MB} MB pro Datei` }
        : await libraryActions.add(file)
      if (!result?.error) added += 1
      else if (result.error === 'Schon vorhanden') existing += 1
      else failed.push(`„${file.name}“: ${result.error}`)
    }
    setProgress(null)
    const parts = []
    if (added) parts.push(`${added} ${added === 1 ? 'Song' : 'Songs'} hinzugefügt`)
    if (existing) parts.push(`${existing} schon vorhanden`)
    if (failed.length) parts.push(failed.length === 1 ? failed[0] : `${failed.length} fehlgeschlagen – ${failed[0]}`)
    notify(parts.join(' · '), failed.length || !added ? 'warn' : 'ok', failed.length ? 6000 : 3000)
  }

  async function remove(track) {
    if (confirmDelete !== track.id) { setConfirmDelete(track.id); return }
    setConfirmDelete(null)
    const result = await libraryActions.remove(track)
    if (result?.error) notify(result.error, 'warn', 4000)
    else notify(`„${track.title}“ gelöscht`)
  }

  return (
    <div className="library">
      <div className="head-row">
        <div>
          <h1>Lokale Musik {library && <span className="count">{library.length}</span>}</h1>
          <p className="muted">Dateien aus {musicDir} auf dem Jukebox-Gerät.</p>
        </div>
        {IS_REMOTE && (
          <div className="sb-actions">
            {(library?.length > 0 || editing) && (
              <button className={`btn-secondary ${editing ? 'active' : ''}`} onClick={() => { setEditing(!editing); setConfirmDelete(null) }}>
                <Pencil size={17} /> {editing ? 'Fertig' : 'Bearbeiten'}
              </button>
            )}
            <button className="btn-primary" onClick={() => fileInput.current?.click()} disabled={Boolean(progress)}>
              {progress
                ? <><LoaderCircle size={20} className="spin" /> {progress.done} von {progress.total} …</>
                : <><Plus size={20} /> MP3 hinzufügen</>}
            </button>
            <input ref={fileInput} type="file" accept=".mp3,audio/mpeg" multiple hidden onChange={addFiles} />
          </div>
        )}
      </div>
      {library === null ? <p className="muted">Lade …</p>
        : library.length === 0 ? <p className="muted">Keine MP3- oder FLAC-Dateien gefunden.</p>
        : library.map(track => editing ? (
          <TrackRow key={track.id} track={track} noFavorite onPlay={() => actions.play(track)}
            onRemove={() => remove(track)} removeTitle="Löschen" removeArmed={confirmDelete === track.id} />
        ) : (
          <TrackRow key={track.id} track={track}
            onPlay={() => actions.play(track)} onNext={() => enqueue(track, true)} onAdd={() => enqueue(track)} />
        ))}
    </div>
  )
}
