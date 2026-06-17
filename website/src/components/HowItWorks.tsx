"use client";

import { AnimatePresence, motion } from "framer-motion";
import { Check, QrCode, RotateCcw, ScanLine } from "lucide-react";
import { useCallback, useEffect, useRef, useState } from "react";
import { FadeIn } from "./FadeIn";
import { QRMatrix } from "./visuals/QRMatrix";

const steps = [
  {
    num: "01",
    title: "Pair once",
    desc: "Open both apps. Point your phone at the QR code on screen — or type the 6-digit code instead. No email, no password, no account.",
  },
  {
    num: "02",
    title: "Move what you need",
    desc: "Copy text on either side. Take a screenshot on Android and it lands on your Mac. Drop files or use the share sheet. Receiving is automatic.",
  },
  {
    num: "03",
    title: "Stay in control",
    desc: "Everything is encrypted on your device before it leaves. The relay only ever sees ciphertext and forgets the key after pairing.",
  },
];

const CODE = ["4", "8", "2", "9", "0", "1"];
type Mode = "qr" | "code";

function PairedBadge({ show }: { show: boolean }) {
  return (
    <div className="mt-5 flex h-9 items-center justify-center">
      <AnimatePresence>
        {show && (
          <motion.div
            initial={{ opacity: 0, scale: 0.9, y: 4 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={{ opacity: 0 }}
            transition={{ type: "spring", stiffness: 320, damping: 22 }}
            className="inline-flex items-center gap-1.5 rounded-full bg-foreground px-3.5 py-1.5 text-[12px] font-semibold text-background"
          >
            <Check size={13} strokeWidth={3} />
            Paired — devices connected
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}

function PairingDemo() {
  const [mode, setMode] = useState<Mode>("qr");
  const [filled, setFilled] = useState(0);
  const [scanning, setScanning] = useState(false);
  const [paired, setPaired] = useState(false);
  const containerRef = useRef<HTMLDivElement>(null);
  const timers = useRef<ReturnType<typeof setTimeout>[]>([]);

  const clearTimers = () => {
    timers.current.forEach(clearTimeout);
    timers.current = [];
  };

  const run = useCallback((m: Mode) => {
    clearTimers();
    setPaired(false);
    setFilled(0);
    setScanning(false);

    if (m === "code") {
      CODE.forEach((_, i) => {
        timers.current.push(setTimeout(() => setFilled(i + 1), 450 + i * 300));
      });
      timers.current.push(
        setTimeout(() => setPaired(true), 450 + CODE.length * 300 + 250)
      );
    } else {
      setScanning(true);
      timers.current.push(
        setTimeout(() => {
          setScanning(false);
          setPaired(true);
        }, 2200)
      );
    }
  }, []);

  const switchMode = (m: Mode) => {
    if (m === mode) return;
    setMode(m);
    run(m);
  };

  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (entry.isIntersecting) {
          run("qr");
          observer.disconnect();
        }
      },
      { threshold: 0.4 }
    );
    observer.observe(el);
    return () => {
      observer.disconnect();
      clearTimers();
    };
  }, [run]);

  return (
    <div ref={containerRef} className="card relative overflow-hidden p-6 sm:p-8">
      <div className="flex items-center justify-between gap-3">
        <div className="inline-flex rounded-full border border-divider bg-panel-2 p-0.5 text-[12px] font-medium">
          {(
            [
              { id: "qr" as Mode, label: "Scan QR", icon: QrCode },
              { id: "code" as Mode, label: "6-digit code", icon: ScanLine },
            ]
          ).map((opt) => {
            const active = mode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                onClick={() => switchMode(opt.id)}
                className={`relative inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 transition-colors ${
                  active ? "text-background" : "text-muted hover:text-foreground"
                }`}
              >
                {active && (
                  <motion.span
                    layoutId="pairing-tab"
                    className="absolute inset-0 -z-10 rounded-full bg-foreground"
                    transition={{ type: "spring", stiffness: 380, damping: 30 }}
                  />
                )}
                <opt.icon size={13} strokeWidth={2.2} />
                {opt.label}
              </button>
            );
          })}
        </div>

        <button
          type="button"
          onClick={() => run(mode)}
          className="group inline-flex shrink-0 items-center gap-1.5 rounded-full border border-divider px-2.5 py-1.5 text-[11px] font-medium text-muted transition-colors hover:text-foreground"
        >
          <RotateCcw
            size={12}
            className="transition-transform duration-500 group-hover:-rotate-180"
          />
          <span className="hidden sm:inline">Replay</span>
        </button>
      </div>

      <AnimatePresence mode="wait">
        {mode === "qr" ? (
          <motion.div
            key="qr"
            initial={{ opacity: 0, y: 8 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.22 }}
            className="mt-6 grid gap-4 sm:grid-cols-[1fr_auto_1fr] sm:items-center"
          >
            {/* Mac displays QR */}
            <div className="rounded-[12px] border border-divider bg-panel-2 p-4">
              <p className="text-[10px] font-medium uppercase tracking-[1.5px] text-muted-2">
                Mac shows
              </p>
              <div className="mx-auto mt-3 w-[112px] rounded-[10px] border border-divider bg-panel p-2.5">
                <QRMatrix />
              </div>
            </div>

            <div className="flex items-center justify-center text-muted-2">
              <span className="hidden sm:block">→</span>
              <span className="block sm:hidden">↓</span>
            </div>

            {/* Android scans */}
            <div className="rounded-[12px] border border-divider bg-panel p-4">
              <p className="text-[10px] font-medium uppercase tracking-[1.5px] text-muted-2">
                Android scans
              </p>
              <div className="relative mx-auto mt-3 w-[112px] overflow-hidden rounded-[10px] border border-divider bg-panel p-2.5">
                <div className={scanning ? "opacity-45" : "opacity-100 transition-opacity duration-300"}>
                  <QRMatrix />
                </div>

                {/* viewfinder brackets */}
                <span className="pointer-events-none absolute left-1.5 top-1.5 h-3.5 w-3.5 rounded-tl-[4px] border-l-2 border-t-2 border-foreground" />
                <span className="pointer-events-none absolute right-1.5 top-1.5 h-3.5 w-3.5 rounded-tr-[4px] border-r-2 border-t-2 border-foreground" />
                <span className="pointer-events-none absolute bottom-1.5 left-1.5 h-3.5 w-3.5 rounded-bl-[4px] border-b-2 border-l-2 border-foreground" />
                <span className="pointer-events-none absolute bottom-1.5 right-1.5 h-3.5 w-3.5 rounded-br-[4px] border-b-2 border-r-2 border-foreground" />

                {scanning && (
                  <span className="scan-sweep pointer-events-none absolute inset-x-2.5 h-[2px] rounded-full bg-foreground shadow-[0_0_8px_rgba(0,0,0,0.4)]" />
                )}

                <AnimatePresence>
                  {paired && (
                    <motion.span
                      initial={{ opacity: 0, scale: 0.6 }}
                      animate={{ opacity: 1, scale: 1 }}
                      className="absolute inset-0 flex items-center justify-center bg-background/70 backdrop-blur-[1px]"
                    >
                      <span className="flex h-9 w-9 items-center justify-center rounded-full bg-foreground text-background">
                        <Check size={18} strokeWidth={3} />
                      </span>
                    </motion.span>
                  )}
                </AnimatePresence>
              </div>
            </div>
          </motion.div>
        ) : (
          <motion.div
            key="code"
            initial={{ opacity: 0, y: 8 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.22 }}
            className="mt-6 grid gap-4 sm:grid-cols-[1fr_auto_1fr] sm:items-center"
          >
            <div className="rounded-[12px] border border-divider bg-panel-2 p-4">
              <p className="text-[10px] font-medium uppercase tracking-[1.5px] text-muted-2">
                Mac shows
              </p>
              <div className="mt-3 flex gap-1.5">
                {CODE.map((d, i) => (
                  <div
                    key={i}
                    className="flex h-8 w-6 items-center justify-center rounded-[6px] bg-foreground font-mono text-[14px] font-semibold text-background"
                  >
                    {d}
                  </div>
                ))}
              </div>
            </div>

            <div className="flex items-center justify-center">
              <motion.span
                className="text-muted-2"
                animate={{ x: [0, 5, 0] }}
                transition={{ duration: 1.5, repeat: Infinity }}
              >
                <span className="hidden sm:block">→</span>
                <span className="block sm:hidden">↓</span>
              </motion.span>
            </div>

            <div className="rounded-[12px] border border-divider bg-panel p-4">
              <p className="text-[10px] font-medium uppercase tracking-[1.5px] text-muted-2">
                Android enters
              </p>
              <div className="mt-3 flex gap-1.5">
                {CODE.map((d, i) => {
                  const active = i < filled;
                  return (
                    <div
                      key={i}
                      className={`flex h-8 w-6 items-center justify-center rounded-[6px] border font-mono text-[14px] font-semibold transition-colors duration-200 ${
                        active
                          ? "border-foreground text-foreground"
                          : "border-divider text-transparent"
                      }`}
                    >
                      <AnimatePresence mode="wait">
                        {active && (
                          <motion.span
                            key={d}
                            initial={{ opacity: 0, y: 6 }}
                            animate={{ opacity: 1, y: 0 }}
                            transition={{ duration: 0.18 }}
                          >
                            {d}
                          </motion.span>
                        )}
                      </AnimatePresence>
                    </div>
                  );
                })}
              </div>
            </div>
          </motion.div>
        )}
      </AnimatePresence>

      <PairedBadge show={paired} />
    </div>
  );
}

