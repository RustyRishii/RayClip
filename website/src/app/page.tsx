import { CTAFooter } from "@/components/CTAFooter";
import { Hero } from "@/components/Hero";
import { HowItWorks } from "@/components/HowItWorks";
import { Navbar } from "@/components/Navbar";
import { Security } from "@/components/Security";
import { WhatMoves } from "@/components/WhatMoves";

export default function Home() {
  return (
    <>
      <Navbar />
      <main>
        <Hero />
        <WhatMoves />
        <HowItWorks />
        <Security />
        <CTAFooter />
      </main>
    </>
  );
}
