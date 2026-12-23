/* JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE). */
import { useEffect, useRef, useState } from 'react'
import { Search, Play, Plus, ListStart, X } from 'lucide-react'
import { actions, getResult } from './jukebox'
import { Cover, TrackRow, formatTime } from './components'
import { useTouchInput } from './input'
import Keyboard from './Keyboard'

const IS_REMOTE = window.location.pathname.startsWith('/remote')

// Abschnitte der Ansicht; onSearch = erscheint erst bei einer Suche
const SECTIONS = [
  { kind: 'video', title: 'Videos', tab: 'video' },
  { kind: 'series', title: 'Serien', tab: 'video' },
  { kind: 'episode', title: 'Folgen', tab: 'video', onSearch: true },
  { kind: 'album', title: 'Alben', tab: 'music' },
  { kind: 'song', title: 'Songs', tab: 'music', onSearch: true },
  { kind: 'playlist', title: 'Playlists', tab: 'music' },
]
const LABELS = { album: 'Album', series: 'Serie', playlist: 'Playlist' }

// Eigene Ansicht für den Emby-Server: stöbern, suchen, abspielen, einreihen
export function EmbyView({ active, enqueue, open }) {
  const [tab, setTab] = useState('all')
  const [query, setQuery] = useState('')
  const [term, setTerm] = useState('')            // Suchbegriff nach kurzer Tipp-Pause
  const [keyboardWanted, setKeyboard] = useState(false)
  const keyboard = useTouchInput() && keyboardWanted && !IS_REMOTE
  const [states, setStates] = useState({})        // je Abschnitt: 'loading' | 'empty' | 'filled' | 'error'
  const input = useRef(null)

  useEffect(() => {
    const timer = setTimeout(() => setTerm(query.trim()), 350)
    return () => clearTimeout(timer)
  }, [query])

  const shown = SECTIONS.filter(s => (tab === 'all' || s.tab === tab) && (!s.onSearch || term))
  const nothing = shown.every(s => states[s.kind] === 'empty')
  const closeKeyboard = () => { setKeyboard(false); input.current?.blur() }

  return (
    <div className={`emby search ${keyboard ? 'with-keyboard' : ''}`} style={active ? undefined : { display: 'none' }}>
      <h1>Emby</h1>
      <form className="search-bar" onSubmit={e => { e.preventDefault(); setTerm(query.trim()) }}>
        <Search size={24} />
        <input ref={input} value={query} onChange={e => setQuery(e.target.value)}
          inputMode={IS_REMOTE ? undefined : 'none'} onFocus={() => setKeyboard(true)}
          placeholder="In Emby suchen …" />
        {query && <button type="button" className="icon-btn" onClick={() => setQuery('')} aria-label="Suche leeren"><X size={20} /></button>}
      </form>
      {active && keyboard && <Keyboard value={query} onChange={setQuery} onEnter={closeKeyboard} onClose={closeKeyboard} />}
      <div className="chips">
        {[['all', 'Alle'], ['video', 'Videos'], ['music', 'Musik']].map(([key, label]) => (
          <button key={key} className={tab === key ? 'chip active' : 'chip'} onClick={() => setTab(key)}>{label}</button>
        ))}
      </div>
      {shown.map(section => (
        <Section key={section.kind} {...section} term={term} enqueue={enqueue} open={open}
          onState={state => setStates(s => ({ ...s, [section.kind]: state }))} />
      ))}
      {nothing && <p className="muted">{term ? 'Keine Treffer.' : 'In dieser Emby-Mediathek ist nichts freigegeben.'}</p>}
    </div>
  )
}

function Section({ kind, title, term, enqueue, open, onState }) {
  const [page, setPage] = useState(null)          // { items, total, next }
  const [error, setError] = useState(null)
  const [busy, setBusy] = useState(false)
  const request = useRef(0)

  async function load(start) {
    const id = ++request.current
    setBusy(true)
    if (!start) onState('loading')
    const { data, error } = await getResult(`/api/emby/items?kind=${kind}&q=${encodeURIComponent(term)}&start=${start}`)
    if (id !== request.current) return            // inzwischen wurde weitergetippt
    setBusy(false)
    setError(error || null)
    if (error) { onState('error'); return }
    setPage(old => (start && old ? { ...data, items: [...old.items, ...data.items] } : data))
    if (!start) onState(data.items.length ? 'filled' : 'empty')
  }

  useEffect(() => {
    load(0)
    return () => { request.current++ }
  }, [term])

  if (error) return <><h2>{title}</h2><p className="muted error">{error}</p></>
  if (!page) return <><h2>{title}</h2><p className="muted">Lade …</p></>
  if (!page.items.length) return null

  return (
    <section>
      <h2>{title}</h2>
      {['video', 'episode'].includes(kind) ? (
        <div className="emby-videos">
          {page.items.map(track => <VideoCard key={track.id} track={track} enqueue={enqueue} />)}
        </div>
      ) : kind === 'song' ? page.items.map(track => (
        <TrackRow key={track.id} track={track}
          onPlay={() => actions.play(track)} onNext={() => enqueue(track, true)} onAdd={() => enqueue(track)} />
      )) : (
        <div className="grid">
          {page.items.map(item => (
            <button key={item.id} className="card" onClick={() => open({
              id: item.id, type: item.type, name: item.name, label: LABELS[item.type], backLabel: 'Zurück zu Emby',
              path: `/api/emby/collection/${item.type}/${item.id}`,
            })}>
              <Cover track={{ image: item.image, title: item.name, artist: item.artist }} size={140} />
              <strong>{item.name}</strong>
              <span>{item.artist}</span>
            </button>
          ))}
        </div>
      )}
      {page.next < page.total && (
        <button className="btn-secondary emby-more" disabled={busy} onClick={() => load(page.next)}>
          {busy ? 'Lade …' : `Mehr anzeigen (${page.total - page.next})`}
        </button>
      )}
    </section>
  )
}

function VideoCard({ track, enqueue }) {
  return (
    <div className="emby-video">
      <button className="emby-thumb" onClick={() => actions.play(track)} aria-label={`${track.title} jetzt abspielen`}>
        <Cover track={track} size={160} />
        <span className="emby-play"><Play size={22} fill="currentColor" /></span>
        {track.duration > 0 && <em>{formatTime(track.duration)}</em>}
      </button>
      <div className="emby-line">
        <div className="row-info"><strong>{track.title}</strong><span>{track.artist}</span></div>
        <button className="icon-btn" onClick={() => enqueue(track, true)} title="Als Nächstes spielen"><ListStart size={19} /></button>
        <button className="icon-btn accent" onClick={() => enqueue(track)} title="Zur Warteschlange hinzufügen"><Plus size={20} /></button>
      </div>
    </div>
  )
}

// Rückfrage, bevor ein langes Video mit «Weiter» abgebrochen wird
export function SkipDialog({ jb, onClose }) {
  const left = Math.max(1, Math.round((jb.duration - jb.position) / 60))
  return (
    <div className="dialog-backdrop" onPointerDown={e => e.target === e.currentTarget && onClose()}>
      <div className="dialog">
        <h2>Video wirklich überspringen?</h2>
        <p className="muted skip-text">«{jb.current.title}» läuft noch {left} {left === 1 ? 'Minute' : 'Minuten'}.</p>
        <div className="dialog-actions">
          <button className="btn-secondary" onClick={onClose}>Weiterschauen</button>
          <button className="btn-primary" onClick={() => { actions.next(); onClose() }}>Überspringen</button>
        </div>
      </div>
    </div>
  )
}
