import Image from "next/image";
import { DownloadButtons } from "./DownloadButtons";
import { FadeIn } from "./FadeIn";
import { DeviceVisual } from "./visuals/DeviceVisual";

const facts = [
  { label: "Pairing", value: "QR or Code" },
  { label: "Identity", value: "No Accounts" },
  { label: "Security", value: "End-to-End Encrypted" },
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
            Universal clipboard for Mac &amp; Android
          </span>
        </FadeIn>

        <FadeIn delay={1}>
          <h1 className="mt-7 max-w-[12ch] text-[56px] font-semibold leading-[1] text-foreground sm:text-[72px]">
            Rayclip
          </h1>
        </FadeIn>

        <FadeIn delay={2}>
          <p className="mt-6 w-full max-w-[620px] text-[18px] leading-7 text-muted sm:text-[20px] sm:leading-8">
            Move clipboard text, screenshots, and files between your devices.
            No accounts, no cloud detours, no sending things to yourself.
          </p>
        </FadeIn>

        <FadeIn delay={3}>
          <div className="mt-9">
            <DownloadButtons size="large" />
          </div>
        </FadeIn>

        <FadeIn delay={4}>
          <ul className="mt-8 grid w-full max-w-[620px] overflow-hidden rounded-[6px] border border-divider bg-panel text-left sm:grid-cols-3">
            {facts.map((item) => (
              <li key={item.label} className="border-b border-divider px-4 py-3 last:border-b-0 sm:border-b-0 sm:border-r sm:last:border-r-0">
                <p className="text-[12px] leading-4 text-muted-2">{item.label}</p>
                <p className="mt-1 text-[13px] font-medium leading-5 text-foreground">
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
