"use client";

import { FadeIn } from "./FadeIn";
import { PairingVisual, SyncStepVisual } from "./visuals/ProblemVisual";

const steps = [
  {
    num: "01",
    title: "Pair once",
    desc: "Open both apps. A 6-digit code appears on one. Type it on the other. That's it. No email, no password, no server account.",
    visual: <PairingVisual />,
  },
  {
    num: "02",
    title: "Move what you need",
    desc: "Copy text on either side. Take a screenshot on Android — it shows up on your Mac. Drop files or use the share sheet. Receiving is automatic.",
    visual: <SyncStepVisual />,
  },
  {
    num: "03",
    title: "Stay in control",
    desc: "Everything is encrypted on your devices before it leaves. The relay only ever sees ciphertext and forgets the key after pairing. Large files prefer your local Wi-Fi.",
  },
];

export function HowItWorks() {
  return (
    <section id="how-it-works" className="px-6 py-20 md:py-28">
      <div className="mx-auto max-w-[1100px]">
        <FadeIn>
          <div className="max-w-2xl">
            <p className="text-xs uppercase tracking-[2px] text-muted font-medium">TWO MINUTES TO CONNECTED</p>
            <h2 className="mt-3 text-2xl sm:text-3xl md:text-4xl font-semibold tracking-tight">
              How it works
            </h2>
          </div>
        </FadeIn>

        <div className="mt-12 md:mt-16 space-y-14 md:space-y-16">
          {steps.map((step, i) => (
            <FadeIn key={step.num} delay={i + 1}>
              <div className="grid gap-8 md:grid-cols-12 md:gap-10 items-start">
                <div className="md:col-span-5">
                  <div className="flex items-center gap-3">
                    <span className="font-mono text-[11px] tracking-[2px] text-foreground font-medium">{step.num}</span>
                    <div className="h-px flex-1 bg-divider" />
                  </div>
                  <h3 className="mt-3 text-xl sm:text-2xl font-semibold tracking-tight">{step.title}</h3>
                  <p className="mt-3 text-[14.5px] leading-relaxed text-muted max-w-[38ch]">{step.desc}</p>
                </div>

                <div className="md:col-span-7">
                  {step.visual ? (
                    <div className="max-w-[560px]">{step.visual}</div>
                  ) : (
                    <div className="rounded-[10px] border border-divider bg-panel p-8 text-sm text-muted">
                      LAN-first for files and screenshots. Encrypted relay keeps working even when you’re apart.
                    </div>
                  )}
                </div>
              </div>
            </FadeIn>
          ))}
        </div>
      </div>
    </section>
  );
}
