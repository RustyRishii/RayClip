import { Clipboard, Image as ImageIcon, File } from "lucide-react";
import { FadeIn } from "./FadeIn";

const items = [
  {
    icon: Clipboard,
    title: "Clipboard text",
    description:
      "Copy on one device, paste on the other. Links, notes, snippets, and commands arrive instantly — decrypted only on your paired devices.",
  },
  {
    icon: ImageIcon,
    title: "Screenshots & images",
    description:
      "Screenshots from Android show up on your Mac. Preview them, copy to clipboard, download, or open in Preview — never overwriting silently.",
  },
  {
    icon: File,
    title: "Files & documents",
    description:
      "Send photos, PDFs, or small batches of files. They travel directly over Wi-Fi when devices are local, with the encrypted relay as fallback.",
  },
];

export function WhatMoves() {
  return (
    <section id="what-moves" className="px-5 py-24 sm:px-6 md:py-32">
      <div className="mx-auto max-w-[1080px]">
        <FadeIn>
          <p className="text-[12px] font-medium uppercase tracking-[2.5px] text-muted-2">
            What moves
          </p>
          <h2 className="mt-3 max-w-[18ch] text-[2rem] font-semibold tracking-[-0.02em] sm:text-[2.6rem]">
            Three things, between your devices.
          </h2>
          <p className="mt-4 max-w-[52ch] text-[15px] leading-relaxed text-muted">
            All end-to-end encrypted. No accounts, no extra apps, no lock-in.
          </p>
        </FadeIn>

        <div className="mt-12 grid gap-4 sm:grid-cols-3 md:mt-16">
          {items.map((item, i) => (
            <FadeIn key={item.title} delay={i + 1}>
              <div className="card group h-full p-6">
                <div className="flex h-11 w-11 items-center justify-center rounded-[11px] border border-divider bg-panel-2 transition-colors duration-300 group-hover:bg-foreground">
                  <item.icon
                    size={19}
                    strokeWidth={1.85}
                    className="text-foreground transition-colors duration-300 group-hover:text-background"
                  />
                </div>
                <h3 className="mt-5 text-[16px] font-semibold tracking-tight">
                  {item.title}
                </h3>
                <p className="mt-2.5 text-[13.5px] leading-relaxed text-muted">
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
