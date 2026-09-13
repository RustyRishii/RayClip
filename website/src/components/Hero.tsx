import Image from "next/image";
import { DownloadButtons } from "./DownloadButtons";
import { FadeIn } from "./FadeIn";
import { DeviceVisual } from "./visuals/DeviceVisual";

const facts = [
  { label: "Pairing", value: "QR or Code" },
  { label: "Identity", value: "No Accounts" },
  { label: "Pricing", value: "$5 One-Time" },
];

export function Hero() {
  return (
    <section
      id="home"
      className="relative overflow-hidden border-b border-divider bg-background px-5 pb-16 pt-28 sm:px-6 lg:pt-32 xl:px-8"
    >
      <div className="mx-auto flex w-full max-w-[1200px] min-w-0 flex-col items-center text-center">
        <FadeIn>
          <span className="inline-flex items-center gap-2 rounded-full border border-divider bg-panel px-3 py-1 text-[12px] font-medium leading-4 text-muted">
            <Image
              src="/rayclip-icon.png"
              alt=""
              width={16}
              height={16}
              className="rounded-[4px]"
              priority
            />
            Clipboard &amp; files for Mac + Android
          </span>
        </FadeIn>

        <FadeIn delay={1}>
          <h1 className="mt-7 max-w-[12ch] text-[56px] font-semibold leading-[1] text-foreground sm:text-[72px]">
            Rayclip
          </h1>
        </FadeIn>

        <FadeIn delay={2}>
          <p className="mt-6 w-full max-w-[620px] text-[18px] leading-7 text-muted sm:text-[20px] sm:leading-8">
            Mac and Android finally feel connected. Sync clipboard text, move
            screenshots, and share files — without WhatsApp-to-self, email
            drafts, or another cloud account.
          </p>
        </FadeIn>

        <FadeIn delay={3}>
          <div className="mt-9">
            <DownloadButtons size="large" />
            <p className="mt-4 text-[13px] leading-5 text-muted-2">
              Buy once on Google Play · Mac app is free
            </p>
          </div>
        </FadeIn>

        <FadeIn delay={4}>
          <ul className="mt-8 grid w-full max-w-[620px] grid-cols-3 overflow-hidden rounded-[6px] border border-divider bg-panel text-center sm:text-left">
            {facts.map((item) => (
              <li
                key={item.label}
                className="min-w-0 border-r border-divider px-2 py-3 last:border-r-0 sm:px-4"
              >
                <p className="text-[11px] leading-4 text-muted-2 sm:text-[12px]">
                  {item.label}
                </p>
                <p className="mt-1 text-[12px] font-medium leading-4 text-foreground sm:text-[13px] sm:leading-5">
                  {item.value}
                </p>
              </li>
            ))}
          </ul>
        </FadeIn>

        <FadeIn delay={5} className="mt-12 w-full sm:mt-14">
          <DeviceVisual />
        </FadeIn>
      </div>
    </section>
  );
}