export function HowItWorks() {
  return (
    <section id="how-it-works" className="px-5 py-24 sm:px-6 md:py-32">
      <div className="mx-auto max-w-[1080px]">
        <FadeIn>
          <p className="text-[12px] font-medium uppercase tracking-[2.5px] text-muted-2">
            How it works
          </p>
          <h2 className="mt-3 max-w-[16ch] text-[2rem] font-semibold tracking-[-0.02em] sm:text-[2.6rem]">
            Two minutes to connected.
          </h2>
        </FadeIn>

        <div className="mt-12 grid gap-12 md:mt-16 md:grid-cols-2 md:gap-16 md:items-center">
          <div className="space-y-8">
            {steps.map((step, i) => (
              <FadeIn key={step.num} delay={i + 1}>
                <div className="flex gap-5">
                  <span className="font-mono text-[13px] font-medium text-muted-2">
                    {step.num}
                  </span>
                  <div className="flex-1 border-l border-divider pl-5">
                    <h3 className="text-[18px] font-semibold tracking-tight">
                      {step.title}
                    </h3>
                    <p className="mt-2 max-w-[42ch] text-[14px] leading-relaxed text-muted">
                      {step.desc}
                    </p>
                  </div>
                </div>
              </FadeIn>
            ))}
          </div>

          <FadeIn delay={2}>
            <PairingDemo />
          </FadeIn>
        </div>
      </div>
    </section>
  );
}
