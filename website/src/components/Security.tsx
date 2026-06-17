import { FadeIn } from "./FadeIn";
import { EncryptionVisual } from "./visuals/SectionVisuals";

export function Security() {
  return (
    <section id="security" className="px-6 py-20 md:py-28">
      <div className="mx-auto max-w-[1100px]">
        <div className="grid gap-12 lg:grid-cols-2 lg:gap-16 lg:items-start">
          <div>
            <FadeIn>
              <p className="text-xs uppercase tracking-[2px] text-muted font-medium">PRIVACY THAT DOESN’T ASK FOR TRUST</p>
              <h2 className="mt-3 text-2xl sm:text-3xl md:text-4xl font-semibold tracking-tight">
                Private by design.
              </h2>
            </FadeIn>

            <div className="mt-8 md:mt-10 space-y-5 text-[14.5px] leading-relaxed text-muted">
              <FadeIn delay={1}>
                <p>
                  The server only creates a short-lived room key during the two-minute pairing window and hands it to your two devices. Then it forgets the key completely.
                </p>
              </FadeIn>
              <FadeIn delay={2}>
                <p>
                  After pairing, the relay cannot decrypt a single byte it forwards. Clips and images are encrypted on your device, travel as ciphertext, and expire quickly on the server.
                </p>
              </FadeIn>
            </div>

            <FadeIn delay={3}>
              <p className="mt-8 font-mono text-xs text-muted border-l-2 border-foreground/30 pl-3">
                AES-256-GCM · per-pair key · server sees ciphertext only
              </p>
            </FadeIn>
          </div>

          <FadeIn delay={1}>
            <EncryptionVisual />
          </FadeIn>
        </div>
      </div>
    </section>
  );
}
