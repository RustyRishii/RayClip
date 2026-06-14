"use client";

import { motion } from "framer-motion";
import type { ComponentType, ReactNode } from "react";
import {
  CheckCircle2,
  Clipboard,
  File,
  FolderOpen,
  Image as ImageIcon,
  Laptop,
  Lock,
  Smartphone,
  Wifi,
} from "lucide-react";

function FileRow({
  icon: Icon,
  name,
  meta,
  tone = "neutral",
}: {
  icon: ComponentType<{ size?: number; className?: string; strokeWidth?: number }>;
  name: string;
  meta: string;
  tone?: "neutral" | "accent" | "green";
}) {
  const toneClass =
    tone === "accent"
      ? "border-accent/25 bg-accent-soft text-brand"
      : tone === "green"
        ? "border-emerald-200 bg-emerald-50 text-emerald-950"
        : "border-foreground/10 bg-white text-foreground";

  return (
    <div className={`flex items-center gap-3 rounded-[8px] border px-3 py-2 ${toneClass}`}>
      <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded-[7px] bg-white/82 shadow-[inset_0_0_0_1px_rgba(15,23,42,0.06)]">
        <Icon size={16} strokeWidth={2} />
      </div>
      <div className="min-w-0 text-left">
        <div className="truncate text-[12px] font-semibold leading-tight">{name}</div>
        <div className="mt-0.5 text-[10px] leading-tight text-muted">{meta}</div>
      </div>
    </div>
  );
}

function MacWindow({ children }: { children: ReactNode }) {
  return (
    <div className="relative mx-auto w-full">
      <div className="rounded-[16px] border border-foreground/10 bg-[#e9ecef] p-2 shadow-[0_28px_70px_rgba(80,18,24,0.18)]">
        <div className="overflow-hidden rounded-[12px] border border-foreground/10 bg-white">
          <div className="flex items-center justify-between border-b border-divider bg-panel-2/70 px-4 py-3">
            <div className="flex items-center gap-1.5">
              <span className="h-2.5 w-2.5 rounded-full bg-[#ff5f57]" />
              <span className="h-2.5 w-2.5 rounded-full bg-[#febc2e]" />
              <span className="h-2.5 w-2.5 rounded-full bg-[#28c840]" />
            </div>
            <div className="flex items-center gap-1.5 rounded-full bg-white px-2.5 py-1 text-[10px] font-semibold text-muted shadow-[inset_0_0_0_1px_rgba(15,23,42,0.06)]">
              <Wifi size={11} strokeWidth={2.2} />
              Home Wi-Fi
            </div>
          </div>
          <div className="min-h-[215px] p-4 sm:p-5">{children}</div>
        </div>
      </div>
      <div className="mx-auto h-2 w-[78%] rounded-b-[6px] bg-[#cfd3d7]" />
      <div className="mx-auto h-1.5 w-[42%] rounded-b-full bg-[#aeb5bc]" />
    </div>
  );
}

function AndroidPhone() {
  return (
    <div className="relative w-[178px] sm:w-[202px]">
      <div className="rounded-[30px] border-[6px] border-[#161616] bg-[#161616] shadow-[0_30px_70px_rgba(18,24,32,0.24)]">
        <div className="overflow-hidden rounded-[22px] bg-[#fdfafa]">
          <div className="flex h-8 items-center justify-center bg-[#f2f4f3]">
            <div className="h-1.5 w-14 rounded-full bg-[#1f2937]/15" />
          </div>
          <div className="space-y-3 p-3">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-1.5 text-[11px] font-semibold text-brand">
                <Smartphone size={13} strokeWidth={2.2} />
                RayClip
              </div>
              <Wifi size={13} className="text-emerald-700" strokeWidth={2.2} />
            </div>

            <div className="rounded-[12px] border border-accent/20 bg-accent-soft p-3 text-left">
              <div className="flex items-center gap-2 text-[11px] font-semibold text-brand">
                <FolderOpen size={14} strokeWidth={2.1} />
                Send files
              </div>
              <div className="mt-2 space-y-1.5">
                <div className="h-2 rounded-full bg-white/90" />
                <div className="h-2 w-3/4 rounded-full bg-white/90" />
              </div>
            </div>

            <FileRow icon={ImageIcon} name="IMG_4821.png" meta="2.4 MB" tone="green" />
            <FileRow icon={File} name="invoice.pdf" meta="Ready" />

            <div className="flex items-center justify-center rounded-[10px] bg-brand px-3 py-2 text-[11px] font-semibold text-white">
              Send to Mac
            </div>
          </div>
          <div className="flex h-7 items-center justify-center">
            <div className="h-1 w-16 rounded-full bg-[#1f2937]/12" />
          </div>
        </div>
      </div>
    </div>
  );
}

