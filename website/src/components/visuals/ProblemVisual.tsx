"use client";

import { motion } from "framer-motion";

export function ProblemVisual() {
  return (
    <div
      className="mt-16 md:mt-20 rounded-[10px] border border-divider bg-panel p-8 md:p-12 shadow-[0_1px_2px_rgba(0,0,0,0.04)]"
      aria-hidden="true"
    >
      <div className="flex flex-col md:flex-row items-center justify-center gap-10 md:gap-16">
        {/* Apple walled garden */}
        <div className="flex flex-col items-center gap-3">
          <div className="flex items-center gap-4">
            <DeviceIcon label="iPhone" connected />
            <div className="w-8 h-px bg-foreground" />
            <DeviceIcon label="Mac" connected />
          </div>
          <span className="text-[10px] uppercase tracking-widest text-muted">
            Apple only
          </span>
        </div>

        {/* Broken cross-platform */}
        <div className="flex flex-col items-center gap-3">
          <div className="flex items-center gap-4">
            <DeviceIcon label="Android" broken />
            <div className="relative w-12">
              <div className="absolute inset-0 flex items-center justify-center">
                <span className="text-lg text-muted font-light">×</span>
              </div>
              <div className="h-px w-full border-t border-dashed border-muted" />
            </div>
            <DeviceIcon label="Mac" broken />
          </div>
          <span className="text-[10px] uppercase tracking-widest text-muted">
            No bridge
          </span>
        </div>
      </div>
    </div>
  );
}

function DeviceIcon({
  label,
  connected,
  broken,
}: {
  label: string;
  connected?: boolean;
  broken?: boolean;
}) {
  const isPhone = label === "iPhone" || label === "Android";

  return (
    <div className="flex flex-col items-center gap-2">
      <div
        className={`flex items-center justify-center border bg-panel-2 ${
          isPhone
            ? "h-14 w-8 rounded-lg"
            : "h-10 w-14 rounded-md"
        } ${
          connected
            ? "border-foreground/30"
            : broken
              ? "border-dashed border-muted"
              : "border-foreground/20"
        }`}
      >
        <div className="h-1 w-4 rounded-full bg-foreground/10" />
      </div>
      <span className="text-[10px] font-medium text-muted">{label}</span>
    </div>
  );
}

export function PairingVisual() {
  return (
    <div
      className="mt-8 rounded-[10px] border border-divider bg-panel p-6 shadow-[0_1px_2px_rgba(0,0,0,0.04)]"
      aria-hidden="true"
    >
      <div className="flex items-center justify-center gap-6 md:gap-10">
        <div className="text-center">
          <div className="rounded-md border border-foreground/15 bg-panel-2 px-4 py-3">
            <p className="text-[10px] uppercase tracking-widest text-muted mb-2">
              Your code
            </p>
            <motion.p
              className="font-mono text-2xl font-semibold tracking-[0.2em] text-foreground"
              animate={{ opacity: [1, 0.7, 1] }}
              transition={{ duration: 2, repeat: Infinity }}
            >
              482 901
            </motion.p>
          </div>
          <p className="mt-2 text-[10px] text-muted">Mac shows</p>
        </div>

        <div className="flex flex-col items-center gap-1">
          <div className="w-px h-8 bg-foreground/15" />
          <span className="text-xs text-muted">→</span>
          <div className="w-px h-8 bg-foreground/15" />
        </div>

        <div className="text-center">
          <div className="rounded-[16px] border-2 border-foreground/15 bg-panel-2 p-3 w-[100px]">
            <div className="h-2 w-6 mx-auto rounded-full bg-foreground/10 mb-3" />
            <div className="space-y-1.5">
              {[4, 8, 2, 9, 0, 1].map((d, i) => (
                <motion.span
                  key={i}
                  className="inline-block w-5 h-6 mx-0.5 rounded border border-foreground/20 text-center text-xs leading-6 font-mono"
                  initial={{ opacity: 0.3 }}
                  animate={{ opacity: 1 }}
                  transition={{ delay: i * 0.15, duration: 0.3 }}
                >
                  {i < 3 ? d : ""}
                </motion.span>
              ))}
            </div>
          </div>
          <p className="mt-2 text-[10px] text-muted">Android enters</p>
        </div>
      </div>
    </div>
  );
}

export function SyncStepVisual() {
  return (
    <div
      className="mt-8 rounded-[10px] border border-divider bg-panel p-6 overflow-hidden shadow-[0_1px_2px_rgba(0,0,0,0.04)]"
      aria-hidden="true"
    >
      <div className="flex items-stretch justify-center gap-4">
        <div className="flex-1 max-w-[140px]">
          <div className="rounded-md border border-foreground/15 bg-panel-2 p-3">
            <p className="text-[9px] uppercase tracking-widest text-muted mb-2">
              Copied
            </p>
            <p className="text-xs font-medium leading-snug">
              Send the Q3 report by Friday
            </p>
          </div>
        </div>

        <motion.div
          className="self-center flex flex-col items-center gap-1"
          animate={{ x: [0, 4, 0] }}
          transition={{ duration: 1.5, repeat: Infinity }}
        >
          <span className="text-muted">→</span>
        </motion.div>

        <div className="flex-1 max-w-[140px]">
          <motion.div
            className="rounded-md border-2 border-foreground bg-panel-2 p-3"
            animate={{ borderColor: ["rgba(0,0,0,0.15)", "rgba(0,0,0,1)", "rgba(0,0,0,0.15)"] }}
            transition={{ duration: 2, repeat: Infinity }}
          >
            <p className="text-[9px] uppercase tracking-widest text-muted mb-2">
              Pasted
            </p>
            <p className="text-xs font-medium leading-snug">
              Send the Q3 report by Friday
            </p>
          </motion.div>
        </div>
      </div>
    </div>
  );
}
