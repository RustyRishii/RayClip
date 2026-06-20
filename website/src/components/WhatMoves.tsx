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
    <section id="what-moves" className="px-5 py-20 sm:px-6 md:py-24 xl:px-8">
      <div className="mx-auto max-w-[1200px]">
        <FadeIn>
          <p className="text-[13px] font-medium leading-5 text-muted-2">
            What Moves
          </p>
          <h2 className="mt-2 max-w-[20ch] text-[32px] font-semibold leading-10 text-foreground sm:text-[40px] sm:leading-[48px]">
            Three payload types. One clipboard flow.
          </h2>
          <p className="mt-4 max-w-[56ch] text-[16px] leading-6 text-muted">
            All end-to-end encrypted. No accounts, no extra apps, no lock-in.
          </p>
        </FadeIn>

        <div className="mt-10 grid gap-4 sm:grid-cols-3">
          {items.map((item, i) => (
            <FadeIn key={item.title} delay={i + 1}>
              <div className="card group h-full p-6">
                <div className="flex h-10 w-10 items-center justify-center rounded-[6px] border border-divider bg-panel-2 transition-colors duration-150 group-hover:bg-foreground">
                  <item.icon
                    size={19}
                    strokeWidth={1.85}
                    className="text-foreground transition-colors duration-150 group-hover:text-background"
                  />
                </div>
                <h3 className="mt-5 text-[16px] font-semibold leading-6 text-foreground">
                  {item.title}
                </h3>
                <p className="mt-2 text-[14px] leading-5 text-muted">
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
