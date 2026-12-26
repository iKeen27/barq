import type { ComponentProps } from 'react';
import { cn } from '../cn';

// shadcn/ui skeleton with a light that travels across it.
export function Skeleton({ className, ...props }: ComponentProps<'div'>) {
  return <div data-slot="skeleton" className={cn('ui-skeleton', className)} aria-hidden="true" {...props} />;
}
