"use client";

import { motion } from "framer-motion";
import {
  Clipboard,
  Image as ImageIcon,
  File,
  Laptop,
  Smartphone,
  Lock,
  Check,
} from "lucide-react";
import type { ComponentType } from "react";

type IconType = ComponentType<{
  size?: number;
  className?: string;
  strokeWidth?: number;
}>;

const payloads: { icon: IconType; label: string }[] = [
  { icon: Clipboard, label: "Clipboard" },
  { icon: ImageIcon, label: "Screenshot" },
  { icon: File, label: "proposal.pdf" },
];

function MacWindow() {
  return (
    <div className="w-[230px] sm:w-[280px]">
      <div className="rounded-[14px] border border-divider bg-panel-2 p-1.5 shadow-[0_30px_60px_-30px_rgba(0,0,0,0.35)]">
        <div className="overflow-hidden rounded-[10px] border border-divider bg-panel">
          <div className="flex items-center gap-1.5 border-b border-divider px-3 py-2.5">
            <span className="h-2.5 w-2.5 rounded-full bg-foreground/12" />
            <span className="h-2.5 w-2.5 rounded-full bg-foreground/20" />
            <span className="h-2.5 w-2.5 rounded-full bg-foreground/28" />
            <div className="ml-auto flex items-center gap-1.5 text-[10px] font-medium text-muted">
              <Laptop size={12} strokeWidth={2.2} />
              Mac
            </div>
          </div>
          <div className="space-y-2.5 p-3.5">
            <div className="rounded-[9px] border border-divider bg-panel-2 p-2.5">
              <p className="text-[9px] font-medium uppercase tracking-[1.5px] text-muted-2">
                Copied
              </p>
              <p className="mt-1 text-[12px] font-medium leading-snug text-foreground">
                ssh deploy@rayclip.io
              </p>
            </div>
            <div className="flex items-center gap-2 rounded-[9px] border border-divider bg-panel px-2.5 py-2">
              <div className="flex h-7 w-7 items-center justify-center rounded-[7px] bg-foreground text-background">
                <ImageIcon size={14} strokeWidth={2.1} />
              </div>
              <div className="min-w-0">
                <p className="truncate text-[11px] font-semibold text-foreground">
                  Screenshot.png
                </p>
                <p className="text-[9.5px] text-muted">from Android</p>
              </div>
              <Check size={14} className="ml-auto text-foreground" strokeWidth={2.4} />
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

function AndroidPhone() {
  return (
    <div className="w-[124px] sm:w-[140px]">
      <div className="rounded-[26px] border-[5px] border-foreground bg-foreground shadow-[0_30px_60px_-28px_rgba(0,0,0,0.5)]">
        <div className="overflow-hidden rounded-[20px] bg-background">
          <div className="flex h-6 items-center justify-center">
            <div className="h-1 w-10 rounded-full bg-foreground/15" />
          </div>
          <div className="space-y-2.5 px-2.5 pb-4">
            <div className="flex items-center gap-1.5 text-[10px] font-semibold text-foreground">
              <Smartphone size={12} strokeWidth={2.2} />
              RayClip
            </div>
            <div className="rounded-[10px] border border-divider bg-panel p-2.5">
              <div className="flex items-center gap-1.5">
                <span className="h-1.5 w-1.5 rounded-full bg-foreground soft-pulse" />
                <span className="text-[9px] font-medium text-foreground">
                  Clip received
                </span>
              </div>
              <p className="mt-1.5 text-[9.5px] leading-snug text-muted">
                ssh deploy@rayclip.io
              </p>
            </div>
            <div className="flex items-center justify-center rounded-[9px] bg-foreground py-2 text-[10px] font-semibold text-background">
              Send to Mac
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

function TravelingPacket({
  payload,
  delay,
  reverse,
}: {
  payload: { icon: IconType; label: string };
  delay: number;
  reverse?: boolean;
}) {
  const Icon = payload.icon;
  return (
    <motion.div
      className="absolute top-1/2 z-30 flex -translate-y-1/2 items-center gap-1.5 rounded-full border border-divider bg-panel px-2.5 py-1.5 text-[10.5px] font-semibold text-foreground shadow-[0_10px_24px_-8px_rgba(0,0,0,0.28)]"
      initial={{ left: reverse ? "78%" : "8%", opacity: 0, scale: 0.85 }}
      animate={{
        left: reverse ? ["78%", "8%"] : ["8%", "78%"],
        opacity: [0, 1, 1, 0],
        scale: [0.85, 1, 1, 0.85],
      }}
      transition={{
        duration: 3,
        repeat: Infinity,
        repeatDelay: 6,
        delay,
        ease: "easeInOut",
      }}
    >
      <Icon size={13} strokeWidth={2.2} />
      {payload.label}
      <Lock size={10} className="text-muted-2" strokeWidth={2.4} />
    </motion.div>
  );
}

export function DeviceVisual() {
  return (
    <div
      className="relative mx-auto flex h-[300px] w-full max-w-[680px] items-center justify-between px-2 sm:h-[320px] sm:px-6"
      aria-hidden="true"
    >
      <svg
        className="pointer-events-none absolute inset-0 h-full w-full text-foreground/15"
        preserveAspectRatio="none"
        viewBox="0 0 680 320"
        fill="none"
      >
        <path
          className="dash-flow"
          d="M150 160 H530"
          stroke="currentColor"
          strokeWidth="1.5"
          strokeDasharray="6 8"
        />
      </svg>

      <div className="absolute left-1/2 top-1/2 z-20 flex -translate-x-1/2 -translate-y-1/2 flex-col items-center">
        <div className="flex h-11 w-11 items-center justify-center rounded-full border border-divider bg-panel shadow-[0_12px_28px_-12px_rgba(0,0,0,0.3)]">
          <Lock size={17} className="text-foreground" strokeWidth={2} />
        </div>
        <span className="mt-2 rounded-full border border-divider bg-panel/85 px-2.5 py-0.5 text-[9.5px] font-semibold text-muted backdrop-blur">
          End-to-end encrypted
        </span>
      </div>

      <div className="relative z-10">
        <MacWindow />
      </div>
      <div className="relative z-10">
        <AndroidPhone />
      </div>

      <TravelingPacket payload={payloads[0]} delay={0.4} />
      <TravelingPacket payload={payloads[1]} delay={2.4} reverse />
      <TravelingPacket payload={payloads[2]} delay={4.4} />
    </div>
  );
}
