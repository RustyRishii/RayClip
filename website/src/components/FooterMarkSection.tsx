import { Instrument_Serif } from "next/font/google";

const markFont = Instrument_Serif({
  subsets: ["latin"],
  style: ["italic"],
  weight: ["400"],
});

export function FooterMarkSection() {
  return (
    <section
      aria-hidden="true"
      className="overflow-hidden bg-foreground px-5 sm:px-6 xl:px-8"
    >
      <div className="relative mx-auto max-w-[1200px] h-[clamp(140px,26vw,240px)]">
        <p
          className={`${markFont.className} pointer-events-none absolute bottom-0 left-1/2 w-max max-w-none -translate-x-1/2 translate-y-[38%] select-none whitespace-nowrap text-[clamp(128px,28vw,340px)] italic leading-none text-white/[0.07]`}
        >
          Rayclip
        </p>
      </div>
    </section>
  );
}
