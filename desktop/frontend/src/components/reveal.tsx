import type { ReactNode } from 'react';
import { AnimatePresence, motion } from 'motion/react';

// Opens content in place, so a result always appears next to the control that caused it.
export function Reveal({ show, className, children }: { show: boolean; className?: string; children: ReactNode }) {
  return <AnimatePresence initial={false}>
    {show && <motion.div className="overflow-hidden" initial={{ height: 0, opacity: 0 }} animate={{ height: 'auto', opacity: 1 }}
      exit={{ height: 0, opacity: 0 }} transition={{ duration: .2, ease: 'easeOut' }}>
      <div className={className}>{children}</div>
    </motion.div>}
  </AnimatePresence>;
}
