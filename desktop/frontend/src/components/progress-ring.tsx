// Adapted from Magic UI animated-circular-progress-bar (MIT).
import type { ReactNode } from 'react';
import { motion } from 'motion/react';
import { cn } from '../cn';

export function ProgressRing({ value, size = 44, stroke = 4, seconds = .9, className, children }: {
  value: number; size?: number; stroke?: number; seconds?: number; className?: string; children?: ReactNode;
}) {
  const radius = (size - stroke) / 2;
  const share = Math.min(1, Math.max(0, value));
  return <span className={cn('progress-ring', className)} style={{ width: size, height: size }} aria-hidden="true">
    <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`}>
      <circle cx={size / 2} cy={size / 2} r={radius} strokeWidth={stroke} className="ring-track" />
      {share > 0 && <motion.circle cx={size / 2} cy={size / 2} r={radius} strokeWidth={stroke} className="ring-value"
        initial={{ pathLength: 0 }} animate={{ pathLength: share }} transition={{ duration: seconds, ease: [.2, .8, .2, 1] }} />}
    </svg>
    <span>{children}</span>
  </span>;
}
