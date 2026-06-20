import { FadeIn } from "./FadeIn";

export function InstallationHelp() {
  return (
    <section className="border-b border-white/10 bg-[#050505] px-5 py-16 text-white sm:px-6 md:py-20 xl:px-8">
      <div className="mx-auto max-w-[1200px]">
        <FadeIn>
          <h2 className="max-w-[16ch] text-[42px] font-medium leading-[1.05] tracking-normal text-white sm:text-[56px] md:text-[64px]">
            Facing installation issues?
          </h2>
        </FadeIn>

        <FadeIn delay={1}>
          <div className="mt-10 rounded-[12px] border border-white/10 bg-white/[0.12] px-6 py-7 sm:px-8 md:px-10 md:py-9">
            <p className="text-[26px] font-medium leading-[1.18] text-white/50 sm:text-[34px] md:text-[40px]">
              Currently we don&apos;t have an Apple Developer account, so macOS
              may show a popup after installing{" "}
              <strong className="font-medium text-white">Rayclip</strong>. Click{" "}
              <strong className="font-medium text-white">OK</strong>, then go to{" "}
              <strong className="font-medium text-white">
                Settings &gt; Privacy &amp; Security
              </strong>{" "}
              and scroll down until you see{" "}
              <strong className="font-medium text-white">Rayclip</strong> and an{" "}
              <strong className="font-medium text-white">Open anyway</strong>{" "}
              button. Click it once, then you can open{" "}
              <strong className="font-medium text-white">Rayclip</strong>.
            </p>
          </div>
        </FadeIn>
      </div>
    </section>
  );
}
