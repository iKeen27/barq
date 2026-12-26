import { createContext, useEffect, useState } from 'react';

export const LimitedMotion = createContext(false);

export function useDisplayChoice(name: 'list') {
  const key = 'barq.display.' + name;
  const [enabled, set] = useState(() => {
    try { return localStorage.getItem(key) === '1'; } catch { return false; }
  });
  return [enabled, (next: boolean) => {
    set(next);
    try { localStorage.setItem(key, next ? '1' : '0'); } catch { /* Session only */ }
  }] as const;
}

export function useProximity(limited: boolean, page: string) {
  useEffect(() => {
    // Background windows must not spend GPU time while a game runs.
    const sync = () => document.documentElement.toggleAttribute('data-idle', document.hidden || !document.hasFocus());
    sync();
    for (const name of ['focus', 'blur']) window.addEventListener(name, sync);
    document.addEventListener('visibilitychange', sync);
    return () => {
      for (const name of ['focus', 'blur']) window.removeEventListener(name, sync);
      document.removeEventListener('visibilitychange', sync);
    };
  }, []);
  useEffect(() => {
    if (limited) return;
    let frame = 0;
    let lit = new Set<HTMLElement>();
    function reset() {
      cancelAnimationFrame(frame);
      for (const element of lit) element.style.removeProperty('--shine');
      lit.clear();
    }
    function move({clientX, clientY, pointerType}: PointerEvent) {
      if (pointerType === 'touch') return;
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const gradients = new Map<HTMLElement, string>();
        const zoom = Number(getComputedStyle(document.documentElement).getPropertyValue('--scale')) || 1;
        const root = document.querySelector('.app-shell');
        if (!root) return reset();
        const scope = root.querySelector('.app-content[data-state=active]') ?? root.querySelector('.app-main');
        const controls = root.querySelectorAll<HTMLElement>('.app-sidebar .lang-toggle,.app-nav button');
        const cards = scope?.querySelectorAll<HTMLElement>('.pref-row,.report-tools button,.config-filter button,.maint-card,.visit-results,.tests-page form,.study,.app-bundle,.official-links button[data-link],.program-card,.meter,.overview-workspace .support-panel,.finding-trigger,.tweak-row,.tweak-goal,.config-option,.config-page .sys-item,.maint-tool-row,.maint-collapsible-trigger,.maint-workspace .secondary,.scan-orb,.tests-page .secondary,.tests-page summary,.tests-switch button,.study-filter button,.preset-card,.preset-card button,.owner-link,.updates-page article,.updates-page .sys-item,.updates-page .secondary');
        for (const el of [...controls, ...(cards ?? [])]) {
          const r = el.getBoundingClientRect();
          if (!r.width) continue;
          const distance = Math.hypot(Math.max(0,r.left-clientX,clientX-r.right),Math.max(0,r.top-clientY,clientY-r.bottom));
          if (distance > 90) continue;
          gradients.set(el, 'radial-gradient(165px circle at '+((clientX-r.left)/zoom)+'px '+((clientY-r.top)/zoom)+'px, rgb(255 217 94 / '+(.17*(1-distance/90))+'),transparent)');
        }
        // Finish layout reads before writing any gradient styles.
        for (const [el, gradient] of gradients) el.style.setProperty('--shine', gradient);
        for (const el of lit) if (!gradients.has(el)) el.style.removeProperty('--shine');
        lit = new Set(gradients.keys());
      });
    }
    window.addEventListener('pointermove', move);
    document.addEventListener('pointerleave', reset);
    window.addEventListener('scroll', reset, true);
    window.addEventListener('blur', reset);

    return () => {
      reset();
      window.removeEventListener('pointermove', move);
      document.removeEventListener('pointerleave', reset);
      window.removeEventListener('scroll', reset, true);
      window.removeEventListener('blur', reset);

    };
  }, [limited, page]);
}

// A quick answer still shows its animation long enough to be understood.
export const atLeast = async <T,>(milliseconds: number, work: Promise<T>) => {
  const pause = document.documentElement.dataset.motion === 'full' ? milliseconds : 0;
  const [result] = await Promise.all([work, new Promise(done => window.setTimeout(done, pause))]);
  return result;
};
