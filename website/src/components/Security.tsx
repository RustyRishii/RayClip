"use client";

import { motion } from "framer-motion";
import { Clipboard, Lock, Server, Unlock } from "lucide-react";
import type { ComponentType, ReactNode } from "react";
import { FadeIn } from "./FadeIn";

type IconType = ComponentType<{ size?: number; className?: string; strokeWidth?: number }>;

const flow: { icon: IconType; label: string; value: string; mono?: boolean; dim?: boolean }[] = [
  { icon: Clipboard, label: "On your device", value: "“ssh deploy@rayclip.io”" },
  { icon: Lock, label: "Encrypted", value: "U2FsdGVkX1+abc…xyz==", mono: true },
  { icon: Server, label: "Relay sees only", value: "ciphertext · can’t decrypt", mono: true, dim: true },
  { icon: Unlock, label: "Decrypted on peer", value: "“ssh deploy@rayclip.io”" },
];

export function Security() {
  return (
    <section id="security" className="px-5 py-24 sm:px-6 md:py-32">
      <div className="mx-auto max-w-[1080px]">
        <div className="grid gap-12 lg:grid-cols-2 lg:gap-16 lg:items-center">
          <div>
            <FadeIn>
              <p className="text-[12px] font-medium uppercase tracking-[2.5px] text-muted-2">
                Security
              </p>
              <h2 className="mt-3 max-w-[14ch] text-[2rem] font-semibold tracking-[-0.02em] sm:text-[2.6rem]">
                Private by design.
              </h2>
            </FadeIn>

            <div className="mt-8 space-y-5 text-[14.5px] leading-relaxed text-muted">
              <FadeIn delay={1}>
                <p>
                  Clips and images are encrypted on your device, travel as
                  ciphertext, and expire quickly on the server. The relay never
                  sees a single byte of plaintext.
                </p>
              </FadeIn>
              <FadeIn delay={2}>
                <p>
                  The server only creates a short-lived room key during the
                  two-minute pairing window, hands it to your two devices, then
                  forgets it completely.
                </p>
              </FadeIn>
            </div>

            <FadeIn delay={3}>
              <p className="mt-8 inline-block border-l-2 border-foreground/40 pl-3 font-mono text-[12px] text-muted">
                AES-256-GCM · per-pair key · ciphertext only
              </p>
            </FadeIn>
          </div>

          <FadeIn delay={1}>
            <div className="card space-y-2.5 p-5 sm:p-6">
              {flow.map((row, i) => (
                <div key={row.label}>
                  <div
                    className={`flex items-center gap-3 rounded-[10px] border p-3 ${
                      row.dim
                        ? "border-dashed border-divider bg-panel-2/50"
                        : "border-divider bg-panel-2"
                    }`}
                  >
                    <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-[8px] border border-divider bg-panel">
                      <row.icon size={15} className="text-foreground" strokeWidth={1.9} />
                    </div>
                    <div className="min-w-0">
                      <p className="text-[10px] font-medium uppercase tracking-[1.5px] text-muted-2">
                        {row.label}
                      </p>
                      <p
                        className={`truncate text-[13px] ${
                          row.mono ? "font-mono text-[11.5px] text-muted" : "font-medium text-foreground"
                        }`}
                      >
                        {row.value}
                      </p>
                    </div>
                  </div>
                  {i < flow.length - 1 && (
                    <div className="flex justify-center py-0.5">
                      <motion.span
                        className="text-[13px] text-muted-2"
                        animate={{ y: [0, 3, 0] }}
                        transition={{ duration: 1.4, repeat: Infinity, delay: i * 0.2 }}
                      >
                        ↓
                      </motion.span>
                    </div>
                  )}
                </div>
              ))}
            </div>
          </FadeIn>
        </div>
      </div>
    </section>
  );
}
