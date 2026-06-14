import {
  Code2,
  Keyboard,
  Lock,
  MousePointerClick,
  UserX,
  Wifi,
} from "lucide-react";
import { FadeIn } from "./FadeIn";
import { FeatureShowcaseVisual } from "./visuals/SectionVisuals";

const features = [
  {
    icon: Lock,
    title: "End-to-end encrypted",
    description:
      "AES-256-GCM. The relay only forwards ciphertext and cannot read anything you send.",
  },
  {
    icon: UserX,
    title: "No accounts, ever",
    description: "6-digit code pairing. No email, no login, no third-party identity.",
  },
  {
    icon: Keyboard,
    title: "Your keyboard stays",
    description: "Gboard remains default. No IME hijacking or keyboard replacement required.",
  },
  {
    icon: MousePointerClick,
    title: "One-tap from Android",
    description: "Floating bubble or text-selection menu. Live confirmation when it lands.",
  },
  {
    icon: Wifi,
    title: "LAN when possible",
    description: "Screenshots and files transfer directly over Wi-Fi when devices are local. Relay is the reliable fallback.",
  },
  {
    icon: Code2,
    title: "Open source + self-host",
    description: "Read the code. Run your own relay. Donation-funded public server available.",
  },
];

export function Features() {
  return (
    <section id="features" className="px-6 py-20 md:py-28">
      <div className="mx-auto max-w-[1100px]">
        <FadeIn>
          <div className="max-w-2xl">
            <p className="text-xs uppercase tracking-[2px] text-muted font-medium">BUILT FOR HOW PEOPLE ACTUALLY WORK</p>
            <h2 className="mt-3 text-2xl sm:text-3xl md:text-4xl font-semibold tracking-tight">
              Thoughtfully constrained.
            </h2>
          </div>
        </FadeIn>

        <FadeIn delay={1}>
          <FeatureShowcaseVisual />
        </FadeIn>

        <div className="mt-12 md:mt-16 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {features.map((feature, i) => (
            <FadeIn key={feature.title} delay={i + 2}>
              <div className="card h-full p-6">
                <div className="flex h-9 w-9 items-center justify-center rounded-md border border-foreground/10 bg-panel-2">
                  <feature.icon
                    size={17}
                    strokeWidth={1.75}
                    className="text-foreground"
                    aria-hidden="true"
                  />
                </div>
                <h3 className="mt-4 text-[15px] font-semibold tracking-tight text-foreground">
                  {feature.title}
                </h3>
                <p className="mt-2 text-[13.5px] leading-relaxed text-muted">
                  {feature.description}
                </p>
              </div>
            </FadeIn>
          ))}
        </div>

        <FadeIn delay={4}>
          <p className="mt-10 text-center text-sm text-muted max-w-md mx-auto">
            The public relay is kept running by donations. No subscriptions. No growth hacks. Just a simple encrypted pipe.
          </p>
        </FadeIn>
      </div>
    </section>
  );
}
