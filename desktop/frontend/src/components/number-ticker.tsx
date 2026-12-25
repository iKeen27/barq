// Adapted from Magic UI number-ticker (MIT). Shows the final value at once when motion is limited.
import { useContext, useEffect, useRef } from 'react';
import { animate } from 'motion/react';
import { LimitedMotion } from '../display';

export function NumberTicker({ value, decimals = 0, className }: { value: number; decimals?: number; className?: string }) {
  const limited = useContext(LimitedMotion);
  const target = useRef<HTMLElement>(null);
  const shown = useRef(0);
  useEffect(() => {
    const element = target.current;
    if (!element) return;
    if (limited) { element.textContent = value.toFixed(decimals); shown.current = value; return; }
    const controls = animate(shown.current, value, { duration: .9, ease: [.2, .8, .2, 1],
      onUpdate: now => { shown.current = now; element.textContent = now.toFixed(decimals); } });
    return () => controls.stop();
  }, [value, decimals, limited]);
  return <bdi ref={target} className={className}>{(limited ? value : shown.current).toFixed(decimals)}</bdi>;
}
