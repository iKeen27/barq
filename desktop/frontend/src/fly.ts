// Sends a copy of an app icon to the install list, so the user sees where the choice went.
export function flyTo(source: Element | null | undefined, target: string) {
  if (!source) return;
  const from = source.getBoundingClientRect();
  // The dock mounts on the first choice, so its position is read on the next frame.
  requestAnimationFrame(() => {
    const to = document.querySelector(target)?.getBoundingClientRect();
    if (!to || !from.width) return;
    const ghost = source.cloneNode(true) as HTMLElement;
    ghost.setAttribute('aria-hidden', 'true');
    const zoom = Number(getComputedStyle(document.documentElement).getPropertyValue('--scale')) || 1;
    Object.assign(ghost.style, { position: 'fixed', left: `${from.left / zoom}px`, top: `${from.top / zoom}px`, zIndex: '60', pointerEvents: 'none' });
    document.querySelector('.app-shell')?.append(ghost);
    const x = (to.left + to.width / 2 - from.left - from.width / 2) / zoom, y = (to.top + to.height / 2 - from.top - from.height / 2) / zoom;
    const flight = ghost.animate([
      { transform: 'none', opacity: 1 },
      { transform: `translate(${x * .45}px,${Math.min(y * .3, -30)}px) scale(1.25)`, opacity: 1, offset: .4 },
      { transform: `translate(${x}px,${y}px) scale(.35)`, opacity: .2 },
    ], { duration: 520, easing: 'cubic-bezier(.4,0,.2,1)' });
    flight.finished.finally(() => ghost.remove());
  });
}
