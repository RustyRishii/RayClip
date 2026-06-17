"use client";

import { motion, useScroll, useSpring } from "framer-motion";
import { Menu, X } from "lucide-react";
import Link from "next/link";
import { useEffect, useState } from "react";
import { Logo } from "./Logo";

const links = [
  { href: "#what-moves", label: "What moves" },
  { href: "#how-it-works", label: "How it works" },
  { href: "#security", label: "Security" },
];

export function Navbar() {
  const [open, setOpen] = useState(false);
  const [scrolled, setScrolled] = useState(false);
  const { scrollYProgress } = useScroll();
  const progress = useSpring(scrollYProgress, {
    stiffness: 140,
    damping: 24,
    restDelta: 0.001,
  });

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 8);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  return (
    <header
      className={`fixed inset-x-0 top-0 z-50 transition-all duration-300 ${
        scrolled
          ? "border-b border-divider/70 bg-background/72 backdrop-blur-xl"
          : "border-b border-transparent bg-transparent"
      }`}
    >
      <nav className="mx-auto flex max-w-[1080px] items-center justify-between px-5 py-4 sm:px-6">
        <Link href="#home" className="transition-opacity hover:opacity-70">
          <Logo />
        </Link>

        <div className="hidden items-center gap-7 md:flex">
          {links.map((link) => (
            <Link
              key={link.href}
              href={link.href}
              className="link-underline text-[13.5px] text-muted transition-colors hover:text-foreground"
            >
              {link.label}
            </Link>
          ))}
        </div>

        <div className="flex items-center gap-2">
          <a
            href="#download"
            className="btn-primary hidden rounded-full px-4 py-2 text-[13.5px] font-medium md:inline-flex"
          >
            Download
          </a>

          <button
            type="button"
            className="p-2 text-foreground md:hidden"
            onClick={() => setOpen(!open)}
            aria-label={open ? "Close menu" : "Open menu"}
          >
            {open ? <X size={20} /> : <Menu size={20} />}
          </button>
        </div>
      </nav>

      <motion.div
        className="absolute inset-x-0 bottom-0 h-px origin-left bg-foreground"
        style={{ scaleX: progress }}
        aria-hidden="true"
      />

      <div
        className={`overflow-hidden border-divider bg-background/95 backdrop-blur-xl transition-[max-height,opacity] duration-300 md:hidden ${
          open ? "max-h-80 border-t opacity-100" : "max-h-0 opacity-0"
        }`}
      >
        <div className="mx-auto flex max-w-[1080px] flex-col px-5 py-3 sm:px-6">
          {links.map((link) => (
            <Link
              key={link.href}
              href={link.href}
              className="py-3 text-sm text-muted transition-colors hover:text-foreground"
              onClick={() => setOpen(false)}
            >
              {link.label}
            </Link>
          ))}
          <a
            href="#download"
            onClick={() => setOpen(false)}
            className="btn-primary mt-2 inline-flex items-center justify-center rounded-full px-4 py-2.5 text-sm font-medium"
          >
            Download
          </a>
        </div>
      </div>
    </header>
  );
}
