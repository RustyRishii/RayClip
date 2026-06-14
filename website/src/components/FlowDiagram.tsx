import { FadeIn } from "./FadeIn";
import { FlowPipelineVisual } from "./visuals/SectionVisuals";

export function FlowDiagram() {
  return (
    <section className="px-6 py-20 md:py-28">
      <div className="mx-auto max-w-[1100px]">
        <FadeIn>
          <div className="max-w-2xl">
            <p className="text-xs uppercase tracking-[2px] text-muted font-medium">THE SAME PIPE FOR EVERYTHING</p>
            <h2 className="mt-3 text-2xl sm:text-3xl md:text-4xl font-semibold tracking-tight">
              What happens when you send.
            </h2>
            <p className="mt-3 text-muted text-[14.5px]">
              Text, screenshots, and files all follow the same minimal, encrypted path.
            </p>
          </div>
        </FadeIn>

        <FadeIn delay={1}>
          <FlowPipelineVisual />
        </FadeIn>
      </div>
    </section>
  );
}
