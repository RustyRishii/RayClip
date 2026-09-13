import { Clipboard, Image as ImageIcon, File } from "lucide-react";
import { FadeIn } from "./FadeIn";

const items = [
  {
    icon: Clipboard,
    title: "Clipboard text",
    description:
      "Copy on Mac, paste on Android with no friction. Android to Mac needs one tap (Android blocks background clipboard access). Links, notes, and commands — decrypted only on your paired devices.",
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
      "Send photos, PDFs, or folders between your own devices when both are on the same Wi-Fi. Built for local, everyday transfers — not another cloud drive.",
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
          <h2 className="mt-2 max-w-[22ch] text-[32px] font-semibold leading-10 text-foreground sm:text-[40px] sm:leading-[48px]">
            Stop sending things to yourself.
          </h2>
          <p className="mt-4 max-w-[56ch] text-[16px] leading-6 text-muted">
            Clipboard, screenshots, and files between Mac and Android — end-to-end
            encrypted, no accounts, no lock-in.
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
