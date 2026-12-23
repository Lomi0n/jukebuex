/* JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE). */
import { useEffect, useRef, useState } from 'react'
import { Volume2, Maximize2, Minimize2 } from 'lucide-react'
import { API, actions, embyActions, getResult, isVideo } from './jukebox'
import { useVideoDock } from './videoDock'

// Emby braucht für die ersten Sekunden einer Umwandlung manchmal lange (z. B. Festplatte im Ruhezustand).
// Geduldig warten: Jede erneute Anfrage liesse die Umwandlung von vorn beginnen.
const PATIENT = { default: {
  maxTimeToFirstByteMs: 95000, maxLoadTimeMs: 120000,
  timeoutRetry: { maxNumRetry: 0, retryDelayMs: 0, maxRetryDelayMs: 0 },
  errorRetry: { maxNumRetry: 2, retryDelayMs: 1000, maxRetryDelayMs: 4000 },
} }
const MAX_RESTARTS = 3

// Spielt Videos und Musik vom Emby-Server auf dem Jukebox-Gerät ab. Die Daten kommen über den
// eigenen Server (/api/emby/media), der Browser kennt weder Emby-Adresse noch Zugriffstoken.
export default function EmbyEngine({ jb, notify }) {
  const { current, paused, volume } = jb
  const dockRef = useRef(null)
  const mediaRef = useRef(null)
  const hlsRef = useRef(null)
  const currentRef = useRef(current)
  const pausedRef = useRef(paused)
  const loadedRef = useRef(null)       // play_id, dessen Quelle geladen ist
  const startRef = useRef(0)           // Startposition, solange noch geladen wird
  const restartRef = useRef(null)
  const lastReport = useRef(0)
  const [blocked, setBlocked] = useState(false)
  const big = current?.source === 'emby' && isVideo(current) && jb.fullscreen   // auch über die Fernbedienung schaltbar
  const bigRef = useRef(false)
  bigRef.current = big
  currentRef.current = current
  pausedRef.current = paused

  const active = current?.source === 'emby'
  const video = active && isVideo(current)
  const playId = current?.play_id

  function tryPlay() {
    if (!loadedRef.current) return     // Quelle wird noch geladen, danach geht es von selbst los
    mediaRef.current.play()
      .then(() => setBlocked(false))
      .catch(error => {
        if (error.name === 'NotAllowedError') setBlocked(true)
        else if (error.name !== 'AbortError') console.warn('Emby-Wiedergabe:', error)
      })
  }

  // Titel lässt sich nicht abspielen: Bescheid geben und überspringen statt hängen bleiben
  function fail(id, message) {
    const track = currentRef.current
    if (track?.play_id !== id || track.source !== 'emby') return
    loadedRef.current = null
    notify(`„${track.title}“: ${message || 'Wiedergabe von Emby fehlgeschlagen.'}`, 'warn', 6000)
    actions.ended(id)
  }

  // Neuer Titel
  useEffect(() => {
    setBlocked(false)
    if (!active) return
    const media = mediaRef.current
    const id = playId
    let cancelled = false

    let restarts = 0
    let restartedAt = 0      // Position beim letzten Neuansetzen

    function release() {
      loadedRef.current = null
      hlsRef.current?.destroy()
      hlsRef.current = null
      media.pause()
      media.removeAttribute('src')
      media.load()
    }

    // Verbindung oder Umwandlung abgebrochen: neue Sitzung bei Emby holen und an derselben Stelle weiterspielen
    async function restart(reason) {
      if (cancelled || !loadedRef.current) return
      const position = media.currentTime || startRef.current
      if (position > restartedAt + 20) restarts = 0       // lief seither wieder eine Weile
      restartedAt = position
      restarts += 1
      console.warn('Emby-Stream wird neu angesetzt', restarts, reason)
      release()
      if (restarts > MAX_RESTARTS) { fail(id); return }
      await new Promise(resolve => setTimeout(resolve, 1000 * restarts))
      if (!cancelled) load(position)
    }
    restartRef.current = restart

    async function load(position) {
      startRef.current = position
      const { data, error } = await getResult(`/api/emby/playback/${encodeURIComponent(current.ref)}`)
      if (cancelled) return
      if (error) { fail(id, error); return }
      position = startRef.current       // inzwischen kann gespult worden sein
      if (data.hls) {
        const { default: Hls } = await import('hls.js/light')
        if (cancelled) return
        const hls = new Hls({
          maxBufferLength: 40, backBufferLength: 30, startPosition: position || -1,
          manifestLoadPolicy: PATIENT, playlistLoadPolicy: PATIENT, fragLoadPolicy: PATIENT,
        })
        hlsRef.current = hls
        let repaired = false
        hls.on(Hls.Events.ERROR, (_, problem) => {
          if (!problem.fatal) return
          if (problem.type === Hls.ErrorTypes.MEDIA_ERROR && !repaired) {
            repaired = true
            hls.recoverMediaError()
          } else restart(problem.details)
        })
        hls.loadSource(API + data.url)
        hls.attachMedia(media)
      } else {
        media.src = API + data.url
        if (position) media.currentTime = position
      }
      loadedRef.current = id
      if (!pausedRef.current) tryPlay()
    }
    load(0)
    const ping = setInterval(() => embyActions.ping(id), 10000)

    return () => {
      cancelled = true
      restartRef.current = null
      clearInterval(ping)
      release()
      embyActions.stop(id)
    }
  }, [playId])

  useEffect(() => {
    if (!active) return
    if (paused) mediaRef.current.pause()
    else tryPlay()
  }, [paused])

  useEffect(() => { mediaRef.current.volume = volume / 100 }, [volume])

  useEffect(() => jb.onSeek(position => {
    if (currentRef.current?.source !== 'emby') return
    if (loadedRef.current) mediaRef.current.currentTime = position
    else startRef.current = position
  }), [])

  function report() {
    const media = mediaRef.current
    if (!loadedRef.current) return
    const duration = Number.isFinite(media.duration) ? media.duration : currentRef.current?.duration || 0
    jb.setPosition(media.currentTime)
    jb.setDuration(duration)
    const now = Date.now()
    if (now - lastReport.current < 1000) return
    lastReport.current = now
    jb.sendPosition(media.currentTime, duration)
  }

  useVideoDock(dockRef, video, bigRef)

  return (
    <>
      <div ref={dockRef} className={`yt-dock ${video ? '' : 'hidden'} ${big ? 'fullscreen' : ''}`}>
        <video ref={mediaRef} className="emby-media" playsInline
          onTimeUpdate={report} onLoadedMetadata={report}
          onEnded={() => loadedRef.current && actions.ended(loadedRef.current)}
          onError={() => !hlsRef.current && restartRef.current?.('Datei')} />
        <button className="yt-tap" onClick={() => actions.fullscreen(!big)}
          aria-label={big ? 'Vollbild verlassen' : 'Video im Vollbild zeigen'}>
          <span className="yt-tap-icon">{big ? <Minimize2 size={22} /> : <Maximize2 size={20} />}</span>
        </button>
      </div>
      {active && blocked && (
        <button className="unlock" onClick={tryPlay}>
          <Volume2 size={22} /> Tippen, um die Wiedergabe zu aktivieren
        </button>
      )}
    </>
  )
}
