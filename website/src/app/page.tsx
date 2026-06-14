import { CTAFooter } from "@/components/CTAFooter";
import { Features } from "@/components/Features";
import { FlowDiagram } from "@/components/FlowDiagram";
import { Hero } from "@/components/Hero";
import { Navbar } from "@/components/Navbar";
import { SectionDivider } from "@/components/SectionDivider";
import { Security } from "@/components/Security";
import { WhatYouCanShare } from "@/components/WhatYouCanShare";
import { HowItWorks } from "@/components/HowItWorks";

export default function Home() {
  return (
    <>
      <Navbar />
      <main>
        <Hero />
        <SectionDivider />
        <WhatYouCanShare />
        <SectionDivider />
        <HowItWorks />
        <SectionDivider />
        <Features />
        <SectionDivider />
        <Security />
        <SectionDivider />
        <FlowDiagram />
        <SectionDivider />
        <CTAFooter />
      </main>
    </>
  );
}
