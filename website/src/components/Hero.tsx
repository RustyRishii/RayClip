import { DownloadButtons } from "./DownloadButtons";
import { HeroTransfersVisual } from "./visuals/HeroSyncVisual";

const stats = [
  {
    value: "3 hrs",
    label: "saved every month by skipping chat and email loops.",
  },
  {
    value: "Same Wi-Fi",
    label: "keeps transfers direct between your Mac and Android.",
  },
  {
    value: "No accounts",
    label: "pair once and share files without cloud detours.",
  },
];

export function Hero() {
  return (
    <section id="home" className="relative min-h-[100dvh] overflow-hidden px-5 pb-10 pt-24 sm:px-6 lg:pt-28">
      <div
        className="absolute inset-0 -z-10 bg-background"
        aria-hidden="true"
      />
      <div className="mx-auto flex w-full max-w-[1120px] flex-col items-center text-center">
        <div
          className="inline-flex items-center rounded-full border px-4 py-2 text-[12px] font-semibold text-foreground shadow-[0_8px_26px_rgba(0,0,0,0.06)]"
          style={{
            background: "rgba(255,255,255,0.72)",
            borderColor: "var(--accent-line)",
          }}
        >
          Mac + Android on the same Wi-Fi
        </div>

        <h1 className="mt-6 max-w-[1080px] font-serif text-[3.05rem] font-normal leading-[0.98] text-brand tracking-normal sm:text-[4rem] lg:text-[4.35rem]">
          Mac and Android. Connected.
        </h1>

        <p className="mt-5 max-w-[650px] text-[16px] leading-relaxed text-muted sm:text-[18px]">
          Share clipboard, screenshots, and files without accounts, cloud detours, or sending things to yourself.
        </p>

        <div className="mt-7">
          <DownloadButtons size="large" />
        </div>

        <div className="mt-8 w-full sm:mt-10">
          <HeroTransfersVisual />
        </div>

        <div className="mt-10 grid w-full gap-0 overflow-hidden border-y border-divider/80 bg-white/72 backdrop-blur sm:grid-cols-3">
          {stats.map((stat, index) => (
            <div
              key={stat.value}
              className={`px-5 py-6 sm:px-8 sm:py-7 ${
                index > 0 ? "border-t border-divider/80 sm:border-l sm:border-t-0" : ""
              }`}
            >
              <div className="font-serif text-4xl font-normal leading-none text-brand sm:text-5xl lg:text-6xl">
                {stat.value}
              </div>
              <p className="mx-auto mt-3 max-w-[25ch] text-sm leading-relaxed text-muted">
                {stat.label}
              </p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