function TransferChip({
  icon: Icon,
  label,
  delay,
  reverse = false,
  tone = "accent",
}: {
  icon: ComponentType<{ size?: number; className?: string; strokeWidth?: number }>;
  label: string;
  delay: number;
  reverse?: boolean;
  tone?: "accent" | "green";
}) {
  const colorClass =
    tone === "green"
      ? "border-emerald-200 bg-emerald-50 text-emerald-950"
      : "border-accent/25 bg-white text-brand";

  return (
    <motion.div
      className={`absolute z-20 flex items-center gap-1.5 rounded-full border px-3 py-1.5 text-[11px] font-semibold shadow-[0_12px_28px_rgba(24,24,27,0.12)] ${colorClass}`}
      animate={{
        left: reverse ? ["62%", "28%"] : ["27%", "62%"],
        top: reverse ? ["49%", "40%", "49%"] : ["38%", "49%", "38%"],
        opacity: [0, 1, 1, 0],
      }}
      transition={{
        duration: 3.8,
        repeat: Infinity,
        repeatDelay: 1.1,
        delay,
        ease: "easeInOut",
      }}
    >
      <Icon size={13} strokeWidth={2.2} />
      {label}
      <Lock size={10} className="text-muted" strokeWidth={2.2} />
    </motion.div>
  );
}

export function HeroTransfersVisual() {
  return (
    <div
      className="relative mx-auto h-[540px] w-full max-w-[920px] sm:h-[520px]"
      aria-hidden="true"
    >
      <svg
        className="absolute inset-x-0 top-3 z-0 mx-auto h-[360px] w-full max-w-[820px] text-brand/20 sm:top-10 sm:h-[410px]"
        viewBox="0 0 820 410"
        fill="none"
      >
        <path
          d="M180 228 C292 118 512 118 640 228"
          stroke="currentColor"
          strokeWidth="1.5"
          strokeDasharray="7 9"
        />
        <path
          d="M215 268 C318 198 496 198 612 268"
          stroke="currentColor"
          strokeWidth="1"
          strokeDasharray="5 9"
          opacity="0.65"
        />
        <path
          d="M300 116 C356 66 472 66 526 116"
          stroke="#12b886"
          strokeWidth="1.2"
          strokeDasharray="6 8"
          opacity="0.65"
        />
      </svg>

      <div className="absolute left-1/2 top-0 z-10 flex -translate-x-1/2 flex-col items-center sm:top-4">
        <div className="flex h-16 w-16 items-center justify-center rounded-full border border-emerald-200 bg-white shadow-[0_20px_50px_rgba(11,143,100,0.18)]">
          <Wifi size={28} className="text-emerald-700" strokeWidth={2} />
        </div>
        <div className="mt-2 rounded-full border border-emerald-200 bg-white/86 px-3 py-1 text-[11px] font-semibold text-emerald-950 shadow-[0_8px_22px_rgba(11,143,100,0.11)]">
          Same Wi-Fi
        </div>
      </div>

      <div className="absolute left-1/2 top-[92px] z-10 w-[92%] max-w-[560px] -translate-x-1/2 sm:left-[42%] sm:top-[142px] sm:w-[58%]">
        <MacWindow>
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-2 text-left">
              <div className="flex h-9 w-9 items-center justify-center rounded-[9px] bg-brand text-white">
                <Laptop size={18} strokeWidth={2.1} />
              </div>
              <div>
                <div className="text-[13px] font-semibold text-foreground">RayClip for Mac</div>
                <div className="text-[11px] text-muted">Android connected nearby</div>
              </div>
            </div>
            <div className="hidden items-center gap-1 rounded-full bg-emerald-50 px-2.5 py-1 text-[10px] font-semibold text-emerald-950 sm:flex">
              <CheckCircle2 size={12} strokeWidth={2.2} />
              Direct
            </div>
          </div>

          <div className="mt-5 grid gap-3 sm:grid-cols-[1fr_0.82fr]">
            <div className="space-y-2.5">
              <FileRow icon={File} name="proposal.pdf" meta="Received from Android" tone="accent" />
              <FileRow icon={ImageIcon} name="IMG_4821.png" meta="Opened in Finder" tone="green" />
              <FileRow icon={Clipboard} name="Copied text" meta="Ready to paste" />
            </div>
            <div className="rounded-[12px] border border-divider bg-panel-2 p-3 text-left">
              <div className="text-[11px] font-semibold text-foreground">Local transfer</div>
              <div className="mt-3 h-2 rounded-full bg-white">
                <motion.div
                  className="h-full rounded-full bg-emerald-600"
                  animate={{ width: ["18%", "86%", "42%", "100%"] }}
                  transition={{ duration: 4.8, repeat: Infinity, ease: "easeInOut" }}
                />
              </div>
              <div className="mt-3 grid grid-cols-2 gap-2 text-[10px] text-muted">
                <span>LAN first</span>
                <span className="text-right">Encrypted</span>
              </div>
            </div>
          </div>
        </MacWindow>
      </div>

      <div className="absolute left-1/2 top-[222px] z-30 -translate-x-1/2 sm:left-[70%] sm:top-[132px]">
        <AndroidPhone />
      </div>

      <TransferChip icon={File} label="proposal.pdf" delay={0.2} />
      <TransferChip icon={ImageIcon} label="photo.png" delay={1.5} reverse tone="green" />
      <TransferChip icon={Clipboard} label="clipboard" delay={2.7} />
    </div>
  );
}

export { HeroTransfersVisual as HeroSyncVisual };
