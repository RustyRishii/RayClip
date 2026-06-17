import { DownloadButtons } from "./DownloadButtons";
import { FadeIn } from "./FadeIn";
import { DeviceVisual } from "./visuals/DeviceVisual";

const trust = ["Pair by QR or code", "No accounts", "End-to-end encrypted", "Open source"];

export function Hero() {
  return (
    <section
      id="home"
      className="relative overflow-hidden px-5 pb-16 pt-28 sm:px-6 lg:pt-36"
    >
      <div className="mx-auto flex w-full max-w-[1080px] flex-col items-center text-center">
        <FadeIn>
          <span className="inline-flex items-center gap-2 rounded-full border border-divider bg-panel px-3.5 py-1.5 text-[12px] font-medium text-muted">
            <span className="h-1.5 w-1.5 rounded-full bg-foreground soft-pulse" />
            Universal clipboard for Mac &amp; Android
          </span>
        </FadeIn>

        <FadeIn delay={1}>
          <h1 className="mt-7 max-w-[14ch] text-[2.85rem] font-semibold leading-[1.02] tracking-[-0.03em] text-foreground sm:text-[3.75rem] lg:text-[4.25rem]">
            Mac and Android.
            <br />
            <span className="text-muted-2">Finally in sync.</span>
          </h1>
        </FadeIn>

        <FadeIn delay={2}>
          <p className="mt-6 max-w-[560px] text-[16px] leading-relaxed text-muted sm:text-[18px]">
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
          <ul className="mt-7 flex flex-wrap items-center justify-center gap-x-5 gap-y-2 text-[12.5px] text-muted">
            {trust.map((item) => (
              <li key={item} className="flex items-center gap-1.5">
                <span className="h-1 w-1 rounded-full bg-muted-2" />
                {item}
              </li>
            ))}
          </ul>
        </FadeIn>

        <FadeIn delay={5} className="mt-14 w-full sm:mt-16">
          <DeviceVisual />
        </FadeIn>
      </div>
    </section>
  );
}
