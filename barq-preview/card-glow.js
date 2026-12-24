import {useEffect} from 'react'

const cards = [
  'aside button', '.appcard', '.tile', 'article', '.line', '.orb',
  '.rows > .row', '.rows > section', 'details', '.modal .summary'
].join(', ')
const reach = 92

// Observe the space around the cards too. Only nearby surfaces need a repaint.
export function useCardGlow(container, page, enabled) {
  useEffect(() => {
    const root = container.current
    if (!root || !enabled) return
    const sidebar = root.matches('aside')
    const reduced = matchMedia('(prefers-reduced-motion: reduce)')
    let frame, x, y
    let lit = new Set()
    function clear() {
      cancelAnimationFrame(frame)
      x = y = undefined
      for (const card of lit) card.style.removeProperty('--glow')
      lit.clear()
    }
    function paint() {
      const nearby = []
      for (const card of root.querySelectorAll(cards)) {
        const r = card.getBoundingClientRect()
        if (!r.width || !r.height) continue
        const dx = Math.max(0, r.left - x, x - r.right)
        const dy = Math.max(0, r.top - y, y - r.bottom)
        const distance = Math.hypot(dx, dy)
        // Limit spill between tightly stacked navigation buttons.
        const radius = sidebar ? Math.min(reach, r.height * 1.15) : reach
        if (distance < radius) nearby.push([card, x-r.left, y-r.top, 1-distance/radius])
      }
      const next = new Set()
      for (const [card, left, top, intensity] of nearby) {
        // A nested report detail and its parent should never light up twice.
        if (nearby.some(([child,,,amount])=>child!==card && amount===1 && card.contains(child))) continue
        card.setAttribute('data-glow-surface', '')
        card.style.setProperty('--glow-x', Math.round(left)+'px')
        card.style.setProperty('--glow-y', Math.round(top)+'px')
        card.style.setProperty('--glow', intensity.toFixed(2))
        next.add(card)
      }
      for (const card of lit) if (!next.has(card)) card.style.removeProperty('--glow')
      lit = next
    }
    function update() {
      if (x === undefined) return
      cancelAnimationFrame(frame)
      frame = requestAnimationFrame(paint)
    }
    function move(event) {
      if (reduced.matches || event.pointerType === 'touch' || event.target.closest('.dock')) return clear()
      x = event.clientX
      y = event.clientY
      update()
    }
    const controller = new AbortController()
    const options = {signal:controller.signal, passive:true}
    root.addEventListener('pointermove', move, options)
    root.addEventListener('pointerleave', clear, options)
    root.addEventListener('pointercancel', clear, options)
    root.addEventListener('scroll', update, options)
    window.addEventListener('blur', clear, options)
    window.addEventListener('resize', clear, options)
    reduced.addEventListener('change', clear, options)
    return () => {controller.abort(); clear()}
  }, [container, page, enabled])
}
