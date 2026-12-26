import type { ComponentProps } from 'react';
import { Progress as ProgressPrimitive } from 'radix-ui';
import { cn } from '../cn';

// shadcn/ui progress. The bar moves with a transform, so it stays smooth while the page is busy.
export function Progress({ className, value, ...props }: ComponentProps<typeof ProgressPrimitive.Root>) {
  return <ProgressPrimitive.Root data-slot="progress" value={value} className={cn('ui-progress', className)} {...props}>
    <ProgressPrimitive.Indicator className="ui-progress-bar" style={{ transform: `scaleX(${(value ?? 0) / 100})` }} />
  </ProgressPrimitive.Root>;
}
