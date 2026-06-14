"use client";

import { motion } from "framer-motion";
import type { ComponentType, ReactNode } from "react";
import { Clipboard, Lock, Server, Unlock } from "lucide-react";

export function EncryptionVisual() {
  return (
    <div
      className="mt-12 md:mt-0 rounded-[10px] border border-divider bg-panel p-6 md:p-8 shadow-[0_1px_2px_rgba(0,0,0,0.04)]"
      aria-hidden="true"
    >
      <div className="space-y-4">
        <FlowRow
          icon={Clipboard}
          label="Plaintext clip"
          content={
            <p className="text-xs font-medium">&quot;Hello from Mac&quot;</p>
          }
        />

        <Arrow />

        <FlowRow
          icon={Lock}
          label="Encrypted on-device"
          content={
            <p className="font-mono text-[10px] text-muted break-all">
              U2FsdGVkX1+abc123…encrypted…xyz789==
            </p>
          }
        />

        <Arrow />

        <FlowRow
          icon={Server}
          label="Relay sees only"
          content={
            <p className="font-mono text-[10px] text-muted">
              ciphertext · cannot decrypt
            </p>
          }
          muted
        />

        <Arrow />

        <FlowRow
          icon={Unlock}
          label="Decrypted on peer"
          content={
            <p className="text-xs font-medium">&quot;Hello from Mac&quot;</p>
          }
          highlight
        />
      </div>
    </div>
  );
}

function FlowRow({
  icon: Icon,
  label,
  content,
  muted,
  highlight,
}: {
  icon: ComponentType<{ size?: number; className?: string }>;
  label: string;
  content: ReactNode;
  muted?: boolean;
  highlight?: boolean;
}) {
  return (
    <div
      className={`flex items-start gap-3 rounded-[6px] border p-3 ${
        highlight
          ? "border-foreground bg-panel-2"
          : muted
            ? "border-dashed border-muted bg-panel-2/60"
            : "border-foreground/15 bg-panel-2"
      }`}
    >
      <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded border border-foreground/15 bg-panel">
        <Icon size={14} className="text-foreground" />
      </div>
      <div className="min-w-0 flex-1">
        <p className="text-[10px] uppercase tracking-widest text-muted mb-1">
          {label}
        </p>
        {content}
      </div>
    </div>
  );
}

function Arrow() {
  return (
    <div className="flex justify-center">
      <motion.div
        className="text-muted text-sm"
        animate={{ y: [0, 2, 0] }}
        transition={{ duration: 1.2, repeat: Infinity }}
      >
        ↓
      </motion.div>
    </div>
  );
}

export function FlowPipelineVisual() {
  const steps = [
    { icon: Clipboard, label: "Copy on Android" },
    { icon: Lock, label: "Encrypted on-device" },
    { icon: Server, label: "Relay (ciphertext only)" },
    { icon: Unlock, label: "Decrypted on Mac" },
  ];

  return (
    <div className="mt-16 md:mt-20" aria-hidden="true">
      {/* Desktop pipeline */}
      <div className="hidden md:block rounded-[10px] border border-divider bg-panel p-8 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
        <div className="flex items-center justify-between">
          {steps.map((step, i) => (
            <div key={step.label} className="flex items-center flex-1">
              <div className="flex flex-col items-center flex-1">
                <div className="flex h-12 w-12 items-center justify-center rounded-full border-2 border-foreground bg-panel-2">
                  <step.icon size={20} className="text-foreground" />
                </div>
                <p className="mt-3 text-[10px] font-medium uppercase tracking-widest text-muted text-center max-w-[120px] leading-tight">
                  {step.label}
                </p>
              </div>
              {i < steps.length - 1 && (
                <div className="flex-1 flex items-center px-2 -mt-6">
                  <div className="h-px flex-1 bg-foreground/20 relative">
                    <motion.div
                      className="absolute top-1/2 -translate-y-1/2 h-1.5 w-1.5 rounded-full bg-foreground"
                      animate={{ left: ["0%", "100%"] }}
                      transition={{
                        duration: 2,
                        repeat: Infinity,
                        delay: i * 0.5,
                        ease: "linear",
                      }}
                    />
                  </div>
                </div>
              )}
            </div>
          ))}
        </div>
      </div>

      {/* Mobile pipeline */}
      <div className="md:hidden rounded-[10px] border border-divider bg-panel p-6 space-y-0 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
        {steps.map((step, i) => (
          <div key={step.label} className="flex flex-col items-center">
            <div className="flex items-center gap-3 w-full">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full border-2 border-foreground bg-panel-2">
                <step.icon size={16} />
              </div>
              <p className="text-xs font-medium uppercase tracking-wider text-muted">
                {step.label}
              </p>
            </div>
            {i < steps.length - 1 && (
              <div className="w-px h-6 bg-foreground/15 my-1 ml-5 self-start" />
            )}
          </div>
        ))}
      </div>
    </div>
  );
}

export function FeatureShowcaseVisual() {
  return (
    <div
      className="mt-16 md:mt-20 grid grid-cols-1 md:grid-cols-3 gap-4"
      aria-hidden="true"
    >
      <ShowcaseCard title="One-tap send">
        <div className="relative mx-auto w-[100px]">
          <div className="rounded-[18px] border-2 border-foreground/15 bg-panel-2 h-[140px] p-2">
            <div className="h-full rounded-[12px] bg-panel" />
          </div>
          <motion.div
            className="absolute -bottom-1 -right-2 flex h-10 w-10 items-center justify-center rounded-full border-2 border-foreground bg-panel shadow-sm"
            animate={{ scale: [1, 1.08, 1] }}
            transition={{ duration: 2, repeat: Infinity }}
          >
            <Clipboard size={16} />
          </motion.div>
        </div>
      </ShowcaseCard>

      <ShowcaseCard title="Auto receive">
        <div className="rounded-md border border-foreground/15 bg-panel-2 p-3 mx-auto max-w-[160px]">
          <div className="flex items-center gap-2 mb-2">
            <div className="h-2 w-2 rounded-full bg-foreground" />
            <span className="text-[10px] font-medium">Clip received</span>
          </div>
          <p className="text-[10px] text-muted">Copied to clipboard</p>
        </div>
      </ShowcaseCard>

      <ShowcaseCard title="File transfer">
        <div className="flex items-center justify-center gap-2">
          <div className="rounded border border-foreground/15 bg-panel-2 p-2">
            <div className="h-8 w-6 border border-foreground/10 bg-panel" />
            <p className="text-[8px] mt-1 text-muted">photo.png</p>
          </div>
          <span className="text-muted">→</span>
          <div className="rounded border border-foreground bg-panel-2 p-2">
            <div className="h-8 w-6 border border-foreground/20 bg-panel" />
            <p className="text-[8px] mt-1 font-medium">Saved</p>
          </div>
        </div>
      </ShowcaseCard>
    </div>
  );
}

function ShowcaseCard({
  title,
  children,
}: {
  title: string;
  children: ReactNode;
}) {
  return (
    <div className="rounded-[10px] border border-divider bg-panel p-6 flex flex-col items-center shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
      <p className="text-[10px] uppercase tracking-widest text-muted mb-4">
        {title}
      </p>
      {children}
    </div>
  );
}
