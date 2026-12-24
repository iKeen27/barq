"use client"

import React, { type ComponentPropsWithoutRef } from "react"
import { AnimatePresence, motion, type MotionProps } from "motion/react"

import { LimitedMotion } from '../display'
import { cn } from "../cn"

export function AnimatedListItem({ children }: { children: React.ReactNode }) {
  const reducedMotion = React.useContext(LimitedMotion)
  const animations: MotionProps = {
    initial: { scale: 0, opacity: 0 },
    animate: { scale: 1, opacity: 1, originY: 0 },
    exit: { scale: 0, opacity: 0 },
    transition: { type: "spring", stiffness: 350, damping: 40 },
  }

  return (
    <motion.div {...(reducedMotion ? { initial: false } : animations)} layout={!reducedMotion} className="mx-auto w-full">
      {children}
    </motion.div>
  )
}

export interface AnimatedListProps extends ComponentPropsWithoutRef<"div"> {
  children: React.ReactNode
}

export const AnimatedList = React.memo(
  ({ children, className, ...props }: AnimatedListProps) => {
    const itemsToShow = React.Children.toArray(children)

    return (
      <div
        className={cn(`flex flex-col items-center gap-4`, className)}
        {...props}
      >
        <AnimatePresence>
          {itemsToShow.map((item) => (
            <AnimatedListItem key={(item as React.ReactElement).key}>
              {item}
            </AnimatedListItem>
          ))}
        </AnimatePresence>
      </div>
    )
  }
)

AnimatedList.displayName = "AnimatedList"
