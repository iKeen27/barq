// Adapted from Magic UI number-ticker (MIT). Shows the final value at once when motion is limited.
import { useContext, useEffect, useRef } from 'react';
import { animate } from 'motion/react';
import { LimitedMotion } from '../display';

export function NumberTicker({ value, decimals = 0, seconds = .9, className }: { value: number; decimals?: number; seconds?: number; className?: string }) {
  const limited = useContext(LimitedMotion);
  const target = useRef<HTMLElement>(null);
  const shown = useRef(0);
  useEffect(() => {
    const element = target.current;
    if (!element) return;
    if (limited) { element.textContent = value.toFixed(decimals); shown.current = value; return; }
    const controls = animate(shown.current, value, { duration: seconds, ease: [.2, .8, .2, 1],
      onUpdate: now => {
        shown.current = now;
        // Writing the same text again would still cost a layout on every frame.
        const text = now.toFixed(decimals);
        if (element.textContent !== text) element.textContent = text;
      } });
    return () => controls.stop();
  }, [value, decimals, seconds, limited]);
  return <bdi ref={target} className={className}>{(limited ? value : shown.current).toFixed(decimals)}</bdi>;
}
