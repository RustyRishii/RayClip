"use client";

import { Clipboard, File, Image as ImageIcon } from "lucide-react";
import { FadeIn } from "./FadeIn";

const items = [
  {
    icon: Clipboard,
    title: "Clipboard text",
    description:
      "Copy on one device, paste on the other. Links, notes, snippets, commands — anything in your clipboard arrives instantly and decrypted only on your paired devices.",
  },
  {
    icon: ImageIcon,
    title: "Screenshots & images",
    description:
      "Screenshots taken on Android are automatically offered on your Mac. View in the notch, copy to clipboard, download, or open in Preview. Private by default.",
  },
  {
    icon: File,
    title: "Files & documents",
    description:
      "Share photos, PDFs, or small batches of files. LAN transfer when devices are on the same network (fast and direct). Encrypted relay as fallback — the server never sees plaintext.",
  },
];

export function WhatYouCanShare() {
  return (
    <section id="what-moves" className="px-6 py-20 md:py-28">
      <div className="mx-auto max-w-[1100px]">
        <FadeIn>
          <div className="text-center">
            <p className="text-xs uppercase tracking-[2px] text-muted font-medium">PRODUCTIVITY WITHOUT FRICTION</p>
            <h2 className="mt-3 text-2xl sm:text-3xl md:text-4xl font-semibold tracking-tight">
              What moves between your devices
            </h2>
            <p className="mt-4 max-w-md mx-auto text-muted text-[15px]">
              Three things. All end-to-end encrypted. No accounts, no extra apps, no vendor lock-in.
            </p>
          </div>
        </FadeIn>

        <div className="mt-12 md:mt-16 grid gap-4 md:gap-5 sm:grid-cols-3">
          {items.map((item, index) => (
            <FadeIn key={item.title} delay={index + 1}>
              <div className="card h-full p-6 flex flex-col">
                <div className="flex h-9 w-9 items-center justify-center rounded-md border border-foreground/10 bg-panel-2">
                  <item.icon size={18} strokeWidth={1.75} className="text-foreground" />
                </div>
                <h3 className="mt-5 text-[15px] font-semibold tracking-tight">{item.title}</h3>
                <p className="mt-2.5 text-[13.5px] leading-relaxed text-muted flex-1">
                  {item.description}
                </p>
              </div>
            </FadeIn>
          ))}
        </div>
      </div>
    </section>
  );
}
