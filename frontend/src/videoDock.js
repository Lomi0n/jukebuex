/* JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE). */
import { useEffect } from 'react'

// Video-Fenster (YouTube, Emby) an den Platzhalter in "Jetzt läuft" andocken, sonst Mini-Player.
// bigRef.current = true: Vollbild
export function useVideoDock(dockRef, active, bigRef) {
  useEffect(() => {
    const dock = dockRef.current
    if (!active) return
    let frame
    function follow() {
      const slot = document.getElementById('video-slot')
      const main = document.querySelector('.main')
      if (bigRef.current) {
        dock.style.cssText = ''
        dock.classList.remove('mini')
      } else if (slot && main) {
        const r = slot.getBoundingClientRect()
        const m = main.getBoundingClientRect()
        dock.classList.remove('mini')
        Object.assign(dock.style, {
          left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px`,
          clipPath: `inset(${Math.max(0, m.top - r.top)}px 0 ${Math.max(0, r.bottom - m.bottom)}px 0 round 14px)`,
        })
      } else {
        dock.style.cssText = ''
        dock.classList.add('mini')
      }
      frame = requestAnimationFrame(follow)
    }
    follow()
    return () => {
      cancelAnimationFrame(frame)
      dock.style.cssText = ''
    }
  }, [active])
}
