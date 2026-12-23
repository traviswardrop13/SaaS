import type { Metadata } from "next";

export { default } from "./opt-in";
export const dynamic = "force-dynamic";

export const metadata: Metadata = {
  title: "Cyber Monday · Sona for SLPs and SLPAs",
  description: "Give families speech homework they’ll actually use. Sign up for Sona for SLPs and SLPAs.",
  robots: { index: false, follow: true },
  alternates: { canonical: "https://www.speaksona.com/cybermonday" },
};
